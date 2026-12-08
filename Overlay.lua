--[[
  French Kiss - Overlay.lua
  Petit cadre affiché pendant la Vallée d'Alterac : chronos des bases en
  train d'être prises (la plus urgente en haut), réputation gagnée dans le BG
  et fin du renfort des généraux. Glisse le titre pour le déplacer.
]]

local _, ns = ...
local L = ns.L

local floor, max, min = math.floor, math.max, math.min
local format = string.format

local W, HEAD_H, ROW_H, MAX_ROWS = 232, 26, 20, 8
local TEXT = { 1, 1, 1 }
local MUTED = { 0.6, 0.6, 0.6 }
local GOLD = { 1.00, 0.82, 0.00 }
local RED = { 1, 0.13, 0.13 }
local STATUSBAR = "Interface\\TargetingFrame\\UI-StatusBar"

local O = CreateFrame("Frame", "FrenchKissAlteracOverlay", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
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

local function SavePoint()
  local p, _, rp, x, y = O:GetPoint(1)
  ns.db.settings.avOverlayPoint = { p, rp, x, y }
end

local function ApplyPoint()
  O:ClearAllPoints()
  local p = ns.db and ns.db.settings.avOverlayPoint
  if p then
    O:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    O:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -240, -220)
  end
end

-- En-tête : sert de poignée pour déplacer le cadre
local head = CreateFrame("Frame", nil, O)
head:SetPoint("TOPLEFT", 4, -4)
head:SetPoint("TOPRIGHT", -4, -4)
head:SetHeight(HEAD_H - 4)
head:EnableMouse(true)
head:RegisterForDrag("LeftButton")
head:SetScript("OnDragStart", function() O:StartMoving() end)
head:SetScript("OnDragStop", function()
  O:StopMovingOrSizing()
  O:SetUserPlaced(false)
  SavePoint()
end)
head:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:AddLine("French Kiss · Alterac", 1, 1, 1)
  GameTooltip:AddLine(L["Glisser : déplacer · /fk overlay off : masquer"], MUTED[1], MUTED[2], MUTED[3])
  GameTooltip:Show()
end)
head:SetScript("OnLeave", function() GameTooltip:Hide() end)

local icon = head:CreateTexture(nil, "ARTWORK")
icon:SetSize(16, 16)
icon:SetPoint("LEFT", 6, 0)
icon:SetTexture(ns.ICON)

local title = Font(head, "GameFontNormal", GOLD)
title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
title:SetText("Alterac")

local repText = Font(head, "GameFontHighlightSmall", GOLD, "RIGHT")
repText:SetPoint("RIGHT", -8, 0)

local headLine = O:CreateTexture(nil, "BORDER")
headLine:SetColorTexture(0.6, 0.6, 0.6, 0.4)
headLine:SetPoint("TOPLEFT", 6, -HEAD_H)
headLine:SetPoint("TOPRIGHT", -6, -HEAD_H)
headLine:SetHeight(1)

-- Rangs : une barre qui se vide par base en jeu
local rows = {}
for i = 1, MAX_ROWS do
  local r = CreateFrame("Frame", nil, O)
  r:SetSize(W - 10, ROW_H)
  r:SetPoint("TOPLEFT", O, "TOPLEFT", 5, -HEAD_H - 2 - (i - 1) * ROW_H)
  r.fill = r:CreateTexture(nil, "BACKGROUND", nil, 1)
  r.fill:SetPoint("TOPLEFT", 0, -1)
  r.fill:SetPoint("BOTTOMLEFT", 0, 1)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(14, 14)
  r.icon:SetPoint("LEFT", 6, 0)
  r.name = Font(r, "GameFontHighlightSmall", TEXT)
  r.name:SetPoint("LEFT", 26, 0)
  r.name:SetWidth(148)
  r.name:SetWordWrap(false)
  r.time = Font(r, "GameFontHighlightSmall", TEXT, "RIGHT")
  r.time:SetPoint("RIGHT", -8, 0)
  r:Hide()
  rows[i] = r
end

local buffLine = Font(O, "GameFontHighlightSmall", MUTED)
buffLine:SetWidth(W - 16)
buffLine:SetWordWrap(false)

local empty = Font(O, "GameFontHighlightSmall", MUTED)
empty:SetPoint("TOPLEFT", O, "TOPLEFT", 8, -HEAD_H - 6)
empty:SetText(L["Aucune base en jeu"])

local function Update()
  local P = ns.PvP
  local gain = P.SessionGain()
  if P.preview then
    repText:SetText(ns.IS_FR and "aperçu" or "preview")
  elseif gain then
    repText:SetText(format(L["%s%s rép"], gain >= 0 and "+" or "", ns.Thousands(gain)))
  else
    repText:SetText("")
  end

  local list = P.Nodes()
  local shown = min(#list, MAX_ROWS)
  for i, r in ipairs(rows) do
    local n = list[i]
    if n and i <= shown then
      local rgb = P.FACTION_RGB[n.side] or MUTED
      ns.SetPOIIcon(r.icon, n.icon)
      r.name:SetText(n.name)
      if n.remaining then
        r.time:SetText(ns.FormatClock(n.remaining))
        local c = (n.remaining <= 30 and not n.ours) and RED or TEXT
        r.time:SetTextColor(c[1], c[2], c[3])
        local w = floor((W - 10) * max(0, min(1, n.remaining / n.total)) + 0.5)
        r.fill:SetShown(w >= 1)
        if w >= 1 then
          r.fill:SetWidth(w)
          r.fill:SetTexture(STATUSBAR)
          r.fill:SetVertexColor(rgb[1], rgb[2], rgb[3], 0.7)
        end
      else
        r.time:SetText("?")
        r.time:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
        r.fill:Show()
        r.fill:SetWidth(W - 10)
        r.fill:SetTexture(STATUSBAR)
        r.fill:SetVertexColor(rgb[1], rgb[2], rgb[3], 0.2)
      end
      r:Show()
    else
      r:Hide()
    end
  end
  empty:SetShown(shown == 0)

  local body = (shown > 0) and (shown * ROW_H + 4) or 24
  local clock, buffLeft = P.MatchClock()
  if clock and buffLeft and buffLeft > 0 then
    buffLine:ClearAllPoints()
    buffLine:SetPoint("TOPLEFT", O, "TOPLEFT", 8, -HEAD_H - body - 2)
    buffLine:SetText(L["Renfort des généraux · "] .. ns.FormatClock(buffLeft))
    buffLine:Show()
    body = body + 18
  else
    buffLine:Hide()
  end
  O:SetHeight(HEAD_H + body + 6)
end

-- Fondu à l'apparition et à la disparition
local fade
local function FadeTo(target)
  if fade and fade.target == target then return end
  fade = { from = O:GetAlpha(), target = target, t = 0, dur = target > 0 and 0.18 or 0.12 }
  if target > 0 then O:Show() end
end

local acc = 0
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
  acc = acc + elapsed
  if acc >= 0.1 then
    acc = 0
    Update()
  end
end)

local function Evaluate()
  if not ns.db then return end
  local want = ns.db.settings.avOverlay and ns.PvP.IsActive()
  if want then
    Update()
    FadeTo(1)
  elseif O:IsShown() then
    FadeTo(0)
  end
end

ns.Listen("READY", ApplyPoint)
ns.Listen("PVP_CHANGED", Evaluate)
