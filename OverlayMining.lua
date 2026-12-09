--[[
  French Kiss - OverlayMining.lua
  Petit cadre affiché pendant que tu mines : ce que tu ramasses dans la
  session, ce que ça vaut à l'hôtel des ventes (taxe déduite), le rythme par
  heure, les filons, la place dans les sacs et ce que rapporterait la fonte.

  Il apparaît à la première récolte et s'efface après 10 min sans récolte.
  Glisser le titre : déplacer · clic droit : masquer jusqu'à la prochaine
  récolte · Maj + clic droit : nouvelle session.
]]

local _, ns = ...
local L = ns.L

local floor, max, min = math.floor, math.max, math.min
local format, concat = string.format, table.concat

local W, HEAD_H, ROW_H, MAX_ROWS = 244, 26, 18, 6
local VISIBLE_FOR = 600     -- secondes d'affichage après la dernière récolte
local MIN_RATE_TIME = 120   -- pas de rythme par heure avant 2 min de minage
local TEXT = { 1, 1, 1 }
local SUB = { 0.78, 0.78, 0.78 }
local MUTED = { 0.6, 0.6, 0.6 }
local GOLD = { 1.00, 0.82, 0.00 }
local GREEN = { 0.10, 1.00, 0.10 }
local RED = { 1, 0.13, 0.13 }
local PICK_ICON = "Interface\\Icons\\Trade_Mining"

local O = CreateFrame("Frame", "FrenchKissMiningOverlay", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
O:SetSize(W, HEAD_H + 4)
O:SetFrameStrata("MEDIUM")
O:SetClampedToScreen(true)
O:SetMovable(true)
O:SetAlpha(0)
O:Hide()
if O.SetBackdrop then
  O:SetBackdrop(ns.W.TOOLTIP_BACKDROP) -- même cadre que les infobulles du jeu
  O:SetBackdropColor(0, 0, 0, 0.8)
  O:SetBackdropBorderColor(0.7, 0.7, 0.7, 1)
end

local function Font(parent, template, color, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template)
  fs:SetTextColor(color[1], color[2], color[3])
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

local function Line(y)
  local t = O:CreateTexture(nil, "BORDER")
  t:SetColorTexture(0.6, 0.6, 0.6, 0.4)
  t:SetPoint("TOPLEFT", 6, y)
  t:SetPoint("TOPRIGHT", -6, y)
  t:SetHeight(1)
  return t
end

local function SavePoint()
  local p, _, rp, x, y = O:GetPoint(1)
  ns.db.settings.mineOverlayPoint = { p, rp, x, y }
end

local function ApplyPoint()
  O:ClearAllPoints()
  local p = ns.db and ns.db.settings.mineOverlayPoint
  if p then
    O:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    O:SetPoint("RIGHT", UIParent, "RIGHT", -220, 60)
  end
end

---------------------------------------------------------------------------
-- Visibilité
---------------------------------------------------------------------------
local hiddenAt, pinnedUntil = -1, 0
local Evaluate -- plus bas

local function Wanted()
  local s = ns.db and ns.db.settings
  if not s or not s.mineOverlay then return false end
  local inInstance, kind = IsInInstance()
  if inInstance and (kind == "pvp" or kind == "arena") then return false end
  local now, last = GetTime(), ns.mineStats.lastLoot
  if last and last > hiddenAt and now - last < VISIBLE_FOR then return true end
  return now < pinnedUntil
end

-- Bouton de l'onglet Minage et /fk minage overlay
function ns.SetMiningOverlay(on)
  ns.db.settings.mineOverlay = on and true or false
  if on then
    pinnedUntil = GetTime() + VISIBLE_FOR -- visible tout de suite, pour le placer
    hiddenAt = -1
  else
    pinnedUntil = 0
  end
  Evaluate()
  ns.Fire("DATA_CHANGED")
end

---------------------------------------------------------------------------
-- En-tête : poignée de déplacement, clic droit pour masquer
---------------------------------------------------------------------------
local head = CreateFrame("Button", nil, O)
head:SetPoint("TOPLEFT", 4, -4)
head:SetPoint("TOPRIGHT", -4, -4)
head:SetHeight(HEAD_H - 4)
head:RegisterForDrag("LeftButton")
head:RegisterForClicks("RightButtonUp")
head:SetScript("OnDragStart", function() O:StartMoving() end)
head:SetScript("OnDragStop", function()
  O:StopMovingOrSizing()
  O:SetUserPlaced(false)
  SavePoint()
end)
head:SetScript("OnClick", function()
  if IsShiftKeyDown() then
    ns.ResetMiningSession()
    print(ns.PREFIX, L["nouvelle session de minage."])
  else
    hiddenAt, pinnedUntil = GetTime(), 0
    Evaluate()
  end
end)
head:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:AddLine(L["French Kiss · Minage"], 1, 1, 1)
  GameTooltip:AddLine(L["Glisser : déplacer"], MUTED[1], MUTED[2], MUTED[3])
  GameTooltip:AddLine(L["Clic droit : masquer jusqu'à la prochaine récolte"], MUTED[1], MUTED[2], MUTED[3])
  GameTooltip:AddLine(L["Maj + clic droit : nouvelle session"], MUTED[1], MUTED[2], MUTED[3])
  GameTooltip:Show()
end)
head:SetScript("OnLeave", function() GameTooltip:Hide() end)

local icon = head:CreateTexture(nil, "ARTWORK")
icon:SetSize(16, 16)
icon:SetPoint("LEFT", 6, 0)
icon:SetTexture(PICK_ICON)
icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

local title = Font(head, "GameFontNormal", GOLD)
title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
title:SetText(L["Minage"])

local clock = Font(head, "GameFontHighlightSmall", SUB, "RIGHT")
clock:SetPoint("RIGHT", -8, 0)

Line(-HEAD_H)

---------------------------------------------------------------------------
-- Valeur de la session et rythme
---------------------------------------------------------------------------
local valueText = Font(O, "GameFontHighlightLarge", TEXT)
valueText:SetPoint("TOPLEFT", 10, -HEAD_H - 7)

local rateText = Font(O, "GameFontHighlightSmall", GOLD, "RIGHT")
rateText:SetPoint("TOPRIGHT", -10, -HEAD_H - 10)

local statsText = Font(O, "GameFontHighlightSmall", MUTED)
statsText:SetPoint("TOPLEFT", 10, -HEAD_H - 30)
statsText:SetWidth(W - 20)
statsText:SetWordWrap(false)

local LIST_TOP = HEAD_H + 50
local listLine = Line(-LIST_TOP)

---------------------------------------------------------------------------
-- Objets récoltés (les plus rentables en haut)
---------------------------------------------------------------------------
local rows = {}
for i = 1, MAX_ROWS do
  local r = CreateFrame("Frame", nil, O)
  r:SetSize(W - 10, ROW_H)
  r:SetPoint("TOPLEFT", O, "TOPLEFT", 5, -LIST_TOP - 3 - (i - 1) * ROW_H)
  r.flash = r:CreateTexture(nil, "BACKGROUND", nil, 1)
  r.flash:SetAllPoints()
  r.flash:SetColorTexture(1, 0.82, 0, 1)
  r.flash:SetAlpha(0)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(14, 14)
  r.icon:SetPoint("LEFT", 5, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.name = Font(r, "GameFontHighlightSmall", TEXT)
  r.name:SetPoint("LEFT", 24, 0)
  r.name:SetWidth(118)
  r.name:SetWordWrap(false)
  r.qty = Font(r, "GameFontHighlightSmall", SUB, "RIGHT")
  r.qty:SetPoint("RIGHT", r, "LEFT", 172, 0)
  r.value = Font(r, "GameFontHighlightSmall", TEXT, "RIGHT")
  r.value:SetPoint("RIGHT", -6, 0)
  r:Hide()
  rows[i] = r
end

local moreText = Font(O, "GameFontHighlightSmall", MUTED)
moreText:SetWidth(W - 20)
moreText:SetWordWrap(false)
local moreValue = Font(O, "GameFontHighlightSmall", MUTED, "RIGHT")

local smeltText = Font(O, "GameFontHighlightSmall", GREEN)
smeltText:SetWidth(W - 20)
smeltText:SetWordWrap(false)

local empty = Font(O, "GameFontHighlightSmall", MUTED)
empty:SetPoint("TOPLEFT", O, "TOPLEFT", 10, -LIST_TOP - 7)
empty:SetWidth(W - 20)
empty:SetText(L["Mine un filon pour lancer la session."])

-- Surbrillance dorée sur l'objet qu'on vient de ramasser
local flashID, flashLeft = nil, 0
local FLASH_TIME = 0.9

---------------------------------------------------------------------------
-- Données
---------------------------------------------------------------------------
local function FreeBagSlots()
  local getFree = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if not getFree then return nil end
  local free = 0
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    local n, family = ns.SafeCall(getFree, bag)
    -- sacs normaux (0) et sacs de mineur (1024)
    if type(n) == "number" and (not family or family == 0 or (bit and bit.band(family, 1024) ~= 0)) then
      free = free + n
    end
  end
  return free
end

local function QualityColor(id)
  local q = C_Item and ns.SafeCall(C_Item.GetItemQualityByID, id)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c and q and q > 1 then return c.r, c.g, c.b end
  return TEXT[1], TEXT[2], TEXT[3]
end

local function PerHour(amount, seconds)
  return amount * 3600 / seconds
end

local session -- dernier calcul de ns.Market.Session()

local function UpdateClock()
  local active = ns.MiningActiveTime()
  if active > 0 then
    local h = floor(active / 3600)
    clock:SetText(h > 0 and format("%d:%02d:%02d", h, floor(active % 3600 / 60), floor(active % 60)) or ns.FormatClock(active))
  else
    clock:SetText("")
  end

  local st = ns.mineStats
  local parts = {}
  local nodes = st.nodes or 0
  if active >= MIN_RATE_TIME and nodes > 0 then
    parts[#parts + 1] = format(L["%d filon%s · %d/h"], nodes, nodes > 1 and "s" or "", floor(PerHour(nodes, active) + 0.5))
  else
    parts[#parts + 1] = format(L["%d filon%s"], nodes, nodes > 1 and "s" or "")
  end
  local free = FreeBagSlots()
  if free then
    local txt = format(L["sacs : %d libre%s"], free, free > 1 and "s" or "")
    if free < 5 then txt = "|cffff2020" .. txt .. "|r" end
    parts[#parts + 1] = txt
  end
  statsText:SetText(concat(parts, " · "))

  if session and session.value > 0 and active >= MIN_RATE_TIME then
    rateText:SetText("≈ " .. ns.W.Money(PerHour(session.value, active), true) .. L["/h"])
  else
    rateText:SetText("")
  end
end

local function Update()
  if not ns.db then return end
  session = ns.Market.Session()
  if session.value > 0 then
    valueText:SetText("+" .. ns.W.Money(session.value, true))
    valueText:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
  else
    valueText:SetText(session.count > 0 and L["sans prix"] or "0")
    valueText:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
  end

  local list = session.rows
  local shown = min(#list, MAX_ROWS)
  -- au-delà de 6 objets, la dernière ligne résume le reste
  if #list > MAX_ROWS then shown = MAX_ROWS - 1 end
  for i, r in ipairs(rows) do
    local e = list[i]
    if e and i <= shown then
      r.id = e.id
      r.icon:SetTexture(ns.ItemIcon(e.id))
      r.name:SetText(e.name)
      r.name:SetTextColor(QualityColor(e.id))
      r.qty:SetText("×" .. ns.Thousands(e.qty))
      r.value:SetText(e.value and ns.W.Money(e.value, true) or "?")
      r.value:SetTextColor((e.value and TEXT or MUTED)[1], (e.value and TEXT or MUTED)[2], (e.value and TEXT or MUTED)[3])
      r:Show()
    else
      r.id = nil
      r:Hide()
    end
  end

  local y = LIST_TOP + 3 + shown * ROW_H
  if #list > shown then
    local rest, restValue = 0, 0
    for i = shown + 1, #list do
      rest = rest + 1
      restValue = restValue + (list[i].value or 0)
    end
    moreText:ClearAllPoints()
    moreText:SetPoint("TOPLEFT", O, "TOPLEFT", 10, -y - 3)
    moreText:SetText(format(L["+ %d autre%s"], rest, rest > 1 and "s" or ""))
    moreValue:ClearAllPoints()
    moreValue:SetPoint("TOPRIGHT", O, "TOPRIGHT", -11, -y - 3)
    moreValue:SetText(restValue > 0 and ns.W.Money(restValue, true) or "")
    moreText:Show()
    moreValue:Show()
    y = y + ROW_H
  else
    moreText:Hide()
    moreValue:Hide()
  end

  empty:SetShown(#list == 0)
  if #list == 0 then y = LIST_TOP + 26 end

  if session.smelt and session.smelt > 0 then
    smeltText:ClearAllPoints()
    smeltText:SetPoint("TOPLEFT", O, "TOPLEFT", 10, -y - 5)
    smeltText:SetText(format(L["Fondu en barres : %s de plus"], "+" .. ns.W.Money(session.smelt, true)))
    smeltText:Show()
    y = y + 20
  else
    smeltText:Hide()
  end

  O:SetHeight(y + 8)
  UpdateClock()
end

---------------------------------------------------------------------------
-- Fondu à l'apparition et à la disparition (ease-out, court)
---------------------------------------------------------------------------
local fade
local function FadeTo(target)
  if fade and fade.target == target then return end
  fade = { from = O:GetAlpha(), target = target, t = 0, dur = target > 0 and 0.18 or 0.12 }
  if target > 0 then O:Show() end
end

local acc, check = 0, 0
O:SetScript("OnUpdate", function(self, elapsed)
  if fade then
    fade.t = min(1, fade.t + elapsed / fade.dur)
    local e = 1 - (1 - fade.t) ^ 3
    self:SetAlpha(fade.from + (fade.target - fade.from) * e)
    if fade.t >= 1 then
      if fade.target == 0 then self:Hide() end
      fade = nil
    end
  end
  if flashLeft > 0 then
    flashLeft = max(0, flashLeft - elapsed)
    local a = 0.35 * (flashLeft / FLASH_TIME) ^ 2
    for _, r in ipairs(rows) do r.flash:SetAlpha(r.id == flashID and a or 0) end
  end
  acc = acc + elapsed
  if acc >= 1 then
    acc = 0
    UpdateClock()
  end
  check = check + elapsed
  if check >= 2 then
    check = 0
    if not Wanted() then FadeTo(0) end
  end
end)

Evaluate = function()
  if not ns.db then return end
  if Wanted() then
    Update()
    FadeTo(1)
  elseif O:IsShown() then
    FadeTo(0)
  end
end

ns.Listen("READY", function()
  ApplyPoint()
  ns.OnEvent("PLAYER_ENTERING_WORLD", Evaluate)
  ns.OnEvent("BAG_UPDATE_DELAYED", function()
    if O:IsShown() then UpdateClock() end
  end)
end)

ns.Listen("MINING_LOOT", function(id)
  if id then flashID, flashLeft = id, FLASH_TIME end
  Evaluate()
end)

ns.Listen("DATA_CHANGED", function()
  if O:IsShown() then Update() end
end)
