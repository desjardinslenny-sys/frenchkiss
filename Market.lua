--[[
  French Kiss - Market.lua
  Prix à l'hôtel des ventes et estimation des gains.

  Sources de prix, de la plus fiable à la moins fiable :
    1. scan de l'add-on (bouton « Scanner l'HV ») ou prix saisi à la main :
       on garde le plus récent des deux ;
    2. Auctionator, s'il est installé (dernier prix qu'il connaît).

  Prix retenu pour un objet : moyenne des 5 unités les moins chères, pour ne
  pas se laisser piéger par une seule unité bradée.
]]

local _, ns = ...
local L = ns.L

local floor, min = math.floor, math.min
local tinsert, tremove, tsort = table.insert, table.remove, table.sort

local M = {}
ns.Market = M

local SAMPLE_UNITS = 5   -- unités prises en compte pour le prix
local TIMEOUT = 6        -- secondes d'attente max par objet
local DAYS_PER_MONTH = 30

-- Objets dont on suit le prix : ceux des crafts, puis tout le minage
local WATCHED, SCAN_LIST = {}, {}
local function Watch(id)
  if not WATCHED[id] then
    WATCHED[id] = true
    tinsert(SCAN_LIST, id)
  end
end
for _, key in ipairs(ns.ITEM_ORDER) do Watch(ns.ITEMS[key].id) end
for _, item in ipairs(ns.MINING) do Watch(item.id) end
M.SCAN_COUNT = #SCAN_LIST

---------------------------------------------------------------------------
-- Prix
---------------------------------------------------------------------------
local function Record(itemID, create)
  local prices = ns.db.prices
  if create and not prices[itemID] then prices[itemID] = {} end
  return prices[itemID]
end

local function AuctionatorPrice(itemID)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if api and api.GetAuctionPriceByItemID then
    local p = ns.SafeCall(api.GetAuctionPriceByItemID, ns.name, itemID)
    if type(p) == "number" and p > 0 then return p end
  end
  return nil
end

-- prix (pc), source ("HV", "manuel", "Auctionator"), date
function M.GetPrice(itemID)
  local rec = Record(itemID)
  local scan = rec and rec.scan
  local manual = rec and rec.manual
  if scan and manual then
    if (manual.t or 0) >= (scan.t or 0) then return manual.p, "manuel", manual.t end
    return scan.p, "HV", scan.t
  end
  if manual then return manual.p, "manuel", manual.t end
  if scan then return scan.p, "HV", scan.t end
  local a = AuctionatorPrice(itemID)
  if a then return a, "Auctionator", nil end
  return nil
end

function M.SetManualPrice(itemID, copper)
  Record(itemID, true).manual = { p = copper, t = time() }
  ns.Fire("DATA_CHANGED")
end

function M.ClearManualPrice(itemID)
  local rec = Record(itemID)
  if rec then rec.manual = nil end
  ns.Fire("DATA_CHANGED")
end

---------------------------------------------------------------------------
-- Estimation des gains
---------------------------------------------------------------------------
function M.CharsWith(key)
  local n = 0
  for _, c in pairs(ns.db.chars) do
    if c.cds and c.cds[key] then n = n + 1 end
  end
  return n
end

-- Détail d'un craft. Si un prix manque : r.missing = nom de l'objet.
function M.Craft(key)
  local def = ns.TRACKED[key]
  local s = ns.db.settings
  local r = {
    key = key,
    chars = M.CharsWith(key),
    perChar = (DAYS_PER_MONTH * 86400 / ns.Duration(key)) * s.regularity,
  }
  local sell = M.GetPrice(ns.ITEMS[def.product].id)
  if not sell then r.missing = ns.ITEMS[def.product].name end
  local cost = 0
  for itemKey, qty in pairs(def.reagents) do
    local p = M.GetPrice(ns.ITEMS[itemKey].id)
    if p then cost = cost + p * qty else r.missing = r.missing or ns.ITEMS[itemKey].name end
  end
  if r.missing then return r end
  r.sell = sell
  r.revenue = sell * (1 - s.ahCut)
  r.cost = cost
  r.profit = r.revenue - cost
  r.monthly = r.profit * r.perChar * r.chars
  return r
end

-- total (pc) ou nil si aucun craft n'est chiffrable ; détails par craft
function M.Monthly()
  local total, any = 0, false
  local details = {}
  for _, key in ipairs(ns.ORDER) do
    local r = M.Craft(key)
    details[key] = r
    if r.monthly and r.chars > 0 then
      total = total + r.monthly
      any = true
    end
  end
  return any and total or nil, details
end

---------------------------------------------------------------------------
-- Minage : valeur du stock et du butin récolté
---------------------------------------------------------------------------
local function ValueOf(counts, cut)
  local total, unpriced = 0, 0
  for id, n in pairs(counts) do
    local p = M.GetPrice(id)
    if p then total = total + p * n * cut else unpriced = unpriced + 1 end
  end
  return total, unpriced
end

-- Fonte : vaut-il mieux vendre le minerai ou la barre ?
-- Rend, par minerai fondu : gain (pc, taxe HV déduite des deux côtés), prix de
-- la barre, prix du minerai. nil si la recette n'existe pas ou qu'un prix manque.
-- Le charbon (marchand) est déduit seulement si un prix est connu.
function M.SmeltInfo(oreID)
  local s = ns.SMELT_BY_ORE[oreID]
  if not s then return nil end
  local r = s.recipe
  local cut = 1 - ns.db.settings.ahCut
  local barPrice, orePrice = M.GetPrice(r.bar), M.GetPrice(oreID)
  local info = { bar = r.bar, need = s.need, yield = r.yield, where = r.where, barPrice = barPrice, orePrice = orePrice }
  for _, re in ipairs(r.reagents) do
    if re[1] == ns.COAL then info.coal = re[2] end
  end
  if not barPrice or not orePrice then return info end
  local coalCost = info.coal and ((M.GetPrice(ns.COAL) or 0) * info.coal / s.need) or 0
  info.gain = barPrice * cut * r.yield / s.need - orePrice * cut - coalCost
  return info
end

-- Gain total si on fond ce qui vaut la peine d'être fondu (counts = {id = n})
-- -> gain (pc), liste triée { {id, qty, gain}, ... }
function M.SmeltGain(counts)
  local total, list = 0, {}
  for id, n in pairs(counts) do
    local info = M.SmeltInfo(id)
    local usable = info and floor(n / info.need) * info.need or 0
    if info and info.gain and info.gain > 0 and usable > 0 then
      local g = info.gain * usable
      total = total + g
      tinsert(list, { id = id, qty = usable, gain = g, bar = info.bar })
    end
  end
  tsort(list, function(a, b) return a.gain > b.gain end)
  return total, list
end

-- Session de minage pour l'overlay : objets récoltés triés par valeur
function M.Session()
  local cut = 1 - ns.db.settings.ahCut
  local rows, value, unpriced, count = {}, 0, 0, 0
  for id, n in pairs(ns.miningSession) do
    local item = ns.MINING_SET[id]
    local p = M.GetPrice(id)
    local v = p and p * n * cut or nil
    if v then value = value + v else unpriced = unpriced + 1 end
    count = count + n
    tinsert(rows, { id = id, qty = n, price = p, value = v, name = ns.ItemName(id, item and item.name) })
  end
  tsort(rows, function(a, b)
    local va, vb = a.value or -1, b.value or -1
    if va ~= vb then return va > vb end
    if a.qty ~= b.qty then return a.qty > b.qty end
    return a.name < b.name
  end)
  local smelt = M.SmeltGain(ns.miningSession)
  return { rows = rows, value = value, unpriced = unpriced, count = count, smelt = smelt }
end

-- Stock de tous les persos (sacs + banque) et butin récolté, au prix de l'HV
function M.Mining()
  local cut = 1 - ns.db.settings.ahCut
  local qty = {}
  for _, c in pairs(ns.db.chars) do
    for id, n in pairs(c.mining or {}) do qty[id] = (qty[id] or 0) + n end
  end
  local rows, stock, unpriced, owned = {}, 0, 0, 0
  for _, item in ipairs(ns.MINING) do
    local q = qty[item.id] or 0
    local p = M.GetPrice(item.id)
    local v = (p and q > 0) and (p * q * cut) or nil
    if q > 0 then owned = owned + 1 end
    if v then stock = stock + v elseif q > 0 then unpriced = unpriced + 1 end
    tinsert(rows, { id = item.id, cat = item.cat, name = ns.ItemName(item.id, item.name), qty = q, price = p, value = v })
  end
  tsort(rows, function(a, b)
    local va, vb = a.value or -1, b.value or -1
    if va ~= vb then return va > vb end
    local pa, pb = a.price or -1, b.price or -1
    if pa ~= pb then return pa > pb end
    return a.name < b.name
  end)
  local session = ValueOf(ns.miningSession, cut)
  local farmed = ValueOf(ns.db.mining.farmed, cut)
  local smelt, smeltList = M.SmeltGain(qty)
  return {
    rows = rows, stock = stock, unpriced = unpriced, owned = owned,
    session = session, farmed = farmed, since = ns.db.mining.since,
    smelt = smelt, smeltList = smeltList,
  }
end

---------------------------------------------------------------------------
-- Scan de l'hôtel des ventes (API moderne C_AuctionHouse, utilisée par Forever)
---------------------------------------------------------------------------
local ahOpen = false
local queue, current, timer = {}, nil, nil
local total, found = 0, 0
local FinishItem -- déclarée plus bas

function M.IsAHOpen() return ahOpen end

function M.Supported()
  return C_AuctionHouse ~= nil and C_AuctionHouse.SendSearchQuery ~= nil and C_AuctionHouse.MakeItemKey ~= nil
end

function M.CanScan()
  return ahOpen and M.Supported() and not M.IsScanning()
end

function M.IsScanning()
  return current ~= nil or #queue > 0
end

function M.Progress()
  return total - #queue - (current and 1 or 0), total
end

local function Sorts()
  local order = Enum and Enum.AuctionHouseSortOrder
  return { { sortOrder = (order and order.Price) or 0, reverseSort = false } }
end

-- listings = { {price = pc par unité, count = n}, ... } -> prix moyen des moins chers
local function Summarize(listings)
  tsort(listings, function(a, b) return a.price < b.price end)
  local got, cost, qty = 0, 0, 0
  for _, l in ipairs(listings) do
    qty = qty + l.count
    if got < SAMPLE_UNITS then
      local take = min(l.count, SAMPLE_UNITS - got)
      got = got + take
      cost = cost + take * l.price
    end
  end
  if got == 0 then return nil end
  return floor(cost / got + 0.5), qty
end

local function Store(itemID, listings)
  local price, qty = Summarize(listings)
  if not price then return false end
  Record(itemID, true).scan = { p = price, q = qty, t = time() }
  return true
end

local function Done()
  local n = total
  total = 0
  if timer then timer:Cancel(); timer = nil end
  ns.db.lastScan = time()
  local mining = M.Mining()
  print(ns.PREFIX, string.format(L["scan terminé : %d prix sur %d. Stock de minage : %s."],
    found, n, ns.FormatMoney(mining.stock, true)))
  ns.Fire("SCAN_PROGRESS")
  ns.Fire("DATA_CHANGED")
end

local function Next()
  if current or total == 0 then return end -- rien en cours (ou scan déjà terminé)
  if not ahOpen then
    wipe(queue)
    total = 0
    ns.Fire("SCAN_PROGRESS")
    return
  end
  if #queue == 0 then
    Done()
    return
  end
  local AH = C_AuctionHouse
  if AH.IsThrottledMessageSystemReady and not AH.IsThrottledMessageSystemReady() then
    -- l'événement AUCTION_HOUSE_THROTTLED_SYSTEM_READY relance ; filet de sécurité :
    C_Timer.After(1, Next)
    return
  end
  current = tremove(queue, 1)
  local ok = pcall(AH.SendSearchQuery, AH.MakeItemKey(current), Sorts(), true)
  if not ok then
    FinishItem(current, nil)
    return
  end
  local itemID = current
  timer = C_Timer.NewTimer(TIMEOUT, function()
    timer = nil
    if current == itemID then FinishItem(itemID, nil) end
  end)
end

FinishItem = function(itemID, listings)
  if listings and Store(itemID, listings) then found = found + 1 end
  if itemID ~= current then return end
  if timer then timer:Cancel(); timer = nil end
  current = nil
  ns.Fire("SCAN_PROGRESS")
  Next()
end

function M.StartScan(auto)
  if not M.CanScan() then return end
  wipe(queue)
  for _, id in ipairs(SCAN_LIST) do tinsert(queue, id) end
  total, found = #queue, 0
  if auto then
    print(ns.PREFIX, string.format(L["scan automatique des prix (%d objets, environ %d s)..."], total, math.ceil(total * 0.45)))
  end
  ns.Fire("SCAN_PROGRESS")
  Next()
end

local function ReadCommodity(itemID)
  local AH = C_AuctionHouse
  local listings = {}
  local n = ns.SafeCall(AH.GetNumCommoditySearchResults, itemID) or 0
  for i = 1, n do
    local r = ns.SafeCall(AH.GetCommoditySearchResultInfo, itemID, i)
    if r and r.unitPrice and (r.quantity or 0) > 0 then
      tinsert(listings, { price = r.unitPrice, count = r.quantity })
    end
  end
  return listings
end

local function ReadItem(itemKey)
  local AH = C_AuctionHouse
  local listings = {}
  local n = ns.SafeCall(AH.GetNumItemSearchResults, itemKey) or 0
  for i = 1, n do
    local r = ns.SafeCall(AH.GetItemSearchResultInfo, itemKey, i)
    local q = r and r.quantity or 0
    if r and (r.buyoutAmount or 0) > 0 and q > 0 then
      tinsert(listings, { price = r.buyoutAmount / q, count = q })
    end
  end
  return listings
end

ns.Listen("READY", function()
  ns.OnEvent("AUCTION_HOUSE_SHOW", function()
    ahOpen = true
    ns.Fire("SCAN_PROGRESS")
    local s, last = ns.db.settings, ns.db.lastScan
    if s.autoScan and M.Supported() and (not last or time() - last >= s.autoScanEvery * 60) then
      -- on laisse la fenêtre de l'HV s'ouvrir avant de lancer les recherches
      C_Timer.After(2, function()
        if ahOpen and not M.IsScanning() then M.StartScan(true) end
      end)
    end
  end)
  ns.OnEvent("AUCTION_HOUSE_CLOSED", function()
    ahOpen = false
    wipe(queue)
    current = nil
    total = 0
    if timer then timer:Cancel(); timer = nil end
    ns.Fire("SCAN_PROGRESS")
  end)
  -- On enregistre aussi les recherches faites à la main dans la fenêtre de Blizzard
  ns.OnEvent("COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID)
    if not WATCHED[itemID] then return end
    if itemID == current then
      FinishItem(itemID, ReadCommodity(itemID))
    elseif Store(itemID, ReadCommodity(itemID)) then
      ns.Fire("DATA_CHANGED")
    end
  end)
  ns.OnEvent("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
    local itemID = type(itemKey) == "table" and itemKey.itemID
    if not itemID or not WATCHED[itemID] then return end
    if itemID == current then
      FinishItem(itemID, ReadItem(itemKey))
    elseif Store(itemID, ReadItem(itemKey)) then
      ns.Fire("DATA_CHANGED")
    end
  end)
  ns.OnEvent("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
    if not current and #queue > 0 then Next() end
  end)
end)
