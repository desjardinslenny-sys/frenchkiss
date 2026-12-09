--[[
  French Kiss - Core.lua
  Données du compte, lecture des recharges, matériaux, métiers, commandes.

  Comment l'add-on « voit » tous les personnages du compte :
  le jeu ne donne accès qu'au personnage connecté. Chaque fois qu'un perso
  se connecte, l'add-on enregistre l'heure réelle de fin de ses recharges
  et ses matériaux dans FrenchKiss_DB (fichier commun au compte). Ensuite, depuis
  n'importe quel perso, il compare simplement ces heures à l'horloge :
  pas besoin que le perso concerné soit connecté pour être prévenu.
]]

local ADDON_NAME, ns = ...
local L = ns.L
ns.name = ADDON_NAME

local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local format = string.format
local tinsert, tsort = table.insert, table.sort

ns.PREFIX = "|cffffd100French Kiss|r"
ns.FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
ns.LOGO = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Textures\\Logo"   -- médaille French Kiss (128 px)
ns.ICON = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Textures\\Icon"   -- même dessin, 64 px

---------------------------------------------------------------------------
-- Objets et recharges suivis
---------------------------------------------------------------------------
ns.ITEMS = {
  arcaniteBar   = { id = 12360, name = L["Barre d'arcanite"] },
  arcaneCrystal = { id = 12363, name = L["Cristal arcanique"] },
  thoriumBar    = { id = 12359, name = L["Barre de thorium"] },
  refinedSalt   = { id = 15409, name = L["Sel de Fonderoc raffiné"] },
  deeprockSalt  = { id = 8150,  name = L["Sel de Fonderoc"] },
}
ns.ITEM_ORDER = { "arcaniteBar", "arcaneCrystal", "thoriumBar", "refinedSalt", "deeprockSalt" }

-- "fallback" : durée utilisée tant que le jeu ne l'a pas donnée
ns.TRACKED = {
  arcanite = {
    name = L["Transmutation d'arcanite"],
    short = "Arcanite",
    done = L["lancée"],
    spellID = 17187,
    profession = 171,                 -- Alchimie
    recipe = true,                    -- visible dans la fenêtre de métier
    product = "arcaniteBar",
    reagents = { arcaneCrystal = 1, thoriumBar = 1 },
    fallback = 47 * 3600,             -- 47 h sur Forever (48 h sur Classic Era)
  },
  salt = {
    name = L["Tamis à sel"],
    short = L["Tamis à sel"],
    done = L["utilisé"],
    spellID = 19566,                  -- sort déclenché par l'objet
    itemID = 15846,
    profession = 165,                 -- Travail du cuir
    product = "refinedSalt",
    reagents = { deeprockSalt = 1 },
    fallback = 71 * 3600,             -- 71 h sur Forever (72 h sur Classic Era)
  },
}
ns.ORDER = { "arcanite", "salt" }

-- Tout ce que rapporte le minage sur Forever (source : base Forever d'AllTheThings).
-- Le nom affiché vient du jeu (donc dans la langue du client) ; ceux-ci servent
-- seulement tant que le jeu n'a pas encore chargé l'objet.
ns.MINING_CATS = {
  ore   = L["Minerais"],
  bar   = L["Barres"],
  rare  = L["Matériaux rares"],
  stone = L["Pierres"],
  gem   = L["Gemmes"],
}
ns.MINING_CAT_ORDER = { "ore", "bar", "rare", "stone", "gem" }
ns.MINING = {
  { id = 2770,   cat = "ore",   name = L["Minerai de cuivre"] },
  { id = 2771,   cat = "ore",   name = L["Minerai d'étain"] },
  { id = 2775,   cat = "ore",   name = L["Minerai d'argent"] },
  { id = 2772,   cat = "ore",   name = L["Minerai de fer"] },
  { id = 2776,   cat = "ore",   name = L["Minerai d'or"] },
  { id = 3858,   cat = "ore",   name = L["Minerai de mithril"] },
  { id = 7911,   cat = "ore",   name = L["Minerai de vrai-argent"] },
  { id = 11370,  cat = "ore",   name = L["Minerai de sombrefer"] },
  { id = 10620,  cat = "ore",   name = L["Minerai de thorium"] },
  { id = 248815, cat = "ore",   name = L["Minerai de thorium lourd"] },   -- Forever
  { id = 249391, cat = "rare",  name = "Pyrite" },                     -- Forever
  { id = 249425, cat = "rare",  name = "Bauxite" },                    -- Forever
  { id = 249426, cat = "rare",  name = L["Pechblende"] },                 -- Forever
  { id = 2835,   cat = "stone", name = L["Pierre brute"] },
  { id = 2836,   cat = "stone", name = L["Pierre grossière"] },
  { id = 2838,   cat = "stone", name = L["Pierre lourde"] },
  { id = 7912,   cat = "stone", name = L["Pierre solide"] },
  { id = 12365,  cat = "stone", name = L["Pierre dense"] },
  { id = 774,    cat = "gem",   name = "Malachite" },
  { id = 818,    cat = "gem",   name = L["Œil de tigre"] },
  { id = 1210,   cat = "gem",   name = L["Ombre-gemme"] },
  { id = 1206,   cat = "gem",   name = L["Agate mousse"] },
  { id = 1705,   cat = "gem",   name = L["Pierre de lune inférieure"] },
  { id = 1529,   cat = "gem",   name = "Jade" },
  { id = 3864,   cat = "gem",   name = "Citrine" },
  { id = 7909,   cat = "gem",   name = L["Aigue-marine"] },
  { id = 7910,   cat = "gem",   name = L["Rubis étoilé"] },
  { id = 9262,   cat = "gem",   name = L["Vitriol noir"] },
  { id = 11382,  cat = "gem",   name = L["Sang de la montagne"] },
  { id = 11754,  cat = "gem",   name = L["Diamant noir"] },
  { id = 12361,  cat = "gem",   name = L["Saphir bleu"] },
  { id = 12799,  cat = "gem",   name = L["Grande opale"] },
  { id = 12364,  cat = "gem",   name = L["Émeraude énorme"] },
  { id = 12800,  cat = "gem",   name = L["Diamant d'Azeroth"] },
  { id = 12363,  cat = "gem",   name = L["Cristal arcanique"] },
  { id = 248819, cat = "gem",   name = L["Cristal gangrené"] },           -- Forever
  { id = 248820, cat = "gem",   name = "Torbernite" },                 -- Forever
  { id = 22202,  cat = "gem",   name = L["Petit éclat d'obsidienne"] },
  { id = 22203,  cat = "gem",   name = L["Grand éclat d'obsidienne"] },
  -- Produits de la fonte (Forever : barres d'azérothium et de thorium lourd en plus)
  { id = 2840,   cat = "bar",   name = L["Barre de cuivre"] },
  { id = 3576,   cat = "bar",   name = L["Barre d'étain"] },
  { id = 2841,   cat = "bar",   name = L["Barre de bronze"] },
  { id = 2842,   cat = "bar",   name = L["Barre d'argent"] },
  { id = 3575,   cat = "bar",   name = L["Barre de fer"] },
  { id = 3577,   cat = "bar",   name = L["Barre d'or"] },
  { id = 3859,   cat = "bar",   name = L["Barre d'acier"] },
  { id = 3860,   cat = "bar",   name = L["Barre de mithril"] },
  { id = 6037,   cat = "bar",   name = L["Barre de vrai-argent"] },
  { id = 11371,  cat = "bar",   name = L["Barre de sombrefer"] },
  { id = 12359,  cat = "bar",   name = L["Barre de thorium"] },
  { id = 249726, cat = "bar",   name = L["Barre d'azérothium"] },       -- Forever
  { id = 251291, cat = "bar",   name = L["Barre de thorium lourd"] },   -- Forever
  { id = 17771,  cat = "bar",   name = L["Barre d'élémentium"] },
}
ns.MINING_SET = {}
for _, item in ipairs(ns.MINING) do ns.MINING_SET[item.id] = item end

-- Recettes de fonte (source : warcraft.wiki.gg, recettes de minage de Forever).
-- reagents = { {itemID, quantité}, ... } ; yield = barres obtenues par fonte.
local COAL = 3857
ns.COAL = COAL
ns.SMELTING = {
  { bar = 2840,   yield = 1, reagents = { { 2770, 1 } } },
  { bar = 3576,   yield = 1, reagents = { { 2771, 1 } } },
  { bar = 2841,   yield = 2, reagents = { { 2840, 1 }, { 3576, 1 } } },
  { bar = 2842,   yield = 1, reagents = { { 2775, 1 } } },
  { bar = 3575,   yield = 1, reagents = { { 2772, 1 } } },
  { bar = 3577,   yield = 1, reagents = { { 2776, 1 } } },
  { bar = 3859,   yield = 1, reagents = { { 3575, 1 }, { COAL, 1 } } },
  { bar = 3860,   yield = 1, reagents = { { 3858, 1 } } },
  { bar = 6037,   yield = 1, reagents = { { 7911, 1 } } },
  { bar = 11371,  yield = 1, reagents = { { 11370, 8 } }, where = L["à la Forge noire"] },
  { bar = 12359,  yield = 1, reagents = { { 10620, 1 } } },
  { bar = 249726, yield = 1, reagents = { { 249426, 2 }, { COAL, 1 } } },
  { bar = 251291, yield = 1, reagents = { { 248815, 1 } }, where = L["à la Fonderie en fusion (camp)"] },
  { bar = 17771,  yield = 1, reagents = { { 18562, 1 }, { 12360, 10 }, { 17010, 1 }, { 18567, 3 } } },
}
-- Noms de secours des composants qui ne sont pas dans la liste du minage
ns.REAGENT_NAMES = {
  [COAL]  = L["Charbon"],
  [12360] = L["Barre d'arcanite"],
  [17010] = L["Noyau ardent"],
  [18562] = L["Minerai d'élémentium"],
  [18567] = L["Fondant élémentaire"],
}
ns.SMELT_BY_BAR, ns.SMELT_BY_ORE = {}, {}
for _, r in ipairs(ns.SMELTING) do
  ns.SMELT_BY_BAR[r.bar] = r
  -- recette « un minerai -> une barre » (le charbon, acheté au marchand, ne compte pas)
  local main
  for _, re in ipairs(r.reagents) do
    if re[1] ~= COAL then
      if main then main = false; break end
      main = re
    end
  end
  if main and ns.MINING_SET[main[1]] and ns.MINING_SET[main[1]].cat ~= "bar" then
    ns.SMELT_BY_ORE[main[1]] = { recipe = r, need = main[2] }
  end
end

-- Objets qui comptent comme récolte (les barres viennent de la forge, pas du filon)
ns.FARM_SET = {}
for _, item in ipairs(ns.MINING) do
  if item.cat ~= "bar" then ns.FARM_SET[item.id] = item end
end

local TRACKED, ORDER, ITEMS = ns.TRACKED, ns.ORDER, ns.ITEMS

local PROFESSION_NAMES = {
  [171] = { "Alchemy", "Alchimie" },
  [165] = { "Leatherworking", "Travail du cuir" },
}

local SPELL_TO_KEY = {}
for key, def in pairs(TRACKED) do SPELL_TO_KEY[def.spellID] = key end

local DEFAULTS = {
  sound = "telephone",  -- telephone | ready | alerte
  rings = 6,            -- sonneries avant « appel manqué »
  interval = 3,         -- secondes entre deux sonneries
  snooze = 15,          -- minutes pour « Plus tard »
  holdInCombat = true,  -- attendre la fin du combat pour sonner
  alts = true,          -- sonner aussi pour les autres persos
  debug = false,        -- affiche l'ID des sorts lancés
  regularity = 1,       -- part des recharges relancées à temps (estimation)
  ahCut = 0.05,         -- taxe de l'hôtel des ventes
  minimapAngle = 200,
  minimapHidden = false,
  autoScan = true,      -- scanne les prix à chaque visite de l'HV
  autoScanEvery = 10,   -- minutes minimum entre deux scans automatiques
  mineOverlay = true,   -- overlay de minage : s'affiche quand tu mines
}

local MIN_COOLDOWN = 60   -- ignore le GCD et les petites recharges
local WRAP = 4294967.296  -- 2^32 ms : correctif connu des recharges très longues

---------------------------------------------------------------------------
-- Petit bus d'événements (jeu + messages internes entre fichiers)
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local gameHandlers, listeners = {}, {}

function ns.OnEvent(event, fn, unit)
  if not gameHandlers[event] then
    local ok = pcall(function()
      if unit then
        eventFrame:RegisterUnitEvent(event, unit)
      else
        eventFrame:RegisterEvent(event)
      end
    end)
    if not ok then return false end -- événement absent de ce client
    gameHandlers[event] = {}
  end
  tinsert(gameHandlers[event], fn)
  return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
  local list = gameHandlers[event]
  if not list then return end
  for i = 1, #list do list[i](...) end
end)

function ns.Listen(message, fn)
  listeners[message] = listeners[message] or {}
  tinsert(listeners[message], fn)
end

function ns.Fire(message, ...)
  local list = listeners[message]
  if not list then return end
  for i = 1, #list do list[i](...) end
end

-- Regroupe les rafales d'événements en un seul appel
function ns.Debounce(delay, fn)
  local queued = false
  return function()
    if queued then return end
    queued = true
    C_Timer.After(delay, function()
      queued = false
      fn()
    end)
  end
end

---------------------------------------------------------------------------
-- Compatibilité API (Forever = API Retail, Classic Era = API Classic)
---------------------------------------------------------------------------
function ns.IsSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) == true
end
local IsSecret = ns.IsSecret

function ns.SafeCall(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c, d = pcall(fn, ...)
  if ok then return a, b, c, d end
  return nil
end
local SafeCall = ns.SafeCall

local function GetSpellCD(spellID)
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = SafeCall(C_Spell.GetSpellCooldown, spellID)
    if type(info) == "table" then return info.startTime, info.duration end
    return nil
  end
  return SafeCall(GetSpellCooldown, spellID)
end
ns.GetSpellCD = GetSpellCD

local function GetItemCD(itemID)
  local fn = (C_Item and C_Item.GetItemCooldown)
    or (C_Container and C_Container.GetItemCooldown)
    or GetItemCooldown
  return SafeCall(fn, itemID)
end
ns.GetItemCD = GetItemCD

function ns.GetItemCount(itemID, includeBank)
  local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
  return SafeCall(fn, itemID, includeBank) or 0
end
local GetItemCountSafe = ns.GetItemCount

function ns.KnowsSpell(spellID)
  if SafeCall(IsPlayerSpell, spellID) then return true end
  if C_SpellBook and SafeCall(C_SpellBook.IsSpellKnown, spellID) then return true end
  return SafeCall(IsSpellKnown, spellID) and true or false
end
local KnowsSpell = ns.KnowsSpell

function ns.SpellName(spellID)
  if C_Spell and C_Spell.GetSpellName then
    return SafeCall(C_Spell.GetSpellName, spellID)
  end
  return (SafeCall(GetSpellInfo, spellID))
end
local SpellName = ns.SpellName

function ns.ItemIcon(itemID)
  local icon = (C_Item and SafeCall(C_Item.GetItemIconByID, itemID)) or SafeCall(GetItemIcon, itemID)
  return icon or ns.FALLBACK_ICON
end

-- Nom de l'objet tel que le jeu l'affiche (langue du client), sinon le nom de secours
function ns.ItemName(itemID, fallback)
  local name = (C_Item and SafeCall(C_Item.GetItemNameByID, itemID)) or SafeCall(GetItemInfo, itemID)
  return name or fallback or (L["objet "] .. itemID)
end

function ns.RequestItemData(itemID)
  if C_Item and C_Item.RequestLoadItemDataByID then
    SafeCall(C_Item.RequestLoadItemDataByID, itemID)
  end
end

function ns.CooldownIcon(key)
  local def = TRACKED[key]
  if def.itemID then return ns.ItemIcon(def.itemID) end
  return ns.ItemIcon(ITEMS[def.product].id)
end

---------------------------------------------------------------------------
-- Mise en forme (en français)
---------------------------------------------------------------------------
local WEEKDAYS = { L["dimanche"], L["lundi"], L["mardi"], L["mercredi"], L["jeudi"], L["vendredi"], L["samedi"] }

function ns.FormatDuration(sec)
  sec = max(0, floor(sec))
  local d = floor(sec / 86400)
  local h = floor((sec % 86400) / 3600)
  local m = floor((sec % 3600) / 60)
  if d > 0 then return format(L["%d j %d h"], d, h) end
  if h > 0 then return format(L["%d h %02d"], h, m) end
  return format("%d min", max(m, 1))
end

function ns.FormatWhen(epoch)
  local day = date("%Y%m%d", epoch)
  local label
  if day == date("%Y%m%d") then
    label = L["aujourd'hui"]
  elseif day == date("%Y%m%d", time() + 86400) then
    label = L["demain"]
  else
    label = WEEKDAYS[tonumber(date("%w", epoch)) + 1]
  end
  return label .. L[" à "] .. date(L["%Hh%M"], epoch)
end

function ns.FormatAgo(epoch)
  if not epoch then return L["jamais"] end
  local d = time() - epoch
  if d < 90 then return L["à l'instant"] end
  return format(L["il y a %s"], ns.FormatDuration(d))
end

function ns.Decimal(x, digits)
  local s = format("%." .. (digits or 1) .. "f", x)
  if ns.IS_FR then s = s:gsub("%.", ",") end -- virgule décimale en français
  return s
end

local function Thousands(n)
  local sep = ns.IS_FR and " " or "," -- 42 000 en français, 42,000 en anglais
  local s = tostring(n):reverse():gsub("(%d%d%d)", "%1" .. sep):reverse()
  return (s:gsub("^[ ,]", ""))
end
ns.Thousands = Thousands

-- 123456 pc -> "12 po 34 pa" ; short = arrondi à la pièce d'or au-delà de 10 po
function ns.FormatMoney(copper, short)
  if not copper then return "-" end
  local neg = copper < 0
  copper = abs(floor(copper + 0.5))
  local g = floor(copper / 10000)
  local s = floor((copper % 10000) / 100)
  local c = copper % 100
  local str
  if g > 0 then
    if s == 0 or (short and g >= 10) then
      str = Thousands(g) .. L[" po"]
    else
      str = format(L["%s po %d pa"], Thousands(g), s)
    end
  elseif s > 0 then
    str = (c == 0 or short) and format(L["%d pa"], s) or format(L["%d pa %d pc"], s, c)
  else
    str = format(L["%d pc"], c)
  end
  return (neg and "-" or "") .. str
end

function ns.ClassColor(key)
  local c = ns.db and ns.db.chars[key]
  local cc = c and c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
  if cc then return cc.r, cc.g, cc.b, cc.colorStr end
  return 0.9, 0.9, 0.9, nil
end

function ns.ColoredName(key)
  local c = ns.db.chars[key]
  local name = (c and c.name) or key
  local _, _, _, hex = ns.ClassColor(key)
  if hex then return "|c" .. hex .. name .. "|r" end
  return name
end

---------------------------------------------------------------------------
-- Données sauvegardées
---------------------------------------------------------------------------
local db, charDB

local function InitDB()
  -- reprise des données d'Allô CD (fichier SavedVariables renommé en FrenchKiss.lua)
  if not FrenchKiss_DB and type(AlloCD_DB) == "table" then FrenchKiss_DB = AlloCD_DB end
  AlloCD_DB = nil
  FrenchKiss_DB = FrenchKiss_DB or {}
  db = FrenchKiss_DB
  db.settings = db.settings or {}
  for k, v in pairs(DEFAULTS) do
    if db.settings[k] == nil then db.settings[k] = v end
  end
  db.chars = db.chars or {}
  db.prices = db.prices or {}
  db.durations = db.durations or {}
  db.mining = db.mining or { since = time(), farmed = {} }
  db.mining.farmed = db.mining.farmed or {}

  local name, realm = UnitFullName("player")
  name = name or UnitName("player")
  if not realm or realm == "" then
    realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or GetRealmName() or "?"
  end
  local key = name .. "-" .. realm
  db.chars[key] = db.chars[key] or {}
  charDB = db.chars[key]
  charDB.cds = charDB.cds or {}
  charDB.mats = charDB.mats or {}
  charDB.mining = charDB.mining or {}
  charDB.name = name
  charDB.realm = GetRealmName() or realm
  charDB.class = select(2, UnitClass("player"))
  charDB.level = UnitLevel("player")
  charDB.lastSeen = time()

  ns.db, ns.charKey, ns.charDB = db, key, charDB
end

-- Liste triée des persos : le perso connecté d'abord, puis par nom
function ns.SortedChars()
  local keys = {}
  for k in pairs(db.chars) do tinsert(keys, k) end
  tsort(keys, function(a, b)
    if a == ns.charKey then return true end
    if b == ns.charKey then return false end
    return a < b
  end)
  return keys
end

function ns.Duration(key)
  return db.durations[key] or TRACKED[key].fallback
end

-- Enregistre une fin de recharge. Un écart de plus de 2 min = nouveau cycle.
local function SetEnd(key, remaining, duration)
  local e = charDB.cds[key]
  if not e then
    e = {}
    charDB.cds[key] = e
  end
  local newEnd = time() + floor(remaining + 0.5)
  if duration and duration > MIN_COOLDOWN then
    e.duration = floor(duration + 0.5)
    db.durations[key] = e.duration
  end
  if not e.endsAt or abs(newEnd - e.endsAt) > 120 then
    e.endsAt = newEnd
    e.alerted = false
    e.snoozeUntil = nil
    return true
  end
  return false
end

-- Le perso possède la recette ou l'objet, sans recharge connue pour l'instant
local function MarkKnown(key)
  if not charDB.cds[key] then
    charDB.cds[key] = { endsAt = 0, alerted = true }
    return true
  end
  return false
end

---------------------------------------------------------------------------
-- Métiers
---------------------------------------------------------------------------
local function ReadProfessions()
  local found
  if GetProfessions and GetProfessionInfo then
    found = {}
    local p1, p2 = GetProfessions()
    for _, idx in pairs({ p1 or false, p2 or false }) do
      if idx then
        local _, _, rank, _, _, _, skillLine = GetProfessionInfo(idx)
        if skillLine then found[skillLine] = rank or 0 end
      end
    end
  elseif GetNumSkillLines and GetSkillLineInfo then
    found = {}
    for i = 1, GetNumSkillLines() do
      local skillName, isHeader, _, rank = GetSkillLineInfo(i)
      if skillName and not isHeader then
        for id, names in pairs(PROFESSION_NAMES) do
          if skillName == names[1] or skillName == names[2] then found[id] = rank or 0 end
        end
      end
    end
  end
  if found then charDB.professions = found end
end

-- true / false, ou nil si le jeu ne permet pas de savoir
function ns.HasProfession(key, charKey)
  local c = db.chars[charKey or ns.charKey]
  local profs = c and c.professions
  if not profs then return nil end
  return profs[TRACKED[key].profession] ~= nil
end

---------------------------------------------------------------------------
-- Lecture des recharges
---------------------------------------------------------------------------
local pendingScan = false

function ns.ScanCooldowns()
  if not charDB then return end
  if InCombatLockdown() then
    pendingScan = true
    return
  end
  pendingScan = false

  local changed = false
  local now = GetTime()
  for _, key in ipairs(ORDER) do
    local def = TRACKED[key]
    local start, duration
    if def.itemID then
      start, duration = GetItemCD(def.itemID)
    else
      start, duration = GetSpellCD(def.spellID)
    end

    if start and duration and not IsSecret(start) and not IsSecret(duration)
      and type(start) == "number" and type(duration) == "number"
      and start > 0 and duration > MIN_COOLDOWN then
      if start > now + 1 then start = start - WRAP end
      local remaining = start + duration - now
      if remaining > 0 and remaining <= duration + 5 then
        changed = SetEnd(key, remaining, duration) or changed
      end
    end

    if def.itemID then
      -- le tamis peut traîner dans les sacs d'un ingénieur : on vérifie le métier
      if GetItemCountSafe(def.itemID) > 0 and ns.HasProfession(key) ~= false then
        changed = MarkKnown(key) or changed
      end
    elseif KnowsSpell(def.spellID) then
      changed = MarkKnown(key) or changed
    end
  end
  if changed then ns.Fire("DATA_CHANGED") end
end

-- Fenêtre de métier ouverte : seconde source, utile si l'API du sort ne dit rien
function ns.ScanTradeSkill()
  if not charDB or InCombatLockdown() then return end
  local changed = false
  for _, key in ipairs(ORDER) do
    local def = TRACKED[key]
    if def.recipe then
      local handled = false
      if C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo then
        local info = SafeCall(C_TradeSkillUI.GetRecipeInfo, def.spellID)
        if type(info) == "table" and info.learned then
          handled = true
          changed = MarkKnown(key) or changed
          local cd = SafeCall(C_TradeSkillUI.GetRecipeCooldown, def.spellID)
          if type(cd) == "number" and not IsSecret(cd) and cd > MIN_COOLDOWN then
            changed = SetEnd(key, cd) or changed
          end
        end
      end
      if not handled and GetNumTradeSkills and GetTradeSkillInfo and GetTradeSkillCooldown then
        local target = SpellName(def.spellID)
        local n = SafeCall(GetNumTradeSkills) or 0
        for i = 1, n do
          if target and SafeCall(GetTradeSkillInfo, i) == target then
            changed = MarkKnown(key) or changed
            local cd = SafeCall(GetTradeSkillCooldown, i)
            if type(cd) == "number" and cd > MIN_COOLDOWN then
              changed = SetEnd(key, cd) or changed
            end
            break
          end
        end
      end
    end
  end
  if changed then ns.Fire("DATA_CHANGED") end
end

---------------------------------------------------------------------------
-- Matériaux (sacs + banque) : combien de crafts ce perso peut lancer
---------------------------------------------------------------------------
function ns.RecordMats()
  if not charDB then return end
  for key, def in pairs(TRACKED) do
    local counts, possible = {}, nil
    for itemKey, qty in pairs(def.reagents) do
      local n = GetItemCountSafe(ITEMS[itemKey].id, true)
      counts[itemKey] = n
      local crafts = floor(n / qty)
      possible = possible and min(possible, crafts) or crafts
    end
    charDB.mats[key] = { possible = possible or 0, counts = counts, t = time() }
  end
  -- stock de minage de ce perso (sacs + banque), seulement les objets présents
  local mining = {}
  for _, item in ipairs(ns.MINING) do
    local n = GetItemCountSafe(item.id, true)
    if n > 0 then mining[item.id] = n end
  end
  charDB.mining = mining
  ns.Fire("DATA_CHANGED")
end

---------------------------------------------------------------------------
-- Butin de minage récolté (session + depuis la dernière remise à zéro)
---------------------------------------------------------------------------
ns.miningSession = {}

-- Statistiques de la session de minage, pour l'overlay.
-- Temps actif : les pauses de plus de 5 min entre deux récoltes ne comptent pas,
-- pour que le rythme par heure reste juste après une pause.
local IDLE_CAP = 300
local NODE_GAP = 4     -- secours : butins rapprochés de moins de 4 s = même filon
local stats = { nodes = 0, active = 0, nodeGUIDs = {}, guidWorks = false }
ns.mineStats = stats

function ns.MiningActiveTime()
  if not stats.lastLoot then return 0 end
  return stats.active + min(GetTime() - stats.lastLoot, IDLE_CAP)
end

-- Filons : on compte les filons distincts (GUID de l'objet qu'on fouille)
local function OnLootOpened()
  if not GetLootSourceInfo or not GetNumLootItems then return end
  for slot = 1, (SafeCall(GetNumLootItems) or 0) do
    local link = SafeCall(GetLootSlotLink, slot)
    local id = type(link) == "string" and not IsSecret(link) and tonumber(link:match("item:(%d+)"))
    if id and ns.FARM_SET[id] then
      local guid = SafeCall(GetLootSourceInfo, slot)
      if type(guid) == "string" and not IsSecret(guid) and guid:find("^GameObject") then
        stats.guidWorks = true
        if not stats.nodeGUIDs[guid] then
          stats.nodeGUIDs[guid] = true
          stats.nodes = stats.nodes + 1
        end
      end
      return
    end
  end
end

-- "Vous recevez du butin : %sx%d." -> motif Lua, dans la langue du client
local function FormatToPattern(fmt)
  if type(fmt) ~= "string" then return nil end
  local p = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
  p = p:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
  p = p:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
  return "^" .. p .. "$"
end
local LOOT_MULTI = FormatToPattern(LOOT_ITEM_SELF_MULTIPLE)
local LOOT_SINGLE = FormatToPattern(LOOT_ITEM_SELF)

local function OnLootMessage(text, ...)
  if type(text) ~= "string" or IsSecret(text) then return end
  local guid = select(11, ...)
  if type(guid) == "string" and not IsSecret(guid) and guid ~= "" and guid ~= UnitGUID("player") then return end
  local link, qty
  if LOOT_MULTI then link, qty = text:match(LOOT_MULTI) end
  if not link and LOOT_SINGLE then link = text:match(LOOT_SINGLE) end
  if not link then return end
  local id = tonumber(link:match("item:(%d+)"))
  if not id or not ns.FARM_SET[id] then return end
  qty = tonumber(qty) or 1
  ns.miningSession[id] = (ns.miningSession[id] or 0) + qty
  db.mining.farmed[id] = (db.mining.farmed[id] or 0) + qty

  local now = GetTime()
  if stats.lastLoot then
    stats.active = stats.active + min(now - stats.lastLoot, IDLE_CAP)
  else
    stats.startedAt = time()
  end
  if not stats.guidWorks and (not stats.lastLoot or now - stats.lastLoot > NODE_GAP) then
    stats.nodes = stats.nodes + 1
  end
  stats.lastLoot = now
  stats.lastItem, stats.lastItemAt = id, now
  ns.Fire("MINING_LOOT", id, qty)
  ns.Fire("DATA_CHANGED")
end

-- Nouvelle session : vide le compteur de session et les stats de l'overlay
function ns.ResetMiningSession()
  wipe(ns.miningSession)
  wipe(stats.nodeGUIDs)
  stats.nodes, stats.active = 0, 0
  stats.lastLoot, stats.startedAt, stats.lastItem, stats.lastItemAt = nil, nil, nil, nil
  ns.Fire("MINING_LOOT")
  ns.Fire("DATA_CHANGED")
end

function ns.ResetMiningFarm()
  db.mining = { since = time(), farmed = {} }
  ns.ResetMiningSession()
end

---------------------------------------------------------------------------
-- Détection du lancer
---------------------------------------------------------------------------
local function OnSpellcastSucceeded(unit, _, spellID)
  if unit ~= "player" or spellID == nil or IsSecret(spellID) then return end
  if db.settings.debug then
    print(ns.PREFIX, format(L["sort lancé : %s (ID %s)"], SpellName(spellID) or "?", tostring(spellID)))
  end
  local key = SPELL_TO_KEY[spellID]
  if not key then return end
  local def = TRACKED[key]
  SetEnd(key, ns.Duration(key)) -- estimation provisoire
  ns.Fire("DATA_CHANGED")
  C_Timer.After(2, ns.ScanCooldowns) -- vraie valeur
  C_Timer.After(3, ns.RecordMats)
  C_Timer.After(15, ns.ScanCooldowns)
  C_Timer.After(2.5, function()
    local e = charDB.cds[key]
    if e and e.endsAt and e.endsAt > time() then
      print(ns.PREFIX, format(L["%s %s : je t'appelle %s (dans %s)."],
        def.name, def.done, ns.FormatWhen(e.endsAt), ns.FormatDuration(e.endsAt - time())))
    end
  end)
end

---------------------------------------------------------------------------
-- Commandes
---------------------------------------------------------------------------
local function PrintList()
  print(ns.PREFIX, L["recharges de tes personnages :"])
  local t = time()
  local any = false
  for _, ck in ipairs(ns.SortedChars()) do
    local c = db.chars[ck]
    local parts = {}
    for _, key in ipairs(ORDER) do
      local e = c.cds and c.cds[key]
      if e then
        local def = TRACKED[key]
        if not e.endsAt or e.endsAt <= t then
          tinsert(parts, def.short .. L[" |cff4fd08aprêt|r"])
        else
          tinsert(parts, format("%s |cffffc354%s|r", def.short, ns.FormatDuration(e.endsAt - t)))
        end
      end
    end
    if #parts > 0 then
      any = true
      print("  " .. ns.ColoredName(ck) .. " : " .. table.concat(parts, " · "))
    end
  end
  if not any then
    print(L["  Rien pour l'instant. Connecte chaque perso une fois pour qu'il apparaisse."])
  end
end

local function PrintDiag()
  local version, _, _, toc = GetBuildInfo()
  print(ns.PREFIX, format(L["diagnostic (client %s, interface %s)"], tostring(version), tostring(toc)))
  for _, key in ipairs(ORDER) do
    local def = TRACKED[key]
    local s, d
    if def.itemID then s, d = GetItemCD(def.itemID) else s, d = GetSpellCD(def.spellID) end
    print(format(L["  %s : sort %d « %s », connu=%s, métier=%s, recharge brute start=%s durée=%s"],
      def.short, def.spellID, SpellName(def.spellID) or "?", tostring(KnowsSpell(def.spellID)),
      tostring(ns.HasProfession(key)), tostring(s), tostring(d)))
  end
  print(format(L["  Auctionator : %s · hôtel des ventes moderne : %s"],
    (Auctionator and Auctionator.API) and L["oui"] or L["non"],
    (C_AuctionHouse and C_AuctionHouse.SendSearchQuery) and L["oui"] or L["non"]))
end

local function PrintHelp()
  print(ns.PREFIX, L["commandes :"])
  print(L["  /fk : ouvre la fenêtre"])
  print(L["  /fk liste : recharges dans le chat"])
  print(L["  /fk test : simule un appel"])
  print(L["  /fk scan : scanne les prix (hôtel des ventes ouvert)"])
  print(L["  /fk prix <objet> <po> : prix manuel (arcanite, cristal, thorium, raffine, sel)"])
  print(L["  /fk son telephone | ready | alerte : choisit la sonnerie"])
  print(L["  /fk sonneries <1-20> · /fk intervalle <2-30> · /fk rappel <min>"])
  print(L["  /fk minage : onglet minage · /fk minage reset : remet le compteur à zéro"])
  print(L["  /fk minage overlay on|off : overlay de minage · /fk minage session : nouvelle session"])
  print(L["  /fk calendrier · /fk alertes · /fk membres : section French Kiss"])
  print(L["  /fk synchro : redemande le calendrier · /fk officiers <rang> : rangs qui gèrent le calendrier (chef de guilde)"])
  print(L["  /fk eco : section Économie"])
  print(L["  /fk pvp : Alterac (réputation) · /fk bases : timers des bases"])
  print(L["  /fk overlay on|off : cadre des timers en BG · /fk apercu : essai de l'overlay"])
  print(L["  /fk marques 3 250 : barème des marques · /fk alterac reset : efface l'historique"])
  print(L["  /fk autoscan on|off : scan des prix à chaque visite de l'HV"])
  print(L["  /fk combat on|off · /fk rerolls on|off · /fk minimap"])
  print(L["  /fk oublier <nom> : retire un perso de la liste"])
  print(L["  /fk reset : efface les recharges du perso connecté"])
  print(L["  /fk diag · /fk debug : outils de debug"])
end

local function OnOff(arg, value)
  if arg == "on" then return true end
  if arg == "off" then return false end
  return not value
end

local SOUND_ALIASES = {
  telephone = "telephone", ["téléphone"] = "telephone", tel = "telephone", ["1"] = "telephone",
  ready = "ready", ["2"] = "ready",
  alerte = "alerte", alert = "alerte", ["3"] = "alerte",
}

local PRICE_ALIASES = {
  arcanite = "arcaniteBar", barre = "arcaniteBar",
  cristal = "arcaneCrystal", crystal = "arcaneCrystal",
  thorium = "thoriumBar",
  raffine = "refinedSalt", ["raffiné"] = "refinedSalt",
  sel = "deeprockSalt",
  bar = "arcaniteBar", crystal = "arcaneCrystal", refined = "refinedSalt", salt = "deeprockSalt",
}

-- Commandes en anglais (jeu en anglais) : même effet que les commandes françaises
local CMD_ALIASES = {
  list = "liste", price = "prix", sound = "son", rings = "sonneries", interval = "intervalle", snooze = "rappel",
  alts = "rerolls", mining = "minage", forget = "oublier", calendar = "calendrier", alerts = "alertes",
  members = "membres", economy = "eco", sync = "synchro", officers = "officiers", preview = "apercu", marks = "marques",
}

SLASH_FRENCHKISS1 = "/fk"
SLASH_FRENCHKISS2 = "/frenchkiss"
SLASH_FRENCHKISS3 = "/allo"
SlashCmdList.FRENCHKISS = function(msg)
  if not db then return end
  local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  cmd = CMD_ALIASES[cmd] or cmd
  arg = arg or ""
  local larg = arg:lower()
  local s = db.settings

  if cmd == "" then
    if ns.ToggleMain then ns.ToggleMain() else PrintList() end
  elseif cmd == "liste" then
    ns.ScanCooldowns()
    PrintList()
  elseif cmd == "test" then
    ns.TestCall()
  elseif cmd == "scan" then
    if ns.Market.CanScan() then ns.Market.StartScan()
    else print(ns.PREFIX, L["ouvre l'hôtel des ventes pour scanner les prix."]) end
  elseif cmd == "prix" then
    local what, value = larg:match("^(%S+)%s*(.-)$")
    local itemKey = what and PRICE_ALIASES[what]
    local gold = value and tonumber((value:gsub(",", ".")))
    if itemKey and gold then
      ns.Market.SetManualPrice(ITEMS[itemKey].id, floor(gold * 10000 + 0.5))
      print(ns.PREFIX, format(L["%s : %s (prix manuel)."], ITEMS[itemKey].name, ns.FormatMoney(gold * 10000)))
    else
      print(ns.PREFIX, L["exemple : /fk prix arcanite 24,5  (objets : arcanite, cristal, thorium, raffine, sel)"])
    end
  elseif cmd == "son" then
    local choice = SOUND_ALIASES[larg]
    if choice then
      s.sound = choice
      ns.PlayRingSound()
      print(ns.PREFIX, L["sonnerie : "] .. choice)
    else
      print(ns.PREFIX, L["sonneries possibles : telephone, ready, alerte (actuelle : "] .. s.sound .. ")")
    end
  elseif cmd == "sonneries" then
    local n = tonumber(larg)
    if n then s.rings = max(1, min(20, floor(n))) end
    print(ns.PREFIX, format(L["%d sonneries avant l'appel manqué."], s.rings))
  elseif cmd == "intervalle" then
    local n = tonumber(larg)
    if n then s.interval = max(2, min(30, n)) end
    print(ns.PREFIX, format(L["une sonnerie toutes les %s s."], tostring(s.interval)))
  elseif cmd == "rappel" then
    local n = tonumber(larg)
    if n then s.snooze = max(1, min(240, floor(n))) end
    print(ns.PREFIX, format(L["« Plus tard » rappelle dans %d min."], s.snooze))
  elseif cmd == "combat" then
    s.holdInCombat = OnOff(larg, s.holdInCombat)
    print(ns.PREFIX, s.holdInCombat and L["j'attends la fin du combat pour sonner."] or L["je sonne même en combat."])
  elseif cmd == "rerolls" then
    s.alts = OnOff(larg, s.alts)
    print(ns.PREFIX, s.alts and L["je sonne pour tous tes persos."] or L["je ne sonne que pour le perso connecté."])
  elseif cmd == "minimap" then
    s.minimap = s.minimap or {}
    s.minimap.hide = not s.minimap.hide
    ns.Fire("MINIMAP_CHANGED")
    print(ns.PREFIX, s.minimap.hide and L["bouton de minicarte masqué."] or L["bouton de minicarte affiché."])
  elseif cmd == "autoscan" then
    s.autoScan = OnOff(larg, s.autoScan)
    print(ns.PREFIX, s.autoScan and L["scan automatique des prix à chaque visite de l'HV."] or L["scan automatique désactivé (bouton « Scanner l'HV »)."])
  elseif cmd == "minage" then
    if larg == "reset" then
      ns.ResetMiningFarm()
      print(ns.PREFIX, L["compteur de minage remis à zéro."])
    elseif larg == "session" then
      ns.ResetMiningSession()
      print(ns.PREFIX, L["nouvelle session de minage."])
    elseif larg == "overlay" or larg == "overlay on" or larg == "overlay off" then
      local v = larg:match("overlay (%a+)")
      if ns.SetMiningOverlay then ns.SetMiningOverlay(OnOff(v, s.mineOverlay)) end
      print(ns.PREFIX, s.mineOverlay and L["overlay de minage activé : il s'affiche quand tu mines."] or L["overlay de minage désactivé."])
    else
      if ns.ShowTab then ns.ShowTab(3) end
    end
  elseif cmd == "guilde" or cmd == "guild" or cmd == "calendrier" or cmd == "cal" then
    if ns.ShowSection then ns.ShowSection("guild", 1) end
  elseif cmd == "alertes" or cmd == "alerte" then
    if ns.ShowSection then ns.ShowSection("guild", 2) end
  elseif cmd == "membres" then
    if ns.ShowSection then ns.ShowSection("guild", 3) end
  elseif cmd == "eco" or cmd == "economie" or cmd == "économie" then
    if ns.ShowSection then ns.ShowSection("eco", 1) end
  elseif cmd == "synchro" then
    ns.Calendar.Sync(true)
    print(ns.PREFIX, L["demande de synchronisation du calendrier envoyée."])
  elseif cmd == "officiers" then
    local n = tonumber(larg)
    if n and n >= 0 and n <= 9 and ns.Calendar.SetOfficerRank(floor(n)) then
      print(ns.PREFIX, format(L["les rangs 0 à %d gèrent maintenant le calendrier."], floor(n)))
    else
      print(ns.PREFIX, format(L["rangs qui gèrent le calendrier : 0 à %d (0 = chef de guilde). Le chef change ce réglage avec /fk officiers <rang>."], ns.Guild.OfficerRank()))
    end
  elseif cmd == "pvp" or cmd == "alterac" or cmd == "av" then
    if larg == "reset" then
      local av = ns.PvP.AVData()
      if av then wipe(av.history) end
      ns.Fire("PVP_CHANGED")
      print(ns.PREFIX, L["historique d'Alterac de ce perso effacé."])
    elseif ns.ShowSection then
      ns.ShowSection("pvp", 1, 1)
    end
  elseif cmd == "bases" then
    if ns.ShowSection then ns.ShowSection("pvp", 1, 2) end
  elseif cmd == "overlay" then
    s.avOverlay = OnOff(larg, s.avOverlay)
    ns.Fire("PVP_CHANGED")
    print(ns.PREFIX, s.avOverlay and L["overlay des timers affiché en Alterac."] or L["overlay des timers masqué."])
  elseif cmd == "apercu" or cmd == "aperçu" then
    ns.PvP.StartPreview()
    print(ns.PREFIX, L["aperçu de l'overlay pendant 45 s : glisse son titre pour le placer."])
  elseif cmd == "marques" then
    local a, b = larg:match("^(%d+)%D+(%d+)$")
    a, b = tonumber(a), tonumber(b)
    if a and b and a >= 1 and a <= 30 and b >= 1 and b <= 5000 then
      s.avTurnIn.marks, s.avTurnIn.rep, s.avTurnIn.auto = a, b, false
      ns.Fire("PVP_CHANGED")
    end
    print(ns.PREFIX, format(L["barème : %d marques = %d rép (exemple : /fk marques 3 250)."], s.avTurnIn.marks, s.avTurnIn.rep))
  elseif cmd == "oublier" then
    local target
    for ck, c in pairs(db.chars) do
      if ck:lower() == larg or (c.name and c.name:lower() == larg) then target = ck end
    end
    if target and target ~= ns.charKey then
      db.chars[target] = nil
      ns.Fire("DATA_CHANGED")
      print(ns.PREFIX, target .. L[" retiré de la liste."])
    else
      print(ns.PREFIX, L["perso introuvable (ou c'est le perso connecté)."])
    end
  elseif cmd == "reset" then
    wipe(charDB.cds)
    ns.ScanCooldowns()
    ns.Fire("DATA_CHANGED")
    print(ns.PREFIX, L["recharges de ce perso effacées puis relues."])
  elseif cmd == "diag" then
    PrintDiag()
  elseif cmd == "debug" then
    s.debug = not s.debug
    print(ns.PREFIX, "debug " .. (s.debug and L["activé"] or L["désactivé"]) .. ".")
  else
    PrintHelp()
  end
end

---------------------------------------------------------------------------
-- Événements
---------------------------------------------------------------------------
local requestScan = ns.Debounce(1, function() ns.ScanCooldowns() end)
local requestMats = ns.Debounce(2, function() ns.RecordMats() end)
local requestTrade = ns.Debounce(0.5, function() ns.ScanTradeSkill() end)
local requestNames = ns.Debounce(1, function() ns.Fire("ITEM_NAMES") end)

ns.OnEvent("PLAYER_LOGIN", function()
  InitDB()
  ReadProfessions()

  ns.OnEvent("SPELL_UPDATE_COOLDOWN", requestScan)
  ns.OnEvent("BAG_UPDATE_COOLDOWN", requestScan)
  ns.OnEvent("BAG_UPDATE_DELAYED", requestMats)
  ns.OnEvent("BANKFRAME_CLOSED", requestMats)
  ns.OnEvent("UNIT_SPELLCAST_SUCCEEDED", OnSpellcastSucceeded, "player")
  ns.OnEvent("TRADE_SKILL_SHOW", requestTrade)
  ns.OnEvent("TRADE_SKILL_UPDATE", requestTrade)
  ns.OnEvent("TRADE_SKILL_LIST_UPDATE", requestTrade)
  ns.OnEvent("SKILL_LINES_CHANGED", ReadProfessions)
  ns.OnEvent("CHAT_MSG_LOOT", OnLootMessage)
  ns.OnEvent("LOOT_OPENED", OnLootOpened)
  ns.OnEvent("GET_ITEM_INFO_RECEIVED", requestNames)
  for _, item in ipairs(ns.MINING) do ns.RequestItemData(item.id) end
  for id in pairs(ns.REAGENT_NAMES) do ns.RequestItemData(id) end
  ns.OnEvent("PLAYER_REGEN_ENABLED", function()
    if pendingScan then ns.ScanCooldowns() end
  end)
  ns.OnEvent("PLAYER_LOGOUT", function()
    charDB.lastSeen = time()
    ns.ScanCooldowns()
  end)

  ns.Fire("READY")

  -- les recharges et les sacs arrivent du serveur un peu après la connexion
  C_Timer.After(5, function()
    ReadProfessions()
    ns.ScanCooldowns()
    ns.RecordMats()
    ns.Fire("DATA_CHANGED")
  end)
end)
