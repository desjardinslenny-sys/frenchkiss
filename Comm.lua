--[[
  French Kiss - Comm.lua
  Messages d'add-on entre membres de la guilde (canal GUILD).
  - découpe les longs messages en morceaux de 240 octets et les recolle ;
  - file d'envoi qui respecte la limite du jeu (une rafale, puis un message
    par seconde environ) et réessaie si le serveur dit « trop vite ».
  Format d'un message : « type<TAB>champ<TAB>champ... ».
]]

local _, ns = ...
local L = ns.L
local Comm = {}
ns.Comm = Comm

local floor, min = math.floor, math.min
local format = string.format
local tinsert, tremove, tconcat = table.insert, table.remove, table.concat

local PREFIX = "FKiss"
local MAX = 240
local handlers = {}
local queue = {}
local budget, BURST, REGEN = 6, 6, 0.9   -- messages disponibles, maximum, recharge par seconde
local nextId = 0

local IsSecret = ns.IsSecret

-- Coupe à maxLen octets sans laisser un caractère UTF-8 à moitié (« é » = 2 octets)
function Comm.Truncate(s, maxLen)
  if #s <= maxLen then return s end
  local i = maxLen + 1
  -- recule tant que l'octet qui suit la coupe est la suite d'un caractère (10xxxxxx)
  while i > 1 and s:byte(i) and s:byte(i) >= 0x80 and s:byte(i) < 0xC0 do i = i - 1 end
  return (s:sub(1, i - 1):gsub("%s+$", ""))
end

-- Nettoie un texte saisi : pas de séparateurs ni de codes d'échappement « | »
function Comm.Clean(s, maxLen)
  s = tostring(s or "")
  s = s:gsub("[%c|;]", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if maxLen and #s > maxLen then s = Comm.Truncate(s, maxLen) end
  return s
end

function Comm.On(kind, fn) handlers[kind] = fn end

function Comm.MyName()
  local name, realm = UnitFullName("player")
  if not realm or realm == "" then realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or "" end
  return realm ~= "" and (name .. "-" .. realm) or name
end

-- Nom complet « Nom-Royaume » pour comparer les expéditeurs
function Comm.FullName(name)
  if not name or IsSecret(name) then return nil end
  if name:find("-", 1, true) then return name end
  local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
  return realm ~= "" and (name .. "-" .. realm) or name
end

local function Enqueue(msg, channel, target, front)
  local item = { msg = msg, channel = channel, target = target }
  if front then tinsert(queue, 1, item) else tinsert(queue, item) end
end

function Comm.Send(kind, fields, channel, target)
  channel = channel or "GUILD"
  if channel == "GUILD" and not (IsInGuild and IsInGuild()) then return end
  local msg = kind .. "\t" .. tconcat(fields, "\t")
  if #msg <= MAX then
    Enqueue(msg, channel, target)
    return
  end
  nextId = (nextId + 1) % 1296
  local id = format("%x", nextId)
  local size = MAX - 12
  local n = math.ceil(#msg / size)
  for i = 1, n do
    Enqueue(format("~%s:%d:%d:%s", id, i, n, msg:sub((i - 1) * size + 1, i * size)), channel, target)
  end
end

function Comm.Pending() return #queue end

-- Envoi au rythme autorisé
local sender = CreateFrame("Frame")
local acc, backoff = 0, 0
sender:SetScript("OnUpdate", function(_, elapsed)
  budget = min(BURST, budget + elapsed * REGEN)
  if backoff > 0 then backoff = backoff - elapsed; return end
  acc = acc + elapsed
  if acc < 0.15 or #queue == 0 or budget < 1 then return end
  acc = 0
  local item = tremove(queue, 1)
  local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, item.msg, item.channel, item.target)
  local throttled = Enum and Enum.SendAddonMessageResult and result == Enum.SendAddonMessageResult.AddonMessageThrottle
  if not ok or throttled then
    Enqueue(item.msg, item.channel, item.target, true) -- on réessaie dans un moment
    backoff = 2
    return
  end
  budget = budget - 1
end)

-- Réception et recollage des morceaux
local partial = {}
local function Dispatch(text, sender_, channel)
  local kind, rest = text:match("^(%w+)\t?(.*)$")
  local fn = kind and handlers[kind]
  if not fn then return end
  local fields = {}
  for f in (rest .. "\t"):gmatch("([^\t]*)\t") do tinsert(fields, f) end
  local ok, err = pcall(fn, fields, sender_, channel)
  if not ok and ns.db and ns.db.settings.debug then print(ns.PREFIX, "comm :", err) end
end

local function OnAddonMessage(prefix, text, channel, sender_)
  if prefix ~= PREFIX then return end
  if IsSecret(text) or IsSecret(sender_) or type(text) ~= "string" then return end
  local from = Comm.FullName(sender_)
  if not from or from == Comm.MyName() then return end
  local id, i, n, part = text:match("^~(%w+):(%d+):(%d+):(.*)$")
  if id then
    i, n = tonumber(i), tonumber(n)
    local key = from .. id
    local p = partial[key]
    if not p or p.n ~= n then
      p = { n = n, got = 0, parts = {}, t = GetTime() }
      partial[key] = p
    end
    if not p.parts[i] then
      p.parts[i] = part
      p.got = p.got + 1
    end
    if p.got == n then
      partial[key] = nil
      Dispatch(tconcat(p.parts), from, channel)
    end
    return
  end
  Dispatch(text, from, channel)
end

-- Nettoyage des morceaux orphelins
C_Timer.NewTicker(30, function()
  local now = GetTime()
  for k, p in pairs(partial) do
    if now - p.t > 90 then partial[k] = nil end
  end
end)

ns.Listen("READY", function()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
  end
  ns.OnEvent("CHAT_MSG_ADDON", OnAddonMessage)
end)
