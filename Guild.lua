--[[
  French Kiss - Guild.lua
  La guilde : liste des membres (rang, niveau, zone, dernière connexion),
  droits des officiers, et alertes d'inactivité.

  Alertes : à chaque lecture de la liste de guilde, un membre hors ligne
  depuis plus de N jours (3 par défaut) reçoit une alerte sur la page
  Alertes. Quand il revient, l'alerte devient « de retour » pendant 3 jours.
]]

local _, ns = ...
local L = ns.L
local G = {}
ns.Guild = G

local floor, max, min = math.floor, math.max, math.min
local format = string.format
local tinsert, tsort, tconcat = table.insert, table.sort, table.concat
local SafeCall, IsSecret = ns.SafeCall, ns.IsSecret

local BACK_KEEP = 3 * 86400   -- une alerte « de retour » reste 3 jours

local function Clean(v)
  if v == nil or IsSecret(v) then return nil end
  return v
end

function G.Now() return (GetServerTime and GetServerTime()) or time() end

function G.InGuild() return IsInGuild and IsInGuild() and true or false end

-- Clé de la guilde dans les données : « Nom de guilde-Royaume »
function G.Key()
  if not G.InGuild() then return nil end
  local name = Clean((GetGuildInfo("player")))
  if not name then return nil end
  local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName() or "?"
  return name .. "-" .. realm
end

-- Données partagées par tous les persos du compte pour cette guilde
function G.Store()
  local key = G.Key()
  if not key or not ns.db then return nil end
  ns.db.guilds = ns.db.guilds or {}
  local s = ns.db.guilds[key]
  if not s then
    s = { events = {}, alerts = {}, officerRank = 1 }
    ns.db.guilds[key] = s
  end
  s.events = s.events or {}
  s.alerts = s.alerts or {}
  s.officerRank = s.officerRank or 1
  return s
end

---------------------------------------------------------------------------
-- Liste des membres
---------------------------------------------------------------------------
G.roster = {}      -- [Nom-Royaume] = { rankIndex, rank, class, level, online, days }
G.rosterReady = false

local lastRequest = 0
function G.Request(force)
  if not G.InGuild() then return end
  if not force and GetTime() - lastRequest < 10 then return end
  lastRequest = GetTime()
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    SafeCall(C_GuildInfo.GuildRoster)
  elseif GuildRoster then
    SafeCall(GuildRoster)
  end
end

-- Forever (API moderne) : total, en ligne au niveau max, en ligne ; Classic : total, en ligne
local function Counts()
  local total, a, b = GetNumGuildMembers()
  return Clean(total) or 0, Clean(b) or Clean(a) or 0
end

local function DaysOffline(i)
  local ok, y, m, d, h = pcall(GetGuildRosterLastOnline, i)
  if not ok then return nil end
  y, m, d, h = Clean(y), Clean(m), Clean(d), Clean(h)
  if not (y or m or d or h) then return nil end
  return (y or 0) * 365 + (m or 0) * 30 + (d or 0) + (h or 0) / 24
end

function G.ReadRoster()
  local total = Counts()
  if total == 0 then return false end
  local roster = {}
  for i = 1, total do
    local ok, name, rankName, rankIndex, level, _, zone, _, _, isOnline, status, classFile = pcall(GetGuildRosterInfo, i)
    name = ok and Clean(name)
    if name then
      local full = ns.Comm.FullName(name)
      local online = Clean(isOnline) and true or false
      roster[full] = {
        name = full,
        short = Ambiguate and Ambiguate(full, "guild") or full,
        rank = Clean(rankName) or "",
        rankIndex = Clean(rankIndex) or 99,
        level = Clean(level) or 0,
        zone = Clean(zone) or "",
        online = online,
        status = Clean(status) or 0,
        class = Clean(classFile),
        days = online and 0 or DaysOffline(i),
      }
    end
  end
  G.roster = roster
  G.rosterReady = true
  return true
end

function G.Member(name)
  return name and G.roster[ns.Comm.FullName(name)]
end

-- Rang du perso connecté (0 = chef de guilde)
function G.MyRankIndex()
  local _, _, idx = GetGuildInfo("player")
  return Clean(idx)
end

function G.OfficerRank()
  local s = G.Store()
  return s and s.officerRank or 1
end

function G.IsOfficerRank(idx)
  return idx ~= nil and idx <= G.OfficerRank()
end

-- Le perso connecté peut-il gérer le calendrier ?
-- Seul le rang compte : c'est la seule chose que les autres membres peuvent
-- vérifier (le droit « officier » d'un autre joueur n'est pas lisible), sinon
-- un événement créé ici serait ignoré par toute la guilde.
function G.CanManage()
  if not G.InGuild() then return false end
  return G.IsOfficerRank(G.MyRankIndex())
end

-- Un autre membre est-il officier (d'après la liste de guilde) ?
function G.IsOfficer(name)
  local m = G.Member(name)
  if m then return G.IsOfficerRank(m.rankIndex) end
  return nil -- inconnu : liste pas encore lue
end

function G.Info()
  if not G.InGuild() then return nil end
  local guildName, myRank = GetGuildInfo("player")
  local total, online = Counts()
  local info = {
    name = Clean(guildName) or L["Guilde"],
    myRank = Clean(myRank),
    total = total,
    online = online,
    motd = Clean(GetGuildRosterMOTD and GetGuildRosterMOTD()) or "",
    members = {},
  }
  for _, m in pairs(G.roster) do
    if m.online then tinsert(info.members, m) end
  end
  tsort(info.members, function(a, b)
    if a.rankIndex ~= b.rankIndex then return a.rankIndex < b.rankIndex end
    return a.short < b.short
  end)
  return info
end

---------------------------------------------------------------------------
-- Alertes d'inactivité
---------------------------------------------------------------------------
function G.Threshold()
  return ns.db.settings.inactiveDays or 3
end

local announced = {}

local function ScanAlerts()
  local s = G.Store()
  if not s or not G.rosterReady then return end
  local now, limit = G.Now(), G.Threshold()
  local fresh = {}
  for name, m in pairs(G.roster) do
    local a = s.alerts[name]
    if m.days and m.days >= limit then
      if not a or a.back then
        a = { first = now, seen = false }
        s.alerts[name] = a
        tinsert(fresh, m.short)
      end
      a.days, a.class, a.rank, a.rankIndex, a.level = m.days, m.class, m.rank, m.rankIndex, m.level
    elseif a and not a.back and m.days ~= nil then
      a.back = now -- revenu (ou seuil relevé)
      a.days = m.days
    end
  end
  -- ménage : anciens retours, membres partis de la guilde
  for name, a in pairs(s.alerts) do
    if (a.back and now - a.back > BACK_KEEP) or not G.roster[name] then s.alerts[name] = nil end
  end
  -- prévenir dans le chat (une fois par membre et par session)
  local list = {}
  for _, short in ipairs(fresh) do
    if not announced[short] then
      announced[short] = true
      tinsert(list, short)
    end
  end
  if #list > 0 and ns.db.settings.inactiveChat and G.CanManage() then
    tsort(list)
    print(ns.PREFIX, format(L["%d membre%s sans connexion depuis %d jours : %s. /fk alertes"],
      #list, #list > 1 and "s" or "", limit, tconcat(list, ", ")))
  end
end

-- Liste pour la page : alertes actives d'abord (les plus longues), puis retours
function G.Alerts()
  local s = G.Store()
  local list = {}
  if not s then return list end
  for name, a in pairs(s.alerts) do
    local m = G.roster[name]
    tinsert(list, {
      name = name, short = (m and m.short) or (Ambiguate and Ambiguate(name, "guild")) or name,
      days = a.days or 0, first = a.first, seen = a.seen, back = a.back,
      class = a.class, rank = a.rank or "", level = a.level or 0,
    })
  end
  tsort(list, function(x, y)
    if (x.back ~= nil) ~= (y.back ~= nil) then return x.back == nil end
    if x.back then return x.back > y.back end
    return x.days > y.days
  end)
  return list
end

function G.AlertCount()
  local s = G.Store()
  local n = 0
  if s then
    for _, a in pairs(s.alerts) do
      if not a.back and not a.seen then n = n + 1 end
    end
  end
  return n
end

function G.MarkSeen(name)
  local s = G.Store()
  if not s then return end
  for n, a in pairs(s.alerts) do
    if not name or n == name then a.seen = true end
  end
  ns.Fire("GUILD_CHANGED")
end

function G.SetThreshold(days)
  ns.db.settings.inactiveDays = max(1, min(30, floor(days)))
  local s = G.Store()
  if s then
    -- on repart de zéro pour que la liste suive le nouveau seuil
    for name, a in pairs(s.alerts) do
      if (a.days or 0) < ns.db.settings.inactiveDays and not a.back then s.alerts[name] = nil end
    end
  end
  ScanAlerts()
  ns.Fire("GUILD_CHANGED")
end

---------------------------------------------------------------------------
-- Événements
---------------------------------------------------------------------------
local function OnRoster()
  if G.ReadRoster() then
    ScanAlerts()
    ns.Fire("GUILD_ROSTER")
  end
  ns.Fire("GUILD_CHANGED")
end

ns.Listen("READY", function()
  local s = ns.db.settings
  if s.inactiveDays == nil then s.inactiveDays = 3 end
  if s.inactiveChat == nil then s.inactiveChat = true end
  local refresh = ns.Debounce(1, OnRoster)
  ns.OnEvent("GUILD_ROSTER_UPDATE", refresh)
  ns.OnEvent("PLAYER_GUILD_UPDATE", refresh)
  ns.OnEvent("GUILD_MOTD", function() ns.Fire("GUILD_CHANGED") end)
  C_Timer.After(4, function() G.Request(true) end)
  C_Timer.NewTicker(300, function() G.Request(true) end) -- relit la liste toutes les 5 min
end)
