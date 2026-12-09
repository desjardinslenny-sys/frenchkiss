--[[
  French Kiss - PanelEconomy.lua
  Section Économie : Recharges (un rang par perso), Gains (prix de l'HV et
  estimation par mois), Minage (valeur du stock et du butin).
]]

local _, ns = ...
local L = ns.L
local W, UI = ns.W, ns.UI
local C, Paint = W.C, W.Paint

local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local format = string.format
local tinsert = table.insert

local PAD, CARD_H = UI.PAD, UI.CARD_H
local ECO_VIEWS = { "recharges", "gains", "mining" }

local function Hint(parent, text)
  local fs = W.Font(parent, "GameFontDisableSmall", nil)
  fs:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", PAD + 2, 6)
  fs:SetWidth(UI.W - 4)
  fs:SetWordWrap(false)
  if text then fs:SetText(text) end
  return fs
end

local function SignedMoney(copper)
  return (copper >= 0 and "+" or "") .. W.Money(copper, true)
end

---------------------------------------------------------------------------
-- Réglage de section : l'appel sonne pour tous les persos
---------------------------------------------------------------------------
local altsCheck = W.Check(UI.Main, L["Appel pour tous les persos"])
altsCheck:SetPoint("TOPLEFT", UI.Main, "TOPRIGHT", -196, -32)
altsCheck:SetScript("OnClick", function(self)
  ns.db.settings.alts = self:GetChecked() and true or false
  UI.Refresh()
end)
altsCheck:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Appel pour tous les persos"], L["Coché : le téléphone sonne aussi pour les recharges de tes autres persos. Décoché : seulement pour le perso connecté."] })
end)
altsCheck:SetScript("OnLeave", W.HideTooltip)
UI.SectionControl("eco", altsCheck)

-- Boutons du pied, communs aux trois parties
UI.FooterButton(ECO_VIEWS, L["Tester l'appel"], 112, function() ns.TestCall() end)
local scanBtn = UI.FooterButton(ECO_VIEWS, L["Scanner l'HV"], 112, function() ns.Market.StartScan() end)
scanBtn:SetScript("OnEnter", function(self)
  local M = ns.Market
  local msg
  if not M.Supported() then
    msg = L["Ce client n'a pas l'hôtel des ventes moderne : utilise Auctionator ou saisis les prix à la main."]
  elseif not M.IsAHOpen() then
    msg = L["Ouvre l'hôtel des ventes pour scanner les prix."]
  else
    msg = format(L["Met à jour le prix des %d objets suivis : crafts, minerais, barres, pierres et gemmes (environ %d s)."],
      M.SCAN_COUNT, math.ceil(M.SCAN_COUNT * 0.45))
  end
  W.Tooltip(self, { L["Scanner l'hôtel des ventes"], msg }, "ANCHOR_TOP")
end)
scanBtn:SetScript("OnLeave", W.HideTooltip)

local function UpdateEcoControls()
  altsCheck:SetChecked(ns.db.settings.alts and true or false)
  local M = ns.Market
  if M.IsScanning() then
    local done, all = M.Progress()
    scanBtn:SetText(format(L["Scan %d/%d"], done, all))
    scanBtn:SetActive(false)
  else
    scanBtn:SetText(L["Scanner l'HV"])
    scanBtn:SetActive(M.CanScan())
  end
end

local function GainsSummary()
  local total = ns.Market.Monthly()
  if total then return L["Gains estimés : "] .. W.Money(total, true) .. Paint(L[" / mois"], "sub") end
  return L["Gains : scanne l'HV pour les estimer"]
end

---------------------------------------------------------------------------
-- Recharges
---------------------------------------------------------------------------
local rech = UI.NewView("recharges")
local ROW_H, ROW_GAP, VISIBLE_ROWS = 38, 2, 7
local CELL_W = 150
local COL_X = { arcanite = 182, salt = 352 }
local rows, scrollOffset = {}, 0

local list = W.Inset(rech, PAD, -2, UI.W, CARD_H)
local function ColumnLabel(text, x)
  local fs = W.Font(list, "GameFontNormalSmall", nil)
  fs:SetPoint("TOPLEFT", list, "TOPLEFT", 6 + x, -9)
  fs:SetText(text)
end
ColumnLabel(L["Personnage"], 12)
ColumnLabel(L["Transmutation d'arcanite"], COL_X.arcanite)
ColumnLabel(L["Tamis à sel"], COL_X.salt)

local rechHint = Hint(rech, L["Connecte chaque perso une fois pour l'ajouter · Maj + clic droit : retirer"])
local moreText = W.Font(rech, "GameFontDisableSmall", nil, "RIGHT")
moreText:SetPoint("BOTTOMRIGHT", rech, "BOTTOMRIGHT", -PAD - 2, 6)

local emptyText = W.Font(list, "GameFontHighlight", C.sub, "CENTER")
emptyText:SetPoint("CENTER", list, "CENTER", 0, 0)
emptyText:SetWidth(380)
emptyText:SetSpacing(3)
emptyText:SetText(L["Aucune recharge connue pour l'instant.\nLance une transmutation d'arcanite ou utilise ton tamis à sel :\nje m'occupe du reste."])

local function CellState(c, key)
  local e = c.cds and c.cds[key]
  if not e then return "none" end
  local t = time()
  if not e.endsAt or e.endsAt <= t then return "ready", 0, 1 end
  local dur = e.duration or ns.Duration(key)
  local remaining = e.endsAt - t
  return "running", remaining, max(0, min(1, 1 - remaining / dur))
end

local function RowTooltip(row)
  local ck = row.charKey
  local c = ck and ns.db.chars[ck]
  if not c then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local r, g, b = ns.ClassColor(ck)
  GameTooltip:AddLine(c.name or ck, r, g, b)
  GameTooltip:AddLine(c.realm or "", C.muted[1], C.muted[2], C.muted[3])
  for _, key in ipairs(ns.ORDER) do
    local def = ns.TRACKED[key]
    local st = CellState(c, key)
    if st ~= "none" then
      GameTooltip:AddLine(" ")
      local e = c.cds[key]
      if st == "ready" then
        local right = (e.endsAt and e.endsAt > 0) and (L["prêt depuis "] .. ns.FormatDuration(time() - e.endsAt)) or L["prêt"]
        GameTooltip:AddDoubleLine(def.name, right, 1, 1, 1, C.green[1], C.green[2], C.green[3])
      else
        GameTooltip:AddDoubleLine(def.name, ns.FormatWhen(e.endsAt), 1, 1, 1, C.gold[1], C.gold[2], C.gold[3])
      end
      local m = c.mats and c.mats[key]
      if m and m.counts then
        local parts = {}
        for itemKey, n in pairs(m.counts) do tinsert(parts, format("%s ×%d", ns.ITEMS[itemKey].name, n)) end
        GameTooltip:AddLine(table.concat(parts, " · "), C.sub[1], C.sub[2], C.sub[3], true)
      end
    end
  end
  if ck ~= ns.charKey then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Maj + clic droit : retirer ce perso"], C.muted[1], C.muted[2], C.muted[3])
  end
  GameTooltip:Show()
end

for i = 1, VISIBLE_ROWS do
  local row = CreateFrame("Button", nil, list)
  row:SetSize(UI.W - 12, ROW_H)
  row:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -26 - (i - 1) * (ROW_H + ROW_GAP))
  row:RegisterForClicks("RightButtonUp")
  W.Highlight(row, 0.35)
  row.ready = row:CreateTexture(nil, "ARTWORK")
  row.ready:SetSize(14, 14)
  row.ready:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
  row.ready:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  row.name = W.Font(row, "GameFontNormal", nil)
  row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -6)
  row.name:SetWidth(150)
  row.name:SetWordWrap(false)
  row.status = W.Font(row, "GameFontDisableSmall", nil)
  row.status:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -22)
  row.status:SetWidth(160)
  row.status:SetWordWrap(false)
  row.cells = {}
  for key, x in pairs(COL_X) do
    local cell = CreateFrame("Frame", nil, row)
    cell:SetSize(CELL_W, ROW_H)
    cell:SetPoint("TOPLEFT", row, "TOPLEFT", x, 0)
    cell.icon = W.Icon(cell, 18)
    cell.icon:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -4)
    cell.icon:SetTexture(ns.CooldownIcon(key))
    cell.timer = W.Font(cell, "GameFontHighlight", C.white)
    cell.timer:SetPoint("LEFT", cell.icon, "RIGHT", 6, 0)
    cell.mats = W.Font(cell, "GameFontHighlightSmall", C.sub, "RIGHT")
    cell.mats:SetPoint("TOPRIGHT", cell, "TOPRIGHT", 0, -7)
    cell.bar = W.Bar(cell, CELL_W, 5)
    cell.bar:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -27)
    row.cells[key] = cell
  end
  row:SetScript("OnEnter", RowTooltip)
  row:SetScript("OnLeave", W.HideTooltip)
  row:SetScript("OnClick", function(self)
    local ck = self.charKey
    if IsShiftKeyDown() and ck and ck ~= ns.charKey then
      ns.db.chars[ck] = nil
      print(ns.PREFIX, ck .. L[" retiré de la liste."])
      GameTooltip:Hide()
      ns.Fire("DATA_CHANGED")
    end
  end)
  rows[i] = row
end

rech:EnableMouseWheel(true)
rech:SetScript("OnMouseWheel", function(_, delta)
  scrollOffset = max(0, scrollOffset - delta)
  UI.Refresh()
end)

local function FillCell(cell, c, key)
  local st, remaining, frac = CellState(c, key)
  if st == "none" then
    cell.icon:SetDesaturated(true)
    cell.icon:SetAlpha(0.3)
    cell.timer:SetText("-")
    W.Color(cell.timer, C.muted)
    cell.mats:SetText("")
    cell.bar:Hide()
    return false
  end
  cell.icon:SetDesaturated(false)
  cell.icon:SetAlpha(1)
  cell.bar:Show()
  if st == "ready" then
    cell.timer:SetText(L["Prêt"])
    W.Color(cell.timer, C.green)
    cell.bar:SetStatusBarColor(0.1, 0.85, 0.1)
    cell.bar:SetValue(1)
  else
    cell.timer:SetText(ns.FormatDuration(remaining))
    W.Color(cell.timer, C.white)
    cell.bar:SetStatusBarColor(1, 0.7, 0)
    cell.bar:SetValue(frac)
  end
  local m = c.mats and c.mats[key]
  if m then
    if m.possible > 0 then
      cell.mats:SetText(format(L["mats ×%d"], m.possible))
      W.Color(cell.mats, (st == "ready") and C.green or C.sub)
    else
      cell.mats:SetText(L["sans mats"])
      W.Color(cell.mats, C.red)
    end
  else
    cell.mats:SetText("")
  end
  return st == "ready" and (not m or m.possible > 0)
end

rech.Refresh = function()
  UpdateEcoControls()
  local keys = ns.SortedChars()
  local maxOffset = max(0, #keys - VISIBLE_ROWS)
  scrollOffset = min(scrollOffset, maxOffset)
  local anyCooldown = false
  for i, row in ipairs(rows) do
    local ck = keys[i + scrollOffset]
    if ck then
      local c = ns.db.chars[ck]
      row.charKey = ck
      local r, g, b = ns.ClassColor(ck)
      row.name:SetText(c.name or ck)
      row.name:SetTextColor(r, g, b)
      if ck == ns.charKey then
        row.status:SetText(Paint(L["connecté"], "green") .. (c.level and (L[" · niveau "] .. c.level) or ""))
      else
        row.status:SetText((c.level and (L["Niveau "] .. c.level .. " · ") or "") .. L["vu "] .. ns.FormatAgo(c.lastSeen))
      end
      local canCraft = false
      for key, cell in pairs(row.cells) do
        if FillCell(cell, c, key) then canCraft = true end
      end
      row.ready:SetShown(canCraft)
      row.name:SetPoint("TOPLEFT", row, "TOPLEFT", canCraft and 30 or 12, -6)
      if next(c.cds or {}) then anyCooldown = true end
      row:Show()
    else
      row.charKey = nil
      row:Hide()
    end
  end
  emptyText:SetShown((#keys <= 1) and not anyCooldown)
  moreText:SetText(maxOffset > 0 and format(L["%d persos · molette pour défiler"], #keys) or "")
  rechHint:SetWidth(maxOffset > 0 and 330 or UI.W - 4)
end

rech.Summary = function()
  local t = time()
  local ready, nextEnd = 0, nil
  for _, c in pairs(ns.db.chars) do
    for _, e in pairs(c.cds or {}) do
      if e.endsAt and e.endsAt > t then
        if not nextEnd or e.endsAt < nextEnd then nextEnd = e.endsAt end
      else
        ready = ready + 1
      end
    end
  end
  local parts = {}
  if ready > 0 then tinsert(parts, Paint(format(L["%d recharge%s prête%s"], ready, ready > 1 and "s" or "", ready > 1 and "s" or ""), "green")) end
  if nextEnd then tinsert(parts, L["prochaine dans "] .. ns.FormatDuration(nextEnd - t)) end
  return #parts > 0 and table.concat(parts, " · ") or GainsSummary()
end

---------------------------------------------------------------------------
-- Gains
---------------------------------------------------------------------------
local gainsPanel = UI.NewView("gains")
local gains = { lines = {}, prices = {} }

local left = W.Inset(gainsPanel, PAD, -2, 254, CARD_H)
W.Label(left, L["Gains estimés"], 14, -12)
gains.total = W.Font(left, "GameFontNormalHuge", nil)
gains.total:SetPoint("TOPLEFT", 14, -32)
gains.totalSub = W.Font(left, "GameFontDisableSmall", nil)
gains.totalSub:SetPoint("TOPLEFT", 14, -60)
gains.totalSub:SetWidth(226)
gains.totalSub:SetWordWrap(false)
W.Divider(left, -76)

for i, key in ipairs(ns.ORDER) do
  local y = -88 - (i - 1) * 46
  local line = {}
  line.icon = W.Icon(left, 18)
  line.icon:SetPoint("TOPLEFT", left, "TOPLEFT", 14, y)
  line.icon:SetTexture(ns.CooldownIcon(key))
  line.name = W.Font(left, "GameFontHighlight", C.white)
  line.name:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
  line.name:SetText(ns.TRACKED[key].short)
  line.value = W.Font(left, "GameFontHighlight", C.green, "RIGHT")
  line.value:SetPoint("TOPRIGHT", left, "TOPRIGHT", -14, y - 2)
  line.detail = W.Font(left, "GameFontDisableSmall", nil)
  line.detail:SetPoint("TOPLEFT", left, "TOPLEFT", 38, y - 22)
  line.detail:SetWidth(204)
  line.detail:SetWordWrap(false)
  gains.lines[key] = line
end

W.Divider(left, -184)
W.Label(left, L["Relance des recharges"], 14, -196, "GameFontNormalSmall")
local REGULARITY = { 1, 0.75, 0.5 }
local REG_PHRASES = {
  L["par mois, en relançant à chaque fois"],
  L["par mois, en relançant 3 fois sur 4"],
  L["par mois, en relançant 1 fois sur 2"],
}
local regRadios = W.Radios(left, { L["Toujours"], L["3 sur 4"], L["1 sur 2"] }, function(i)
  ns.db.settings.regularity = REGULARITY[i]
  ns.Fire("DATA_CHANGED")
end, 10)
regRadios:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -214)

local formula = W.Font(left, "GameFontDisableSmall", nil)
formula:SetPoint("TOPLEFT", 14, -246)
formula:SetWidth(226)
formula:SetSpacing(2)
formula:SetText(L["Marge = produit - 5 % de taxe - matériaux. Gains par mois = marge × recharges du mois × persos × relance."])

local function RegularityIndex()
  local r = ns.db.settings.regularity
  for i, v in ipairs(REGULARITY) do
    if abs(v - r) < 0.01 then return i end
  end
  return 1
end

local right = W.Inset(gainsPanel, PAD + 266, -2, 262, CARD_H)
W.Label(right, L["Prix à l'hôtel des ventes"], 14, -12)

local edit = W.Edit(right, 72, 10)
edit:SetJustifyH("RIGHT")
edit:SetFrameLevel(right:GetFrameLevel() + 10)
edit:Hide()
edit:SetScript("OnEnterPressed", function(self)
  local v = tonumber((self:GetText():gsub(",", ".")))
  if v and v >= 0 and self.itemID then ns.Market.SetManualPrice(self.itemID, floor(v * 10000 + 0.5)) end
  self:ClearFocus()
  self:Hide()
end)
edit:SetScript("OnEditFocusLost", function(self) self:Hide() end)
gainsPanel:SetScript("OnHide", function() edit:Hide() end)

for i, itemKey in ipairs(ns.ITEM_ORDER) do
  local item = ns.ITEMS[itemKey]
  local row = CreateFrame("Button", nil, right)
  row:SetSize(262 - 12, 36)
  row:SetPoint("TOPLEFT", right, "TOPLEFT", 6, -34 - (i - 1) * 38)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row.itemID = item.id
  W.Highlight(row, 0.35)
  row.icon = W.Icon(row, 22)
  row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
  row.icon:SetTexture(ns.ItemIcon(item.id))
  row.name = W.Font(row, "GameFontHighlightSmall", C.white)
  row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 38, -5)
  row.name:SetText(item.name)
  row.source = W.Font(row, "GameFontDisableSmall", nil)
  row.source:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
  row.price = W.Font(row, "GameFontHighlightSmall", C.white, "RIGHT")
  row.price:SetPoint("RIGHT", row, "RIGHT", -8, 0)
  row:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      ns.Market.ClearManualPrice(self.itemID)
      return
    end
    edit.itemID = self.itemID
    edit:ClearAllPoints()
    edit:SetPoint("RIGHT", self, "RIGHT", -6, 0)
    local p = ns.Market.GetPrice(self.itemID)
    edit:SetText(p and ns.Decimal(p / 10000, 2) or "")
    edit:Show()
    edit:SetFocus()
    edit:HighlightText()
  end)
  row:SetScript("OnEnter", function(self)
    W.Tooltip(self, { item.name, L["Clic : saisir un prix en pièces d'or (ex. 24,5)."], L["Clic droit : effacer le prix saisi."] })
  end)
  row:SetScript("OnLeave", W.HideTooltip)
  gains.prices[itemKey] = row
end

local priceHint = W.Font(right, "GameFontDisableSmall", nil)
priceHint:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 14, 12)
priceHint:SetText(L["Clic : saisir un prix · Clic droit : l'effacer"])

local gainsHint = Hint(gainsPanel)

gainsPanel.Refresh = function()
  UpdateEcoControls()
  local total, details = ns.Market.Monthly()
  if total then
    gains.total:SetText(W.Money(total, true))
    gains.totalSub:SetText(REG_PHRASES[RegularityIndex()])
  else
    gains.total:SetText("-")
    gains.totalSub:SetText(L["Il manque des prix : scanne l'HV."])
  end
  for key, line in pairs(gains.lines) do
    local r = details[key]
    if r.chars == 0 then
      line.value:SetText("-")
      W.Color(line.value, C.muted)
      line.detail:SetText(L["Aucun perso avec cette recharge"])
    elseif r.missing then
      line.value:SetText("-")
      W.Color(line.value, C.muted)
      line.detail:SetText(L["Prix manquant : "] .. r.missing)
    else
      line.value:SetText(SignedMoney(r.monthly))
      W.Color(line.value, r.monthly >= 0 and C.green or C.red)
      line.detail:SetText(format(L["%d perso%s · %s crafts · %s/craft"],
        r.chars, r.chars > 1 and "s" or "", ns.Decimal(r.perChar), ns.FormatMoney(r.profit, true)))
    end
  end
  for _, row in pairs(gains.prices) do
    local p, src, t = ns.Market.GetPrice(row.itemID)
    row.price:SetText(p and W.Money(p) or "-")
    row.source:SetText(src and (src .. (t and (" · " .. ns.FormatAgo(t)) or "")) or L["aucun prix"])
  end
  regRadios:Select(RegularityIndex())
  gainsHint:SetText(format(L["Prix : moyenne des 5 unités les moins chères · taxe HV de %d %% déduite · 1 mois = 30 jours"],
    floor(ns.db.settings.ahCut * 100 + 0.5)))
end
gainsPanel.Summary = GainsSummary

---------------------------------------------------------------------------
-- Minage
---------------------------------------------------------------------------
local minePanel = UI.NewView("mining")
local mine = { rows = {}, offset = 0, showAll = false, cat = "all" }
local MINE_ROWS, MINE_ROW_H = 12, 20
local LEFT_W, RIGHT_W = 200, 316

local mLeft = W.Inset(minePanel, PAD, -2, LEFT_W, CARD_H)
W.Label(mLeft, L["Valeur du stock"], 14, -12)
mine.stock = W.Font(mLeft, "GameFontHighlightLarge", C.white)
mine.stock:SetPoint("TOPLEFT", 14, -32)
mine.stockSub = W.Font(mLeft, "GameFontDisableSmall", nil)
mine.stockSub:SetPoint("TOPLEFT", 14, -54)
mine.stockSub:SetWidth(LEFT_W - 28)
mine.stockSub:SetWordWrap(false)
W.Divider(mLeft, -72)
W.Label(mLeft, L["Récolté"], 14, -84)

local function KeyValue(y, label)
  local k = W.Font(mLeft, "GameFontHighlightSmall", C.sub)
  k:SetPoint("TOPLEFT", 14, y)
  k:SetText(label)
  local v = W.Font(mLeft, "GameFontHighlightSmall", C.green, "RIGHT")
  v:SetPoint("TOPRIGHT", -14, y)
  return k, v
end
local _, sessionValue = KeyValue(-104, L["Cette session"])
local sinceLabel, sinceValue = KeyValue(-122, L["Depuis"])

local resetBtn = W.Button(mLeft, L["Remettre à zéro"], LEFT_W - 28, 22)
resetBtn:SetPoint("TOPLEFT", 14, -142)
resetBtn:SetScript("OnClick", function() ns.ResetMiningFarm() end)
resetBtn:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Remettre à zéro"], L["Repart de zéro pour le compteur « Depuis ». Ton stock n'est pas touché."] })
end)
resetBtn:SetScript("OnLeave", W.HideTooltip)

-- Fonte : ce que rapporte de plus le stock une fois fondu
W.Divider(mLeft, -176)
W.Label(mLeft, L["Fonte"], 14, -188)
local _, smeltValue = KeyValue(-208, L["Si tu fonds ton stock"])
mine.smeltSub = W.Font(mLeft, "GameFontDisableSmall", nil)
mine.smeltSub:SetPoint("TOPLEFT", 14, -226)
mine.smeltSub:SetWidth(LEFT_W - 28)
mine.smeltSub:SetWordWrap(false)

local smeltZone = CreateFrame("Frame", nil, mLeft)
smeltZone:SetPoint("TOPLEFT", 8, -182)
smeltZone:SetPoint("TOPRIGHT", -8, -182)
smeltZone:SetHeight(60)
smeltZone:EnableMouse(true)
smeltZone:SetScript("OnEnter", function(self)
  local data = mine.data
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(L["Fonte"], 1, 0.82, 0)
  GameTooltip:AddLine(L["Gain en plus si tu fonds tes minerais avant de les vendre, comparé à la vente du minerai brut (prix de l'HV, taxe déduite)."], 1, 1, 1, true)
  if data and data.smeltList and #data.smeltList > 0 then
    GameTooltip:AddLine(" ")
    for i, e in ipairs(data.smeltList) do
      if i > 8 then break end
      local item = ns.MINING_SET[e.id]
      local bar = ns.MINING_SET[e.bar]
      GameTooltip:AddDoubleLine(
        format("%s ×%s → %s", ns.ItemName(e.id, item and item.name), ns.Thousands(e.qty), ns.ItemName(e.bar, bar and bar.name)),
        "+" .. W.Money(e.gain, true), C.sub[1], C.sub[2], C.sub[3], C.green[1], C.green[2], C.green[3])
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L["Charbon compté seulement si son prix est connu. Sombrefer : Forge noire · thorium lourd : Fonderie en fusion."], C.muted[1], C.muted[2], C.muted[3], true)
  GameTooltip:Show()
end)
smeltZone:SetScript("OnLeave", W.HideTooltip)

mine.scanInfo = W.Font(mLeft, "GameFontDisableSmall", nil)
mine.scanInfo:SetPoint("BOTTOMLEFT", 14, 36)
mine.scanInfo:SetWidth(LEFT_W - 28)
mine.scanInfo:SetWordWrap(false)

local autoCheck = W.Check(mLeft, L["Scan auto à l'HV"])
autoCheck:SetPoint("BOTTOMLEFT", 10, 8)
autoCheck:SetScript("OnClick", function(self)
  ns.db.settings.autoScan = self:GetChecked() and true or false
end)
autoCheck:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Scan automatique"], L["À chaque visite de l'hôtel des ventes, les prix des minerais, barres, pierres et gemmes sont relus (au plus une fois toutes les 10 min)."] })
end)
autoCheck:SetScript("OnLeave", W.HideTooltip)

local mRight = W.Inset(minePanel, PAD + LEFT_W + 12, -2, RIGHT_W, CARD_H)

-- Filtre par catégorie, en haut de la liste
local CAT_FILTERS = {
  { key = "all",   label = L["Tout"] },
  { key = "ore",   label = L["Minerais"] },
  { key = "bar",   label = L["Barres"] },
  { key = "rare",  label = L["Rares"] },
  { key = "stone", label = L["Pierres"] },
  { key = "gem",   label = L["Gemmes"] },
}
mine.catButtons = {}
do
  local x = 12
  for _, f in ipairs(CAT_FILTERS) do
    local b = CreateFrame("Button", nil, mRight)
    b.key = f.key
    b.label = W.Font(b, "GameFontNormalSmall", nil)
    b.label:SetPoint("LEFT")
    b.label:SetText(f.label)
    local w = b.label:GetStringWidth() + 2
    b:SetSize(w, 18)
    b:SetPoint("TOPLEFT", mRight, "TOPLEFT", x, -6)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetColorTexture(1, 0.82, 0, 0.9)
    b.line:SetPoint("BOTTOMLEFT", 0, 1)
    b.line:SetPoint("BOTTOMRIGHT", 0, 1)
    b.line:SetHeight(1)
    b:SetScript("OnClick", function(self)
      mine.cat = self.key
      mine.offset = 0
      UI.Refresh()
    end)
    b:SetScript("OnEnter", function(self) if mine.cat ~= self.key then W.Color(self.label, C.white) end end)
    b:SetScript("OnLeave", function(self) if mine.cat ~= self.key then W.Color(self.label, C.gold) end end)
    tinsert(mine.catButtons, b)
    x = x + w + 12
  end
end

local COL = { qty = 170, price = 236, value = 296 }
local HEAD_Y = -28
local function Header(text, rightEdge)
  local fs = W.Font(mRight, "GameFontDisableSmall", nil, rightEdge and "RIGHT" or "LEFT")
  if rightEdge then
    fs:SetPoint("TOPRIGHT", mRight, "TOPLEFT", 8 + rightEdge, HEAD_Y)
  else
    fs:SetPoint("TOPLEFT", mRight, "TOPLEFT", 32, HEAD_Y)
  end
  fs:SetText(text)
end
Header(L["Objet"])
Header(L["Stock"], COL.qty)
Header(L["Prix"], COL.price)
Header(L["Valeur"], COL.value)

local function ReagentName(id)
  local item = ns.MINING_SET[id]
  return ns.ItemName(id, (item and item.name) or ns.REAGENT_NAMES[id])
end

local function MineRowTooltip(row)
  local r = row.data
  if not r then return end
  local M = ns.Market
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(r.name, 1, 1, 1)
  GameTooltip:AddLine(ns.MINING_CATS[r.cat] or "", C.muted[1], C.muted[2], C.muted[3])
  local p, src, t = M.GetPrice(r.id)
  if p then
    GameTooltip:AddDoubleLine(L["Prix unitaire"], W.Money(p), C.sub[1], C.sub[2], C.sub[3], 1, 1, 1)
    GameTooltip:AddLine(src .. (t and (" · " .. ns.FormatAgo(t)) or ""), C.muted[1], C.muted[2], C.muted[3])
  else
    GameTooltip:AddLine(L["Pas encore de prix : passe à l'HV."], C.sub[1], C.sub[2], C.sub[3])
  end

  -- Barre : de quoi elle est faite, et ce que coûtent les composants
  local recipe = ns.SMELT_BY_BAR[r.id]
  if recipe then
    GameTooltip:AddLine(" ")
    local head = recipe.yield > 1 and format(L["Fonte (donne %d barres)"], recipe.yield) or L["Fonte"]
    GameTooltip:AddLine(head .. (recipe.where and (" " .. recipe.where) or ""), 1, 0.82, 0)
    local cost, known = 0, true
    for _, re in ipairs(recipe.reagents) do
      local rp = M.GetPrice(re[1])
      if rp then cost = cost + rp * re[2] elseif re[1] ~= ns.COAL then known = false end
      GameTooltip:AddDoubleLine(format("%d × %s", re[2], ReagentName(re[1])), rp and W.Money(rp * re[2], true) or "-",
        C.sub[1], C.sub[2], C.sub[3], 1, 1, 1)
    end
    if known and p then
      local margin = p * recipe.yield - cost
      local c = margin >= 0 and C.green or C.red
      GameTooltip:AddDoubleLine(L["Barre(s) moins composants"], SignedMoney(margin), C.sub[1], C.sub[2], C.sub[3], c[1], c[2], c[3])
    end
  end

  -- Minerai : fondre ou vendre brut ?
  local info = M.SmeltInfo(r.id)
  if info then
    GameTooltip:AddLine(" ")
    local bar = ns.MINING_SET[info.bar]
    GameTooltip:AddLine(format(L["Fonte : %d → 1 %s"], info.need, ns.ItemName(info.bar, bar and bar.name)) ..
      (info.where and (" " .. info.where) or ""), 1, 0.82, 0)
    if info.gain then
      local c = info.gain > 0 and C.green or C.sub
      local verdict = info.gain > 0 and L["Mieux vaut fondre"] or L["Mieux vaut vendre le minerai"]
      GameTooltip:AddDoubleLine(verdict, format(L["%s / minerai"], SignedMoney(info.gain)), c[1], c[2], c[3], c[1], c[2], c[3])
    else
      GameTooltip:AddLine(L["Il manque le prix du minerai ou de la barre."], C.muted[1], C.muted[2], C.muted[3])
    end
    if info.coal then
      GameTooltip:AddLine(format(L["+ %d charbon par fonte (marchand)"], info.coal), C.muted[1], C.muted[2], C.muted[3])
    end
  end

  local shown = false
  for _, ck in ipairs(ns.SortedChars()) do
    local n = ns.db.chars[ck].mining and ns.db.chars[ck].mining[r.id]
    if n and n > 0 then
      if not shown then
        GameTooltip:AddLine(" ")
        shown = true
      end
      GameTooltip:AddDoubleLine(ns.ColoredName(ck), "×" .. n, 1, 1, 1, 1, 1, 1)
    end
  end
  GameTooltip:Show()
end

for i = 1, MINE_ROWS do
  local row = CreateFrame("Button", nil, mRight)
  row:SetSize(RIGHT_W - 16, MINE_ROW_H)
  row:SetPoint("TOPLEFT", mRight, "TOPLEFT", 8, -42 - (i - 1) * MINE_ROW_H)
  W.Highlight(row, 0.35)
  row.icon = W.Icon(row, 15)
  row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.name = W.Font(row, "GameFontHighlightSmall", C.white)
  row.name:SetPoint("LEFT", row, "LEFT", 24, 0)
  row.name:SetWidth(112)
  row.name:SetWordWrap(false)
  row.qty = W.Font(row, "GameFontHighlightSmall", C.white, "RIGHT")
  row.qty:SetPoint("RIGHT", row, "LEFT", COL.qty, 0)
  -- petite barre devant le prix : ce minerai rapporte plus une fois fondu
  row.smelt = W.Icon(row, 11)
  row.smelt:SetPoint("RIGHT", row, "LEFT", COL.qty + 15, 0)
  row.smelt:Hide()
  row.price = W.Font(row, "GameFontHighlightSmall", C.sub, "RIGHT")
  row.price:SetPoint("RIGHT", row, "LEFT", COL.price, 0)
  row.value = W.Font(row, "GameFontHighlightSmall", C.white, "RIGHT")
  row.value:SetPoint("RIGHT", row, "LEFT", COL.value, 0)
  row:SetScript("OnEnter", MineRowTooltip)
  row:SetScript("OnLeave", W.HideTooltip)
  mine.rows[i] = row
end

local filterBtn = CreateFrame("Button", nil, mRight)
filterBtn:SetSize(190, 16)
filterBtn:SetPoint("BOTTOMLEFT", mRight, "BOTTOMLEFT", 12, 10)
filterBtn.label = W.Font(filterBtn, "GameFontNormalSmall", nil)
filterBtn.label:SetPoint("LEFT")
filterBtn:SetScript("OnClick", function()
  mine.showAll = not mine.showAll
  mine.offset = 0
  UI.Refresh()
end)
filterBtn:SetScript("OnEnter", function(self) W.Color(self.label, C.white) end)
filterBtn:SetScript("OnLeave", function(self) W.Color(self.label, C.gold) end)

mine.scrollInfo = W.Font(mRight, "GameFontDisableSmall", nil, "RIGHT")
mine.scrollInfo:SetPoint("BOTTOMRIGHT", mRight, "BOTTOMRIGHT", -12, 10)

minePanel:EnableMouseWheel(true)
minePanel:SetScript("OnMouseWheel", function(_, delta)
  mine.offset = max(0, mine.offset - delta * 3)
  UI.Refresh()
end)

local mineHint = Hint(minePanel, L["Valeur au prix de l'HV, taxe de 5 % déduite · sacs et banque de tous tes persos"])

-- Pied : overlay de minage
local mineOverlayBtn = UI.FooterButton({ "mining" }, L["Overlay : oui"], 104, function()
  if ns.SetMiningOverlay then ns.SetMiningOverlay(not ns.db.settings.mineOverlay) end
end)
mineOverlayBtn:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Overlay de minage"], L["Petit cadre qui s'affiche quand tu mines : ce que tu ramasses, ce que ça vaut à l'HV, le rythme par heure et le gain si tu fonds. Il disparaît après 10 min sans récolte."] }, "ANCHOR_TOP")
end)
mineOverlayBtn:SetScript("OnLeave", W.HideTooltip)

minePanel.Refresh = function()
  UpdateEcoControls()
  mineOverlayBtn:SetText(ns.db.settings.mineOverlay and L["Overlay : oui"] or L["Overlay : non"])
  local data = ns.Market.Mining()
  mine.data = data
  if data.owned == 0 then
    mine.stock:SetText("-")
    mine.stockSub:SetText(L["Aucun minerai en sac ou en banque"])
  else
    mine.stock:SetText(W.Money(data.stock, true))
    local sub = format(L["%d objet%s · tous persos"], data.owned, data.owned > 1 and "s" or "")
    if data.unpriced > 0 then sub = sub .. format(L[" · %d sans prix"], data.unpriced) end
    mine.stockSub:SetText(sub)
  end
  sessionValue:SetText(data.session > 0 and ("+" .. W.Money(data.session, true)) or "0")
  W.Color(sessionValue, data.session > 0 and C.green or C.muted)
  sinceLabel:SetText(L["Depuis le "] .. date("%d/%m", data.since))
  sinceValue:SetText(data.farmed > 0 and ("+" .. W.Money(data.farmed, true)) or "0")
  W.Color(sinceValue, data.farmed > 0 and C.green or C.muted)

  smeltValue:SetText(data.smelt > 0 and ("+" .. W.Money(data.smelt, true)) or "0")
  W.Color(smeltValue, data.smelt > 0 and C.green or C.muted)
  local best = data.smeltList[1]
  if best then
    local item = ns.MINING_SET[best.id]
    mine.smeltSub:SetText(L["Surtout : "] .. ns.ItemName(best.id, item and item.name))
  else
    mine.smeltSub:SetText(L["Rien à gagner à fondre pour l'instant"])
  end

  local last = ns.db.lastScan
  mine.scanInfo:SetText(last and (L["Dernier scan : "] .. ns.FormatAgo(last)) or L["Aucun scan : passe à l'HV"])
  autoCheck:SetChecked(ns.db.settings.autoScan and true or false)

  for _, b in ipairs(mine.catButtons) do
    local on = mine.cat == b.key
    W.Color(b.label, on and C.white or C.gold)
    b.line:SetShown(on)
  end

  local items, inCat = {}, 0
  local showAll = mine.showAll or data.owned == 0
  for _, r in ipairs(data.rows) do
    if mine.cat == "all" or r.cat == mine.cat then
      inCat = inCat + 1
      if showAll or r.qty > 0 then tinsert(items, r) end
    end
  end
  -- catégorie sans stock : on montre quand même ses prix
  local noStock = #items == 0 and not showAll
  if noStock then
    for _, r in ipairs(data.rows) do
      if mine.cat == "all" or r.cat == mine.cat then tinsert(items, r) end
    end
  end
  local maxOffset = max(0, #items - MINE_ROWS)
  mine.offset = min(mine.offset, maxOffset)
  for i, row in ipairs(mine.rows) do
    local r = items[i + mine.offset]
    row.data = r
    if r then
      row.icon:SetTexture(ns.ItemIcon(r.id))
      row.name:SetText(r.name)
      row.qty:SetText(r.qty > 0 and ns.Thousands(r.qty) or "-")
      W.Color(row.qty, r.qty > 0 and C.white or C.muted)
      row.price:SetText(r.price and ns.FormatMoney(r.price, true) or "-")
      row.value:SetText(r.value and W.Money(r.value, true) or "-")
      local info = ns.Market.SmeltInfo(r.id)
      if info and info.gain and info.gain > 0 then
        row.smelt:SetTexture(ns.ItemIcon(info.bar))
        row.smelt:Show()
      else
        row.smelt:Hide()
      end
      row:Show()
    else
      row:Hide()
    end
  end
  if data.owned == 0 or noStock then
    filterBtn.label:SetText(format(L["Prix des %d objets du minage"], inCat))
  elseif mine.showAll then
    filterBtn.label:SetText(L["Voir seulement le stock"])
  else
    filterBtn.label:SetText(format(L["Voir les %d objets du minage"], inCat))
  end
  mine.scrollInfo:SetText(maxOffset > 0 and L["molette pour défiler"] or "")
  mineHint:Show()
end

minePanel.Summary = function()
  local data = ns.Market.Mining()
  return L["Stock de minage : "] .. W.Money(data.stock, true)
end
