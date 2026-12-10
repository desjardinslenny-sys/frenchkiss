-- Fausse API WoW minimale pour exécuter French Kiss hors du jeu (Lua 5.1 via lupa).
-- Une instance = un client (un perso connecté). L'horloge et le canal d'add-on
-- sont partagés entre clients par le pilote Python (WORLD).

local WORLD = ...   -- table Python : now(), send(prefix, msg, channel, target), log(...)

MOCK = { prints = {}, undefined = {}, events = {}, frames = {}, timers = {}, sent = {} }

local function now() return WORLD.now() end
local EPOCH = 1765300000 -- base réelle (déc. 2025)

-- ---------------------------------------------------------------- bases
date = os.date
time = function(t) if t then return os.time(t) end return EPOCH + math.floor(now()) end
GetTime = function() return 1000 + now() end
GetServerTime = function() return EPOCH + math.floor(now()) + (MOCK.serverSkew or 0) end
strsplit = function(sep, s, n)
  local out, i = {}, 1
  for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
  return unpack(out)
end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
print = function(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
  table.insert(MOCK.prints, table.concat(parts, " "))
end
geterrorhandler = function() return function(e) table.insert(MOCK.prints, "ERROR " .. tostring(e)) end end

-- ---------------------------------------------------------------- joueur
MOCK.player = { name = "Lenny", realm = "WoWForever", realmName = "WoW Forever", class = "WARRIOR", level = 60,
  guild = "French Kiss", rankName = "Officier", rankIndex = 1, locale = "frFR", combat = false }
local P = MOCK.player
GetLocale = function() return P.locale end
UnitFullName = function(u) if u == "player" then return P.name, P.realm end end
UnitName = function(u) if u == "player" then return P.name end end
UnitClass = function(u) return P.class, P.class end
UnitLevel = function() return P.level end
UnitGUID = function() return "Player-1-0000" .. P.name end
GetRealmName = function() return P.realmName end
GetNormalizedRealmName = function() return P.realm end
InCombatLockdown = function() return P.combat end
IsInGuild = function() return P.guild ~= nil end
GetGuildInfo = function() if P.guild then return P.guild, P.rankName, P.rankIndex end end
Ambiguate = function(name, ctx)
  local n, r = name:match("^(.-)%-(.+)$")
  if n and r == P.realm then return n end
  return name
end

-- roster : liste { name="X-Realm", rankIndex=, rankName=, level=, class=, online=, days= }
MOCK.roster = {}
GetNumGuildMembers = function() return #MOCK.roster, #MOCK.roster, #MOCK.roster end
GetGuildRosterInfo = function(i)
  local m = MOCK.roster[i]
  if not m then return nil end
  return m.name, m.rankName or "Membre", m.rankIndex, m.level or 60, m.class, "Orgrimmar", "", "", m.online, 0, m.class
end
GetGuildRosterLastOnline = function(i)
  local m = MOCK.roster[i]
  if not m or m.online then return nil end
  local d = m.days or 0
  return 0, 0, math.floor(d), 0
end
GetGuildRosterMOTD = function() return "" end
MOCK.rosterDelay = 0.5
C_GuildInfo = { GuildRoster = function() MOCK.rosterRequested = true; if MOCK.rosterDelay then C_Timer.After(MOCK.rosterDelay, function() MOCK.FireEvent("GUILD_ROSTER_UPDATE") end) end end, IsGuildOfficer = function() return MOCK.player.isGuildOfficerFlag end }

-- ---------------------------------------------------------------- objets
MOCK.bags = {}      -- [itemID] = n (sacs)
MOCK.bank = {}      -- [itemID] = n (banque)
C_Item = {
  GetItemCount = function(id, bank) return (MOCK.bags[id] or 0) + (bank and (MOCK.bank[id] or 0) or 0) end,
  GetItemNameByID = function(id) return nil end,
  GetItemIconByID = function(id) return 134400 end,
  RequestLoadItemDataByID = function() end,
  GetItemCooldown = function(id) return 0, 0, 1 end,
}
C_Spell = {
  GetSpellCooldown = function(id) return { startTime = 0, duration = 0, isEnabled = true } end,
  GetSpellName = function(id) return "Sort " .. id end,
}
IsPlayerSpell = function(id) return MOCK.knownSpells and MOCK.knownSpells[id] or false end
GetProfessions = function() return nil, nil end
GetProfessionInfo = function() end
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end })
LOOT_ITEM_SELF = "Vous recevez le butin : %s."
LOOT_ITEM_SELF_MULTIPLE = "Vous recevez le butin : %sx%d."
Enum = {
  AuctionHouseSortOrder = { Price = 0, Name = 1 },
  SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, GeneralError = 9 },
}
SlashCmdList = {}

-- ---------------------------------------------------------------- frames
local FrameMT = {}
FrameMT.__index = function(self, k)
  local v = rawget(FrameMT, k)
  if v then return v end
  return function() return self end -- toute autre méthode : sans effet
end
function FrameMT:RegisterEvent(e) self.__events[e] = true; MOCK.events[e] = MOCK.events[e] or {}; MOCK.events[e][self] = true end
function FrameMT:RegisterUnitEvent(e) self:RegisterEvent(e) end
function FrameMT:UnregisterEvent(e) self.__events[e] = nil; if MOCK.events[e] then MOCK.events[e][self] = nil end end
function FrameMT:SetScript(name, fn) self.__scripts[name] = fn end
function FrameMT:GetScript(name) return self.__scripts[name] end
function FrameMT:IsShown() return not self.__hidden end
function FrameMT:Show() self.__hidden = false end
function FrameMT:Hide() self.__hidden = true end
function FrameMT:SetShown(on) self.__hidden = not on end
function FrameMT:SetText(t) self.__text = t end
function FrameMT:GetText() return self.__text end
function FrameMT:SetEnabled(on) self.__disabled = not on end
function FrameMT:Enable() self.__disabled = false end
function FrameMT:Disable() self.__disabled = true end
function FrameMT:IsEnabled() return not self.__disabled end
function FrameMT:GetParent() return self.__parent end
function FrameMT:SetPoint(...) self.__point = { ... } end
function FrameMT:GetPoint() return unpack(self.__point or {}) end
-- clic de joueur : rien ne se passe sur un bouton grisé, comme en jeu
function FrameMT:Click()
  if self.__disabled or self.__hidden then return end
  local fn = self.__scripts.OnClick
  if fn then fn(self, "LeftButton") end
end
CreateFrame = function(kind, name, parent, template)
  local f = setmetatable({ __events = {}, __scripts = {}, __kind = kind, __parent = parent, __template = template }, FrameMT)
  table.insert(MOCK.frames, f)
  if name then _G[name] = f end
  return f
end
UIParent = CreateFrame("Frame")
GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
-- fenêtre de l'HV de Blizzard (chargée à la demande en jeu) ; MOCK.noAHFrame = true pour l'enlever
function MOCK.OpenAH()
  if not MOCK.noAHFrame and not AuctionHouseFrame then
    AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
  end
  MOCK.FireEvent("AUCTION_HOUSE_SHOW")
end

function MOCK.FireEvent(e, ...)
  local set = MOCK.events[e]
  if not set then return end
  for f in pairs(set) do
    local fn = f.__scripts.OnEvent
    if fn then fn(f, e, ...) end
  end
end

-- ---------------------------------------------------------------- timers
local timerSeq = 0
local function addTimer(delay, fn, interval, iterations)
  timerSeq = timerSeq + 1
  local t = { at = now() + delay, fn = fn, interval = interval, left = iterations, seq = timerSeq }
  function t:Cancel() self.cancelled = true end
  function t:IsCancelled() return self.cancelled end
  table.insert(MOCK.timers, t)
  return t
end
C_Timer = {
  After = function(d, fn) addTimer(d, fn) end,
  NewTimer = function(d, fn) return addTimer(d, fn) end,
  NewTicker = function(d, fn, n) return addTimer(d, fn, d, n) end,
}

-- exécute les timers échus et les OnUpdate pour un pas de dt
function MOCK.Step(dt)
  local t = now()
  local due = {}
  for i = #MOCK.timers, 1, -1 do
    local tm = MOCK.timers[i]
    if tm.cancelled then table.remove(MOCK.timers, i)
    elseif tm.at <= t + 1e-9 then table.insert(due, tm) end
  end
  table.sort(due, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.seq < b.seq end)
  for _, tm in ipairs(due) do
    if not tm.cancelled then
      local ok, err = pcall(tm.fn, tm)
      if not ok then table.insert(MOCK.prints, "ERROR timer: " .. tostring(err)) end
      if tm.interval and (not tm.left or tm.left > 1) then
        tm.at = tm.at + tm.interval
        if tm.left then tm.left = tm.left - 1 end
      else
        tm.cancelled = true
      end
    end
  end
  for _, f in ipairs(MOCK.frames) do
    local fn = f.__scripts.OnUpdate
    if fn then
      local ok, err = pcall(fn, f, dt)
      if not ok then table.insert(MOCK.prints, "ERROR OnUpdate: " .. tostring(err)) end
    end
  end
end

-- ---------------------------------------------------------------- canal d'add-on
MOCK.throttleNext = 0  -- nombre d'envois à refuser avec AddonMessageThrottle
C_ChatInfo = {
  RegisterAddonMessagePrefix = function(p) MOCK.prefix = p; return true end,
  SendAddonMessage = function(prefix, msg, channel, target)
    if #prefix > 16 then error("prefix too long") end
    if #msg > 255 then error("message too long: " .. #msg) end
    if MOCK.throttleNext > 0 then
      MOCK.throttleNext = MOCK.throttleNext - 1
      return Enum.SendAddonMessageResult.AddonMessageThrottle
    end
    table.insert(MOCK.sent, { prefix = prefix, msg = msg, channel = channel, t = now() })
    WORLD.send(prefix, (msg:gsub('.', function(ch) return string.format('%02x', ch:byte()) end)), channel, target or "")
    return Enum.SendAddonMessageResult.Success
  end,
}

-- ---------------------------------------------------------------- hôtel des ventes
-- MOCK.ah[itemID] = { {unitPrice=, quantity=}, ... }
MOCK.ah = {}
MOCK.ahResults = {}
MOCK.ahLatency = 0.3
MOCK.ahDrop = {}      -- [itemID] = true : la réponse n'arrive jamais
MOCK.ahThrottled = false
MOCK.ahQueries = {}
C_AuctionHouse = {
  MakeItemKey = function(id) return { itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 } end,
  IsThrottledMessageSystemReady = function() return not MOCK.ahThrottled end,
  SendSearchQuery = function(key, sorts, separate)
    assert(type(key) == "table" and key.itemID, "bad item key")
    assert(type(sorts) == "table", "bad sorts")
    local id = key.itemID
    table.insert(MOCK.ahQueries, { id = id, t = now() })
    if MOCK.ahDrop[id] then return end
    C_Timer.After(MOCK.ahLatency, function()
      MOCK.ahResults[id] = MOCK.ah[id] or {}
      MOCK.FireEvent("COMMODITY_SEARCH_RESULTS_UPDATED", id)
    end)
  end,
  GetNumCommoditySearchResults = function(id) return #(MOCK.ahResults[id] or {}) end,
  GetCommoditySearchResultInfo = function(id, i)
    local r = (MOCK.ahResults[id] or {})[i]
    if r then return { unitPrice = r.unitPrice, quantity = r.quantity, itemID = id } end
  end,
  GetNumItemSearchResults = function() return 0 end,
}

-- ---------------------------------------------------------------- chargement
function MOCK.LoadAddon(dir, files)
  MOCK.ns = {}
  for _, file in ipairs(files) do
    local fh = assert(io.open(dir .. "/" .. file, "rb"))
    local src = fh:read("*a"); fh:close()
    local chunk, err = loadstring(src, "@" .. file)
    if not chunk then error(err) end
    chunk("FrenchKiss", MOCK.ns)
  end
  return MOCK.ns
end

-- globales non définies lues par l'add-on (pour repérer les fautes de frappe)
function MOCK.Strict()
  setmetatable(_G, { __index = function(_, k)
    local info = debug.getinfo(2, "Sl")
    local where = info and (info.short_src .. ":" .. (info.currentline or 0)) or "?"
    MOCK.undefined[k .. " @ " .. where] = true
    return nil
  end })
end

-- réception d'un message d'add-on transmis en hexadécimal (octets intacts)
function MOCK.DeliverHex(prefix, hex, channel, sender)
  local msg = hex:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)
  MOCK.FireEvent("CHAT_MSG_ADDON", prefix, msg, channel, sender)
end
