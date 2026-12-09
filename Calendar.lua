--[[
  French Kiss - Calendar.lua
  Calendrier de guilde : le chef de guilde et les officiers créent des
  sorties raid (10, 20 ou 40), chaque membre s'inscrit en jeu avec sa classe,
  sa spé (lue dans ses talents) et son rôle.

  Partage entre membres qui ont l'add-on (messages d'add-on, canal GUILD) :
  - E : un événement créé, modifié ou supprimé (par un officier) ;
  - R : des inscriptions ;
  - Q : « qu'est-ce que j'ai manqué depuis ma dernière connexion ? » ;
    un seul membre en ligne répond (A), avec les événements (e) et les
    inscriptions (r) plus récents.
  En cas de conflit, la version la plus récente gagne (heure du serveur).
]]

local _, ns = ...
local L = ns.L
local Cal = {}
ns.Calendar = Cal

local floor, max, min, random = math.floor, math.max, math.min, math.random
local format = string.format
local tinsert, tsort, tconcat = table.insert, table.sort, table.concat
local SafeCall, IsSecret = ns.SafeCall, ns.IsSecret
local G, Comm = ns.Guild, ns.Comm

Cal.SIZES = { 10, 20, 40 }
Cal.STATUS_LABEL = { yes = L["Inscrit"], maybe = L["Peut-être"], no = L["Absent"] }
Cal.ROLES = { "TANK", "HEALER", "DAMAGER" }
Cal.ROLE_LABEL = { TANK = L["Tank"], HEALER = L["Soigneur"], DAMAGER = L["Dégâts"] }
Cal.PRESETS = {
  { L["Cœur du Magma"], 40 }, { L["Repaire d'Onyxia"], 40 }, { L["Repaire de l'Aile noire"], 40 },
  { "Zul'Gurub", 20 }, { L["Ruines d'Ahn'Qiraj"], 20 }, { L["Temple d'Ahn'Qiraj"], 40 },
  { "Naxxramas", 40 }, { L["Pic Rochenoire supérieur"], 10 },
}

local KEEP_AFTER = 2 * 86400 -- un événement passé reste visible 2 jours
-- inscriptions reçues avant leur événement : [id] = { {champs, expéditeur, relais, heure}, ... }
local early, EARLY_MAX, EARLY_KEEP = {}, 40, 600

-- Rôle de chaque arbre de talents (ordre du jeu)
local ROLE_BY_TREE = {
  WARRIOR = { "DAMAGER", "DAMAGER", "TANK" },
  PALADIN = { "HEALER", "TANK", "DAMAGER" },
  PRIEST  = { "HEALER", "HEALER", "DAMAGER" },
  SHAMAN  = { "DAMAGER", "DAMAGER", "HEALER" },
  DRUID   = { "DAMAGER", "TANK", "HEALER" },
}
local ROLE_CODE = { TANK = "T", HEALER = "H", DAMAGER = "D" }
local CODE_ROLE = { T = "TANK", H = "HEALER", D = "DAMAGER" }
local ST_CODE = { yes = "y", maybe = "m", no = "n" }
local CODE_ST = { y = "yes", m = "maybe", n = "no" }

local DAYS = { L["Dimanche"], L["Lundi"], L["Mardi"], L["Mercredi"], L["Jeudi"], L["Vendredi"], L["Samedi"] }
local MONTHS = { L["janvier"], L["février"], L["mars"], L["avril"], L["mai"], L["juin"], L["juillet"], L["août"],
  L["septembre"], L["octobre"], L["novembre"], L["décembre"] }

local function b36(n)
  n = floor(n)
  if n == 0 then return "0" end
  local digits, s = "0123456789abcdefghijklmnopqrstuvwxyz", ""
  while n > 0 do
    local d = n % 36
    s = digits:sub(d + 1, d + 1) .. s
    n = floor(n / 36)
  end
  return s
end
local function from36(s) return tonumber(s or "", 36) end

---------------------------------------------------------------------------
-- Dates
---------------------------------------------------------------------------
function Cal.DayName(t) return DAYS[tonumber(date("%w", t)) + 1] end

function Cal.FormatShort(t)
  return format("%s %s · %s", Cal.DayName(t):sub(1, 3) .. ".", date("%d/%m", t), date("%H:%M", t))
end

function Cal.FormatLong(t)
  return format(L["%s %d %s à %s"], Cal.DayName(t), tonumber(date("%d", t)), MONTHS[tonumber(date("%m", t))], date("%H:%M", t))
end

---------------------------------------------------------------------------
-- Spé du perso, lue dans ses talents
---------------------------------------------------------------------------
function Cal.MySpec()
  local _, class = UnitClass("player")
  local out = { class = class, spec = "", role = "DAMAGER", pts = "" }
  if GetSpecialization and GetSpecializationInfo then -- talents modernes, si le client en a
    local i = SafeCall(GetSpecialization)
    if type(i) == "number" and i > 0 then
      local ok, _, name, _, _, role = pcall(GetSpecializationInfo, i)
      if ok and type(name) == "string" and not IsSecret(name) then
        out.spec, out.role = name, role or out.role
      end
    end
  end
  if out.spec == "" and GetNumTalentTabs and GetTalentTabInfo then -- trois arbres et points de talent
    local n = SafeCall(GetNumTalentTabs) or 0
    local best, bestPts, bestName, pts = nil, 0, nil, {}
    for t = 1, n do
      local r = { pcall(GetTalentTabInfo, t) }
      local name, points
      if r[1] then
        if type(r[2]) == "number" and type(r[3]) == "string" then
          name, points = r[3], r[6] -- id, nom, description, icône, points...
        else
          name, points = r[2], r[4] -- nom, icône, points...
        end
      end
      if type(points) ~= "number" or IsSecret(points) then
        points = 0
        for i = 1, (SafeCall(GetNumTalents, t) or 0) do
          local rr = { pcall(GetTalentInfo, t, i) }
          if rr[1] and type(rr[6]) == "number" then points = points + rr[6] end
        end
      end
      pts[t] = points
      if points > bestPts then best, bestPts, bestName = t, points, name end
    end
    if best then
      out.spec = (type(bestName) == "string" and not IsSecret(bestName)) and bestName or ""
      out.role = (ROLE_BY_TREE[class] or {})[best] or "DAMAGER"
      out.pts = tconcat(pts, "/")
    elseif ROLE_BY_TREE[class] then
      out.role = ROLE_BY_TREE[class][1]
    end
  end
  -- rôle choisi à la main pour cette spé (ex. druide farouche en dégâts)
  local roles = ns.charDB and ns.charDB.raidRoles
  local key = out.spec ~= "" and out.spec or "?"
  if roles and roles[key] then out.role = roles[key] end
  return out
end

function Cal.SetMyRole(role)
  local spec = Cal.MySpec()
  ns.charDB.raidRoles = ns.charDB.raidRoles or {}
  ns.charDB.raidRoles[spec.spec ~= "" and spec.spec or "?"] = role
end

---------------------------------------------------------------------------
-- Données
---------------------------------------------------------------------------
local function Events()
  local s = G.Store()
  return s and s.events
end

function Cal.Get(id)
  local evs = Events()
  local e = evs and evs[id]
  if e and not e.del then return e end
  return nil
end

-- Événements à venir (et ceux du jour), du plus proche au plus lointain
function Cal.List()
  local evs = Events()
  local list = {}
  if not evs then return list end
  local now = G.Now()
  for _, e in pairs(evs) do
    if not e.del and e.when and e.when > now - 6 * 3600 then tinsert(list, e) end
  end
  tsort(list, function(a, b) return a.when < b.when end)
  return list
end

function Cal.MySignup(e)
  return e and e.signups and e.signups[Comm.MyName()]
end

function Cal.Unanswered()
  local n = 0
  for _, e in ipairs(Cal.List()) do
    if e.when > G.Now() and not Cal.MySignup(e) then n = n + 1 end
  end
  return n
end

function Cal.Counts(e)
  local c = { yes = 0, maybe = 0, no = 0, TANK = 0, HEALER = 0, DAMAGER = 0 }
  for _, s in pairs(e.signups or {}) do
    c[s.st] = (c[s.st] or 0) + 1
    if s.st == "yes" then c[s.role] = (c[s.role] or 0) + 1 end
  end
  return c
end

-- Inscrits triés : rôle, puis statut, puis nom
local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }
local ST_ORDER = { yes = 1, maybe = 2, no = 3 }
function Cal.Roster(e)
  local list = {}
  for name, s in pairs(e.signups or {}) do
    tinsert(list, { name = name, short = Ambiguate and Ambiguate(name, "guild") or name,
      class = s.class, role = s.role, spec = s.spec, pts = s.pts, st = s.st, t = s.t })
  end
  tsort(list, function(a, b)
    if ST_ORDER[a.st] ~= ST_ORDER[b.st] then return (ST_ORDER[a.st] or 9) < (ST_ORDER[b.st] or 9) end
    if ROLE_ORDER[a.role] ~= ROLE_ORDER[b.role] then return (ROLE_ORDER[a.role] or 9) < (ROLE_ORDER[b.role] or 9) end
    return a.short < b.short
  end)
  return list
end

local function Prune()
  local now0 = GetTime()
  for id, list in pairs(early) do
    if now0 - list[1][4] > EARLY_KEEP then early[id] = nil end
  end
  local evs = Events()
  if not evs then return end
  local now = G.Now()
  for id, e in pairs(evs) do
    if (e.when or 0) < now - KEEP_AFTER then evs[id] = nil end
  end
end

---------------------------------------------------------------------------
-- Envoi
---------------------------------------------------------------------------
local function EventFields(e)
  return { e.id, b36(e.upd or 0), b36(e.when or 0), tostring(e.size or 40), e.author or "", e.by or "",
    e.del and "1" or "", e.title or "", e.desc or "" }
end

local function SignupEntry(name, s)
  return tconcat({ name, s.class or "", ROLE_CODE[s.role] or "D", ST_CODE[s.st] or "y", b36(s.t or 0),
    (Comm.Clean(s.spec, 24):gsub(",", " ")), ((s.pts or ""):gsub(",", " ")) }, ",")
end

local function SendSignups(kind, e, entries)
  local batch, size = {}, #e.id + 4
  local function flush()
    if #batch > 0 then Comm.Send(kind, { e.id, tconcat(batch, ";") }) end
    batch, size = {}, #e.id + 4
  end
  for name, s in pairs(entries) do
    local entry = SignupEntry(name, s)
    if size + #entry + 1 > 230 then flush() end
    tinsert(batch, entry)
    size = size + #entry + 1
  end
  flush()
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
function Cal.Save(ev)
  if not G.CanManage() then return false, L["réservé au chef de guilde et aux officiers"] end
  local evs = Events()
  if not evs then return false, L["pas de guilde"] end
  local now, me = G.Now(), Comm.MyName()
  local e = ev.id and evs[ev.id]
  if not e then
    local short = (UnitName("player") or "x"):gsub("[^%w]", ""):sub(1, 6)
    e = { id = short .. b36(now) .. b36(random(36, 1295)), author = me, signups = {} }
    evs[e.id] = e
  end
  e.title = Comm.Clean(ev.title, 40)
  if e.title == "" then e.title = "Raid" end
  e.size, e.when, e.desc = ev.size, ev.when, Comm.Clean(ev.desc, 160)
  e.by, e.upd, e.del = me, now, nil
  Comm.Send("E", EventFields(e))
  ns.Fire("CALENDAR_CHANGED")
  return true, e
end

function Cal.Delete(id)
  local evs = Events()
  local e = evs and evs[id]
  if not e or not G.CanManage() then return end
  e.del, e.upd, e.by = true, G.Now(), Comm.MyName()
  Comm.Send("E", EventFields(e))
  ns.Fire("CALENDAR_CHANGED")
end

function Cal.SignUp(id, status, role)
  local e = Cal.Get(id)
  if not e then return end
  local spec = Cal.MySpec()
  local me = Comm.MyName()
  local s = { class = spec.class, role = role or spec.role, spec = spec.spec, pts = spec.pts, st = status, t = G.Now() }
  e.signups = e.signups or {}
  e.signups[me] = s
  SendSignups("R", e, { [me] = s })
  ns.Fire("CALENDAR_CHANGED")
end

-- Demande ce qui a changé (full = tout l'historique)
function Cal.Sync(full)
  local s = G.Store()
  if not s then return end
  local since = full and 0 or max(0, (s.lastSync or 0) - 600)
  s.lastSync = G.Now()
  Comm.Send("Q", { b36(since) })
end

---------------------------------------------------------------------------
-- Réception
---------------------------------------------------------------------------
local waiting = {} -- événements reçus avant d'avoir lu la liste de guilde
local ApplySignups

local function ApplyEvent(f, sender, relay)
  local evs = Events()
  if not evs then return end
  local id = f[1]
  local upd, when, size = from36(f[2]), from36(f[3]), tonumber(f[4])
  local author, by, del, title, desc = f[5], f[6], f[7] == "1", f[8] or "", f[9] or ""
  if not id or id == "" or not upd or not when then return end
  local officer = G.IsOfficer(by)
  if officer == nil then
    if not G.rosterReady then tinsert(waiting, { f, sender, relay }) end
    return
  end
  if not officer then return end              -- seuls les officiers créent des événements
  if not relay and sender ~= by then return end
  local e = evs[id]
  if e then
    local mine = e.upd or 0
    -- même seconde : le nom le plus grand gagne, pour que tout le monde garde la même version
    if mine > upd or (mine == upd and (e.by or "") >= by) then return end
  end
  local isNew = not e
  e = e or { id = id, signups = {} }
  e.upd, e.when, e.size, e.author, e.by, e.del = upd, when, (size == 10 or size == 20) and size or 40, author, by, del or nil
  e.title, e.desc = Comm.Clean(title, 40), Comm.Clean(desc, 160)
  evs[id] = e
  local pending = early[id]
  if pending then
    early[id] = nil
    for _, p in ipairs(pending) do ApplySignups(p[1], p[2], p[3]) end
  end
  if isNew and not del and when > G.Now() then
    print(ns.PREFIX, format(L["nouvel événement : %s (raid %d), %s. /fk calendrier"], e.title, e.size, Cal.FormatLong(when)))
  end
  ns.Fire("CALENDAR_CHANGED")
end

ApplySignups = function(f, sender, relay)
  local evs = Events()
  if not evs or not f[1] or f[1] == "" or not f[2] then return end
  local e = evs[f[1]]
  if not e then
    -- l'événement arrive peut-être juste après (liste de guilde pas encore lue)
    local list = early[f[1]] or {}
    if #list < EARLY_MAX then
      tinsert(list, { f, sender, relay, GetTime() })
      early[f[1]] = list
    end
    return
  end
  e.signups = e.signups or {}
  local senderIsOfficer = G.IsOfficer(sender)
  local changed = false
  for entry in (f[2] .. ";"):gmatch("([^;]*);") do
    local name, class, role, st, t, spec, pts = entry:match("^([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),([^,]*),?(.*)$")
    t = from36(t)
    if name and name ~= "" and t and CODE_ST[st] then
      local allowed = relay or name == sender or senderIsOfficer
      local old = e.signups[name]
      if allowed and (not old or (old.t or 0) < t) then
        e.signups[name] = { class = class ~= "" and class or nil, role = CODE_ROLE[role] or "DAMAGER", st = CODE_ST[st],
          t = t, spec = Comm.Clean(spec, 24), pts = Comm.Clean(pts, 12) }
        changed = true
      end
    end
  end
  if changed then ns.Fire("CALENDAR_CHANGED") end
end

-- Quelqu'un demande les nouveautés : un seul membre répond, après un petit délai au hasard
local replies = {}
local function HasNewer(since)
  local s = G.Store()
  if s and s.officerRankBy and (s.officerRankT or 0) > since then return true end
  for _, e in pairs(Events() or {}) do
    if (e.upd or 0) > since then return true end
    for _, s in pairs(e.signups or {}) do
      if (s.t or 0) > since then return true end
    end
  end
  return false
end

local function SendSince(since)
  -- le rang des officiers d'abord : il décide quels événements seront acceptés
  local s = G.Store()
  if s and s.officerRankBy and (s.officerRankT or 0) > since then
    Comm.Send("o", { tostring(s.officerRank), b36(s.officerRankT), s.officerRankBy })
  end
  for _, e in pairs(Events() or {}) do
    local entries, any = {}, false
    for name, s in pairs(e.signups or {}) do
      if (s.t or 0) > since or (e.upd or 0) > since then entries[name] = s; any = true end
    end
    if (e.upd or 0) > since or any then
      Comm.Send("e", EventFields(e))
      if any then SendSignups("r", e, entries) end
    end
  end
end

local function OnQuery(f, sender)
  if not Events() then return end
  local since = from36(f[1]) or 0
  if not HasNewer(since) then return end
  if replies[sender] then replies[sender]:Cancel() end
  replies[sender] = C_Timer.NewTimer(1 + random() * 5, function()
    replies[sender] = nil
    Comm.Send("A", { sender })
    SendSince(since)
  end)
end

local function OnAnswer(f)
  local who = f[1]
  if who and replies[who] then
    replies[who]:Cancel()
    replies[who] = nil
  end
end

-- Le chef de guilde fixe le rang des officiers (0 = chef, 1 = officiers...)
-- O : réglage envoyé par le chef ; o : le même, relayé pendant une synchro
-- (rang, heure du réglage, nom du chef), pour les membres absents ce jour-là.
local rankWaiting -- réglage reçu avant d'avoir lu la liste de guilde
local function OnOfficerRank(f, sender, relay)
  local s = G.Store()
  local n, t = tonumber(f[1]), from36(f[2])
  local by = relay and f[3] or sender
  if not s or not n or n < 0 or n > 9 or not by or by == "" then return end
  local m = G.Member(by)
  if not m then
    if not G.rosterReady then rankWaiting = { f, sender, relay } end
    return
  end
  if m.rankIndex ~= 0 then return end
  t = t or G.Now() -- ancienne version de l'add-on : pas d'heure
  if relay and t <= (s.officerRankT or 0) then return end
  s.officerRank, s.officerRankT, s.officerRankBy = n, t, by
  ns.Fire("CALENDAR_CHANGED")
end

function Cal.SetOfficerRank(n)
  local s = G.Store()
  if not s or G.MyRankIndex() ~= 0 then return false end
  s.officerRank, s.officerRankT, s.officerRankBy = n, G.Now(), Comm.MyName()
  Comm.Send("O", { tostring(n), b36(s.officerRankT) })
  ns.Fire("CALENDAR_CHANGED")
  return true
end

Comm.On("E", function(f, sender) ApplyEvent(f, sender, false) end)
Comm.On("e", function(f, sender) ApplyEvent(f, sender, true) end)
Comm.On("R", function(f, sender) ApplySignups(f, sender, false) end)
Comm.On("r", function(f, sender) ApplySignups(f, sender, true) end)
Comm.On("Q", OnQuery)
Comm.On("A", OnAnswer)
Comm.On("O", function(f, sender) OnOfficerRank(f, sender, false) end)
Comm.On("o", function(f, sender) OnOfficerRank(f, sender, true) end)

ns.Listen("GUILD_ROSTER", function()
  if rankWaiting then
    local r = rankWaiting
    rankWaiting = nil
    OnOfficerRank(r[1], r[2], r[3])
  end
  if #waiting == 0 then return end
  local list = waiting
  waiting = {}
  for _, w in ipairs(list) do
    if G.IsOfficer(w[1][6]) ~= nil then ApplyEvent(w[1], w[2], w[3]) end
  end
end)

ns.Listen("READY", function()
  C_Timer.After(12, function()
    Prune()
    Cal.Sync(false)
  end)
  C_Timer.NewTicker(1800, Prune)
end)
