--[[
  French Kiss - PvP.lua
  Vallée d'Alterac :
  - réputation : gain du BG en cours, du dernier BG, moyenne par BG et par
    heure, réputation en attente dans les marques d'Alterac ;
  - bases : chrono des tours, fortins et cimetières en train d'être pris.

  Les timers lisent la carte du BG (AREA_POIS_UPDATED) : quand l'icône d'un
  point passe à « contesté », le chrono démarre. Sur Forever, une prise dure
  5 minutes (Capping et ForeverBG utilisent 300 s).
]]

local _, ns = ...
local L = ns.L
local P = {}
ns.PvP = P

local floor, max, min = math.floor, math.max, math.min
local format = string.format
local tinsert, tremove, tsort = table.insert, table.remove, table.sort

-- instanceID du BG -> durée d'une prise en secondes
local AV_IDS = { [30] = 300, [2197] = 241 }

P.MARK_ID = 20560                                   -- Marque d'honneur de la vallée d'Alterac
P.FACTIONS = { Horde = 729, Alliance = 730 }        -- Clan Frostwolf / Garde Foudrepique
P.FALLBACK_NAMES = { [729] = L["Clan Frostwolf"], [730] = L["Garde Foudrepique"] }
P.EXALTED = 42000                                   -- réputation totale au début d'Exalté
P.HISTORY_MAX = 40
P.GENERAL_BUFF = 1200                               -- renfort des généraux : 20 min (Forever)
P.WARN_AT = 60                                      -- alerte une minute avant la perte d'une base

-- icône de carte (textureIndex) d'un point contesté -> camp qui le prend
local CONTESTED = {
  [4]  = { side = "Alliance", kind = "gy" },
  [14] = { side = "Horde",    kind = "gy" },
  [9]  = { side = "Alliance", kind = "tower" },
  [12] = { side = "Horde",    kind = "tower" },
}
P.CONTESTED = CONTESTED

-- points « détruit » : fortins de l'Alliance et tours de la Horde
local DESTROYED = {
  [1352] = "Alliance", [1355] = "Alliance", [1380] = "Alliance", [1389] = "Alliance",
  [1362] = "Horde",    [1377] = "Horde",    [1405] = "Horde",    [1528] = "Horde",
}

local SafeCall, IsSecret = ns.SafeCall, ns.IsSecret

P.FACTION_RGB = { Horde = { 0.92, 0.32, 0.32 }, Alliance = { 0.33, 0.58, 1.00 } }

-- Icône d'un point de carte (tour, cimetière...) depuis l'atlas des POI de la minicarte
local POI_TEXTURE = 136441 -- Interface\Minimap\POIIcons
function ns.SetPOIIcon(tex, icon)
  local fn = (C_Minimap and C_Minimap.GetPOITextureCoords) or GetPOITextureCoords
  local l, r, t, b
  if fn and icon then l, r, t, b = SafeCall(fn, icon) end
  if l then
    tex:SetTexture(POI_TEXTURE)
    tex:SetTexCoord(l, r, t, b)
  else
    tex:SetTexture(ns.ItemIcon(P.MARK_ID))
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
end

---------------------------------------------------------------------------
-- Petits outils
---------------------------------------------------------------------------
function ns.FormatClock(sec)
  sec = max(0, floor(sec + 0.5))
  return format("%d:%02d", floor(sec / 60), sec % 60)
end

local function MyFaction()
  local f = UnitFactionGroup("player")
  if IsSecret(f) then return nil end
  return f
end
P.MyFaction = MyFaction

function P.FactionID()
  return P.FACTIONS[MyFaction() or ""]
end

-- Réputation totale (0 = début de Neutre), niveau, bornes du niveau, nom
function P.GetStanding(factionID)
  if not factionID then return nil end
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local d = SafeCall(C_Reputation.GetFactionDataByID, factionID)
    if type(d) == "table" and type(d.currentStanding) == "number" and not IsSecret(d.currentStanding) then
      return d.currentStanding, d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.name
    end
  end
  if GetFactionInfoByID then
    local ok, name, _, standingID, barMin, barMax, barValue = pcall(GetFactionInfoByID, factionID)
    if ok and type(barValue) == "number" then return barValue, standingID, barMin, barMax, name end
  end
  return nil
end

function P.StandingLabel(reaction)
  return (reaction and _G["FACTION_STANDING_LABEL" .. reaction]) or "?"
end

local function InstanceID()
  local _, _, _, _, _, _, _, id = GetInstanceInfo()
  if IsSecret(id) then return nil end
  return id
end

local function AVData()
  local c = ns.charDB
  if not c then return nil end
  c.av = c.av or {}
  c.av.history = c.av.history or {}
  return c.av
end
P.AVData = AVData

---------------------------------------------------------------------------
-- Réputation
---------------------------------------------------------------------------
-- Mémorise la réputation et les marques du perso (lues ensuite depuis les rerolls)
local function SnapshotChar()
  local av = AVData()
  if not av then return end
  local fid = P.FactionID()
  local cur, reaction, bottom, top = P.GetStanding(fid)
  if cur then
    av.factionID, av.rep, av.reaction, av.bottom, av.top = fid, cur, reaction, bottom, top
  end
  av.marks = ns.GetItemCount(P.MARK_ID, true)
  av.t = time()
  local s = av.session
  if s and not s.rep0 and cur then s.rep0 = cur end -- la réputation n'était pas encore lisible à l'entrée
end

function P.Marks()
  return ns.GetItemCount(P.MARK_ID, true)
end

function P.TurnIn()
  local t = ns.db.settings.avTurnIn
  return t.marks, t.rep, t.auto
end

-- Réputation obtenue en rendant toutes les marques possibles
function P.MarksRep(count)
  local m, r = P.TurnIn()
  if not m or m <= 0 then return 0, 0 end
  local n = floor((count or 0) / m)
  return n * r, n
end

-- Gain du BG en cours (nil hors BG)
function P.SessionGain()
  local av = AVData()
  local s = av and av.session
  if not s or not s.rep0 then return nil end
  local cur = P.GetStanding(s.factionID)
  if not cur then return nil end
  return cur - s.rep0, time() - s.start
end

function P.Stats(av)
  av = av or AVData()
  local h = (av and av.history) or {}
  local n, sum, dur, wins = #h, 0, 0, 0
  for _, e in ipairs(h) do
    sum = sum + e.rep
    dur = dur + (e.dur or 0)
    if e.win then wins = wins + 1 end
  end
  return {
    count = n,
    avg = n > 0 and sum / n or nil,
    perHour = dur > 0 and sum / dur * 3600 or nil,
    last = h[1],
    wins = wins,
    history = h,
  }
end

-- Combien de BG avant Exalté (marques comprises) ; nil si pas encore de moyenne
function P.ToExalted(av)
  av = av or AVData()
  local cur = av and av.rep
  if not cur then return nil end
  local left = P.EXALTED - cur
  if left <= 0 then return 0, 0 end
  local afterMarks = left - P.MarksRep(av.marks or 0)
  if afterMarks <= 0 then return 0, left end
  local st = P.Stats(av)
  if not st.avg or st.avg <= 0 then return nil, left end
  return math.ceil(afterMarks / st.avg), left
end

local function StartSession(id)
  local av = AVData()
  local fid = P.FactionID()
  local cur = P.GetStanding(fid)
  -- /reload ou déconnexion en plein BG : on garde la session si elle est récente
  if av.session and av.session.instance == id and (time() - av.session.start) < 3 * 3600 then
    if not av.session.rep0 then av.session.rep0 = cur end
    return
  end
  av.session = { start = time(), rep0 = cur, factionID = fid, instance = id }
end

local function FinishSession()
  local av = AVData()
  local s = av and av.session
  if not s then return end
  av.session = nil
  local cur = P.GetStanding(s.factionID)
  if not cur or not s.rep0 then return end
  local gain = cur - s.rep0
  local dur = s.duration or (time() - s.start)
  if gain <= 0 and dur < 180 then return end -- entré puis ressorti aussitôt
  tinsert(av.history, 1, { t = time(), rep = gain, dur = dur, win = s.win })
  while #av.history > P.HISTORY_MAX do tremove(av.history) end
  print(ns.PREFIX, format(L["Alterac : %s%s rép en %s."], gain >= 0 and "+" or "", ns.Thousands(gain), ns.FormatClock(dur)))
end

local function OnMatchComplete(winner, duration)
  local av = AVData()
  local s = av and av.session
  if not s then return end
  if type(duration) == "number" and not IsSecret(duration) and duration > 0 then
    s.duration = duration
  else
    local d = C_PvP and SafeCall(C_PvP.GetActiveMatchDuration)
    if type(d) == "number" and not IsSecret(d) and d > 0 then s.duration = d end
  end
  local w = winner
  if IsSecret(w) or type(w) ~= "number" then w = SafeCall(GetBattlefieldWinner) end
  if IsSecret(w) then w = nil end
  local f = MyFaction()
  if (w == 0 or w == 1) and f then
    s.win = (w == 0 and f == "Horde") or (w == 1 and f == "Alliance")
  end
end

-- Remise de marques : on apprend le vrai barème (marques rendues -> réputation)
local turnIn
local function OnQuestComplete()
  turnIn = { marks = P.Marks(), rep = P.GetStanding(P.FactionID()), t = GetTime() }
end
local function OnQuestTurnedIn()
  local before = turnIn
  if not before or not before.rep or GetTime() - before.t > 300 then return end
  C_Timer.After(1.5, function()
    turnIn = nil
    local spent = before.marks - P.Marks()
    local cur = P.GetStanding(P.FactionID())
    local gained = cur and (cur - before.rep) or 0
    if spent > 0 and spent <= 30 and gained > 0 and gained <= 5000 then
      local t = ns.db.settings.avTurnIn
      if t.marks ~= spent or t.rep ~= gained or not t.auto then
        t.marks, t.rep, t.auto = spent, gained, true
        print(ns.PREFIX, format(L["remise de marques repérée : %d marque%s = +%s rép. Calcul mis à jour."],
          spent, spent > 1 and "s" or "", ns.Thousands(gained)))
      end
    end
    SnapshotChar()
    ns.Fire("PVP_CHANGED")
  end)
end

---------------------------------------------------------------------------
-- Bases : lecture de la carte
---------------------------------------------------------------------------
P.nodes = {}        -- [nom] = { name, icon, side, kind, endT, total, unknown, warned }
P.destroyed = { Alliance = 0, Horde = 0 }
P.log = {}          -- derniers événements du BG
local seen, primed, capTime = {}, false, 300

local function Log(text)
  tinsert(P.log, 1, { t = time(), text = text })
  while #P.log > 6 do tremove(P.log) end
end

local function SaveLive()
  local live = { saved = time(), nodes = {} }
  for name, n in pairs(P.nodes) do
    if n.endT then live.nodes[name] = { epoch = time() + (n.endT - GetTime()), icon = n.icon, total = n.total } end
  end
  ns.db.avLive = live
end

local function OurSide(side) return side == MyFaction() end

local function NodeLabel(n)
  if n.kind == "gy" then return L["cimetière"] end
  return n.side == "Horde" and L["fortin"] or L["tour"]
end

-- accord : « tour » est féminin (tour de la Horde, prise par l'Alliance)
local function E(n) return (n.kind == "tower" and n.side == "Alliance") and "e" or "" end

local function ScanPOIs(prime)
  if not (C_Map and C_AreaPoiInfo and C_Map.GetBestMapForUnit) then return end
  local map = SafeCall(C_Map.GetBestMapForUnit, "player")
  if not map or IsSecret(map) then return end
  local ids = SafeCall(C_AreaPoiInfo.GetAreaPOIForMap, map)
  if type(ids) ~= "table" or #ids == 0 then return end

  local live = prime and ns.db.avLive
  local destroyed = { Alliance = 0, Horde = 0 }
  local changed = false
  for _, id in ipairs(ids) do
    if DESTROYED[id] then destroyed[DESTROYED[id]] = destroyed[DESTROYED[id]] + 1 end
    local info = SafeCall(C_AreaPoiInfo.GetAreaPOIInfo, map, id)
    local name = info and info.name
    local icon = info and info.textureIndex
    if name and icon and not IsSecret(name) and not IsSecret(icon) and seen[name] ~= icon then
      local before = seen[name]
      seen[name] = icon
      local c = CONTESTED[icon]
      local old = P.nodes[name]
      if c then
        local node = { name = name, icon = icon, side = c.side, kind = c.kind, total = capTime }
        if prime then
          -- déjà contesté à l'arrivée : on ne connaît le temps restant qu'après un /reload
          local saved = live and live.nodes and live.nodes[name]
          if saved and saved.icon == icon and saved.epoch > time() and (time() - (live.saved or 0)) < 900 then
            node.endT = GetTime() + (saved.epoch - time())
            node.total = saved.total or capTime
          else
            node.unknown = true
          end
        else
          node.endT = GetTime() + capTime
          Log(format(L["%s : %s attaqué%s par %s"], name, NodeLabel(node), E(node),
            node.side == "Horde" and L["la Horde"] or L["l'Alliance"]))
        end
        P.nodes[name] = node
        changed = true
      elseif old then
        -- fin de la prise : rendu au défenseur, ou chrono arrivé au bout
        local left = old.endT and (old.endT - GetTime()) or nil
        if left and left > 8 then
          Log(format(L["%s : défendu%s"], name, E(old)))
        elseif old.kind == "tower" then
          Log(format(L["%s : détruit%s"], name, E(old)))
        else
          Log(format(L["%s : pris par %s"], name, old.side == "Horde" and L["la Horde"] or L["l'Alliance"]))
        end
        P.nodes[name] = nil
        changed = true
      end
      if before == nil and not prime and not c then changed = true end
    end
  end
  P.destroyed = destroyed
  primed = true
  if changed then
    SaveLive()
    ns.Fire("PVP_CHANGED")
  end
end

-- Liste triée pour l'affichage : chrono connu d'abord, le plus urgent en haut
function P.Nodes()
  local list = {}
  local src = P.preview and P.preview.nodes or P.nodes
  local now = GetTime()
  local mine = P.preview and P.preview.faction or MyFaction()
  for _, n in pairs(src) do
    local left = n.endT and max(0, n.endT - now) or nil
    tinsert(list, {
      name = n.name, icon = n.icon, side = n.side, kind = n.kind,
      remaining = left, total = n.total or capTime, unknown = n.unknown,
      ours = n.side == mine,
    })
  end
  tsort(list, function(a, b)
    if a.remaining and b.remaining then return a.remaining < b.remaining end
    if a.remaining then return true end
    if b.remaining then return false end
    return a.name < b.name
  end)
  return list
end

-- Partie : durée et renfort des généraux
function P.MatchClock()
  if P.preview then
    local d = GetTime() - P.preview.start + 420
    return d, P.GENERAL_BUFF - d
  end
  if not P.inAV or not C_PvP then return nil end
  local state = SafeCall(C_PvP.GetActiveMatchState)
  local engaged = (Enum and Enum.PvPMatchState and Enum.PvPMatchState.Engaged) or 3
  if state ~= engaged or IsSecret(state) then return nil end
  local d = SafeCall(C_PvP.GetActiveMatchDuration)
  if type(d) ~= "number" or IsSecret(d) then return nil end
  return d, P.GENERAL_BUFF - d
end

-- Renforts restants : un par fortin (Vanndar) ou par tour (Drek'Thar) encore debout
function P.GeneralStacks()
  local d = P.preview and P.preview.destroyed or P.destroyed
  return max(0, 4 - (d.Alliance or 0)), max(0, 4 - (d.Horde or 0))
end

function P.IsActive()
  return P.inAV ~= nil or P.preview ~= nil
end

---------------------------------------------------------------------------
-- Aperçu (pour placer l'overlay hors BG)
---------------------------------------------------------------------------
function P.StartPreview()
  local now = GetTime()
  local f = MyFaction() or "Horde"
  local foe = (f == "Horde") and "Alliance" or "Horde"
  local function icon(side, kind)
    if kind == "gy" then return side == "Alliance" and 4 or 14 end
    return side == "Alliance" and 9 or 12
  end
  local list = {
    { name = L["Fortin de l'Aile-de-glace"], side = "Horde", kind = "tower", left = 41 },
    { name = L["Tour de Glace-sang"], side = "Alliance", kind = "tower", left = 132 },
    { name = L["Cimetière des Neiges"], side = f, kind = "gy", left = 205 },
    { name = L["Cimetière de Gîtepierre"], side = foe, kind = "gy", left = 268 },
  }
  local nodes = {}
  for _, n in ipairs(list) do
    nodes[n.name] = { name = n.name, side = n.side, kind = n.kind, icon = icon(n.side, n.kind),
      endT = now + n.left, total = 300 }
  end
  nodes[L["Tour de la Halte"]] = { name = L["Tour de la Halte"], side = "Alliance", kind = "tower", icon = 9, unknown = true, total = 300 }
  P.preview = { start = now, stop = now + 45, nodes = nodes, faction = f, destroyed = { Alliance = 1, Horde = 2 } }
  ns.Fire("PVP_CHANGED")
end

function P.StopPreview()
  if not P.preview then return end
  P.preview = nil
  ns.Fire("PVP_CHANGED")
end

---------------------------------------------------------------------------
-- Entrée / sortie du BG
---------------------------------------------------------------------------
local function OnZone()
  if not ns.charDB then return end
  local id = InstanceID()
  if id and AV_IDS[id] then
    if P.inAV ~= id then
      P.inAV = id
      capTime = AV_IDS[id]
      wipe(seen)
      wipe(P.nodes)
      wipe(P.log)
      primed = false
      StartSession(id)
    end
    if not primed then ScanPOIs(true) end
  elseif P.inAV or (AVData() and AVData().session) then
    P.inAV = nil
    wipe(seen)
    wipe(P.nodes)
    primed = false
    ns.db.avLive = nil
    FinishSession()
  end
  SnapshotChar()
  ns.Fire("PVP_CHANGED")
end

-- Alertes et nettoyage, deux fois par seconde
local ticker = CreateFrame("Frame")
local acc = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + elapsed
  if acc < 0.5 then return end
  acc = 0
  if P.preview and GetTime() > P.preview.stop then P.StopPreview() end
  if not P.inAV then return end
  local now = GetTime()
  local s = ns.db.settings
  for name, n in pairs(P.nodes) do
    if n.endT then
      local left = n.endT - now
      if left < -20 then
        P.nodes[name] = nil -- la carte n'a pas suivi : on ne garde pas un chrono périmé
      elseif s.avWarn and not n.warned and not OurSide(n.side) and left <= P.WARN_AT and left > 0 then
        n.warned = true
        local what = n.kind == "gy" and L["tombe"] or L["explose"]
        local msg = format(L["%s %s dans %s !"], name, what, ns.FormatClock(left))
        if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
          pcall(RaidNotice_AddMessage, RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
        else
          print(ns.PREFIX, msg)
        end
        if SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master") end
      end
    end
  end
end)

---------------------------------------------------------------------------
-- Événements
---------------------------------------------------------------------------
local requestSnapshot = ns.Debounce(1, function()
  SnapshotChar()
  ns.Fire("PVP_CHANGED")
end)

ns.Listen("READY", function()
  local s = ns.db.settings
  if type(s.avTurnIn) ~= "table" then s.avTurnIn = { marks = 3, rep = 250 } end
  if s.avOverlay == nil then s.avOverlay = true end
  if s.avWarn == nil then s.avWarn = true end
  AVData()

  ns.OnEvent("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, OnZone) end)
  ns.OnEvent("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(0.5, OnZone) end)
  ns.OnEvent("AREA_POIS_UPDATED", function()
    if P.inAV then ScanPOIs(not primed) end
  end)
  ns.OnEvent("UPDATE_FACTION", requestSnapshot)
  ns.OnEvent("BAG_UPDATE_DELAYED", requestSnapshot)
  ns.OnEvent("BANKFRAME_CLOSED", requestSnapshot)
  ns.OnEvent("PVP_MATCH_COMPLETE", OnMatchComplete)
  ns.OnEvent("PVP_MATCH_STATE_CHANGED", function() ns.Fire("PVP_CHANGED") end)
  ns.OnEvent("QUEST_COMPLETE", OnQuestComplete)
  ns.OnEvent("QUEST_TURNED_IN", OnQuestTurnedIn)

  C_Timer.After(5, requestSnapshot)
end)
