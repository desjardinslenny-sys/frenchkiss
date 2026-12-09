--[[
  French Kiss - UI.lua
  La fenêtre principale, au style des fenêtres du jeu :
  - cadre à portrait de Blizzard (médaille French Kiss), titre, bouton fermer ;
  - onglets du bas : French Kiss, Économie, PvP ;
  - onglets du haut : les parties de la section choisie ;
  - pied : résumé à gauche, boutons à droite.
  Chaque partie (Calendrier, Recharges, Alterac...) est un « panneau »
  déclaré par son fichier avec UI.NewView.
]]

local _, ns = ...
local L = ns.L
local W = ns.W
local C, Paint = W.C, W.Paint

local tinsert = table.insert
local format = string.format

local FRAME_W, FRAME_H = 560, 440

local UI = {}
ns.UI = UI
UI.PAD = 9          -- marge intérieure d'un panneau
UI.W = 528          -- largeur utile d'un panneau
UI.H = 348          -- hauteur d'un panneau
UI.CARD_H = 314     -- hauteur des encarts (laisse une ligne d'aide en bas)

UI.SECTIONS = {
  { key = "guild", label = "French Kiss", tabs = { "calendar", "alerts", "members" }, labels = { L["Calendrier"], L["Alertes"], L["Membres"] } },
  { key = "eco",   label = L["Économie"],    tabs = { "recharges", "gains", "mining" },  labels = { L["Recharges"], L["Gains"], L["Minage"] } },
  { key = "pvp",   label = "PvP",         tabs = { "alterac" },                       labels = { "Alterac" } },
}
local SECTIONS = UI.SECTIONS
local SECTION_INDEX = { guild = 1, eco = 2, pvp = 3 }
local state = { section = 1, tab = { 1, 1, 1 }, avView = 1 }
UI.state = state

---------------------------------------------------------------------------
-- Cadre
---------------------------------------------------------------------------
local Main = W.Window("FrenchKissMainFrame", FRAME_W, FRAME_H, "French Kiss", ns.LOGO)
Main:Hide()
Main:SetFrameStrata("HIGH")
Main:SetToplevel(true)
Main:SetClampedToScreen(true)
Main:SetMovable(true)
Main:EnableMouse(true)
Main:RegisterForDrag("LeftButton")
tinsert(UISpecialFrames, "FrenchKissMainFrame") -- Échap ferme la fenêtre
UI.Main = Main

local function ApplyPoint()
  Main:ClearAllPoints()
  local p = ns.db and ns.db.settings.mainPoint
  if p then
    Main:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    Main:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
end

Main:SetScript("OnDragStart", function(self) self:StartMoving() end)
Main:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  self:SetUserPlaced(false)
  local p, _, rp, x, y = self:GetPoint(1)
  ns.db.settings.mainPoint = { p, rp, x, y }
end)

---------------------------------------------------------------------------
-- Panneaux
---------------------------------------------------------------------------
local views = {}
local Refresh

function UI.NewView(key)
  local f = CreateFrame("Frame", nil, Main)
  f:SetPoint("TOPLEFT", Main, "TOPLEFT", 6, -62)
  f:SetPoint("BOTTOMRIGHT", Main, "BOTTOMRIGHT", -8, 30)
  f:Hide()
  f.key = key
  views[key] = f
  return f
end

local function CurrentView()
  local sec = SECTIONS[state.section]
  local key = sec.tabs[state.tab[state.section]]
  if key == "alterac" then return (state.avView == 2) and "avbases" or "avrep" end
  return key
end
UI.CurrentView = CurrentView

local function ShowViews()
  local current = CurrentView()
  for k, f in pairs(views) do f:SetShown(k == current) end
end

-- Réglages propres à une section, en haut à droite
local sectionControls = {}
function UI.SectionControl(sectionKey, frame)
  sectionControls[sectionKey] = sectionControls[sectionKey] or {}
  tinsert(sectionControls[sectionKey], frame)
  frame:Hide()
end

---------------------------------------------------------------------------
-- Onglets du haut (parties) et du bas (sections)
---------------------------------------------------------------------------
local topTabs = {}
for i, sec in ipairs(SECTIONS) do
  local group = W.TopTabs(Main, sec.labels, function(j)
    state.tab[i] = j
    ShowViews()
    Refresh()
  end, "FrenchKissMainFrameTop" .. i .. "Tab")
  group:SetPoint("BOTTOMLEFT", Main, "TOPLEFT", 64, -60)
  group:Hide()
  topTabs[i] = group
end

-- PvP · Alterac : réputation ou bases (à droite)
local avTabs = W.TopTabs(Main, { L["Réputation"], L["Bases"] }, function(j)
  state.avView = j
  ShowViews()
  Refresh()
end, "FrenchKissMainFrameAlteracTab")
local avWidth = 0
for _, tab in ipairs(avTabs.tabs) do avWidth = avWidth + tab:GetWidth() end
avTabs:SetPoint("BOTTOMLEFT", Main, "TOPRIGHT", -10 - avWidth, -60)
UI.SectionControl("pvp", avTabs)

local SetSection
W.BottomTabs(Main, { SECTIONS[1].label, SECTIONS[2].label, SECTIONS[3].label }, function(i) SetSection(i) end)

---------------------------------------------------------------------------
-- Pied
---------------------------------------------------------------------------
local summary = W.Font(Main, "GameFontHighlightSmall", C.text)
summary:SetPoint("BOTTOMLEFT", Main, "BOTTOMLEFT", 14, 10)
summary:SetWidth(270)
summary:SetWordWrap(false)

local footerButtons = {}
-- Bouton du pied, affiché pour les panneaux donnés (de gauche à droite dans l'ordre de création)
function UI.FooterButton(viewKeys, text, width, onClick)
  local b = W.Button(Main, text, width, 22)
  b:Hide()
  b:SetScript("OnClick", onClick)
  local set = {}
  for _, k in ipairs(viewKeys) do set[k] = true end
  tinsert(footerButtons, { button = b, views = set })
  return b
end

local function LayoutFooter(view)
  local anchor
  local used = 0
  for i = #footerButtons, 1, -1 do
    local fb = footerButtons[i]
    local b = fb.button
    local show = fb.views[view] and (not b.visibleIf or b.visibleIf())
    b:SetShown(show and true or false)
    if show then
      b:ClearAllPoints()
      if anchor then
        b:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
        used = used + 4
      else
        b:SetPoint("BOTTOMRIGHT", Main, "BOTTOMRIGHT", -8, 5)
      end
      used = used + b:GetWidth()
      anchor = b
    end
  end
  -- le résumé s'arrête avant le premier bouton
  summary:SetWidth(math.max(80, math.min(270, FRAME_W - 14 - 8 - used - 10)))
end

---------------------------------------------------------------------------
-- Rafraîchissement
---------------------------------------------------------------------------
local labelCache = {}
local function UpdateLabels()
  local cal, alerts = ns.Calendar.Unanswered(), ns.Guild.AlertCount()
  local wanted = {
    cal > 0 and format(L["Calendrier (%d)"], cal) or L["Calendrier"],
    alerts > 0 and format(L["Alertes (%d)"], alerts) or L["Alertes"],
  }
  for i, text in ipairs(wanted) do
    if labelCache[i] ~= text then
      labelCache[i] = text
      topTabs[1]:SetLabel(i, text)
    end
  end
end

Refresh = function()
  if not ns.db or not Main:IsShown() then return end
  local key = CurrentView()
  local view = views[key]
  if view and view.Refresh then view.Refresh() end
  summary:SetText(view and view.Summary and view.Summary() or "")
  LayoutFooter(key)
  UpdateLabels()
end
UI.Refresh = Refresh

SetSection = function(i)
  local changed = state.section ~= i
  state.section = i
  Main:SelectTab(i)
  for j, group in ipairs(topTabs) do
    group:SetShown(j == i)
    if j == i then group:Select(state.tab[j]) end
  end
  local key = SECTIONS[i].key
  for sec, list in pairs(sectionControls) do
    for _, frame in ipairs(list) do frame:SetShown(sec == key) end
  end
  if key == "pvp" then avTabs:Select(state.avView) end
  if changed and key == "guild" then ns.Guild.Request() end
  ShowViews()
  Refresh()
end

local acc = 0
Main:SetScript("OnUpdate", function(_, elapsed)
  acc = acc + elapsed
  if acc >= 1 then
    acc = 0
    Refresh()
  end
end)

Main:SetScript("OnShow", function() W.Sound("IG_CHARACTER_INFO_OPEN") end)
Main:SetScript("OnHide", function()
  W.Sound("IG_CHARACTER_INFO_CLOSE")
  GameTooltip:Hide()
end)

---------------------------------------------------------------------------
-- Ouverture
---------------------------------------------------------------------------
local function Open(section, tab)
  ns.ScanCooldowns()
  section = section or state.section
  if tab then state.tab[section] = tab end
  state.section = 0 -- force l'affichage de la section
  Main:Show()
  SetSection(section)
end

function ns.ToggleMain()
  if Main:IsShown() then Main:Hide() else Open() end
end

-- Ouvre une section ("guild", "eco", "pvp"), une partie, et pour Alterac réputation (1) ou bases (2)
function ns.ShowSection(key, tab, avView)
  local i = SECTION_INDEX[key] or 1
  if avView then state.avView = avView end
  if Main:IsShown() then
    if tab then state.tab[i] = tab end
    state.section = 0
    SetSection(i)
  else
    Open(i, tab)
  end
end

-- Économie : 1 Recharges, 2 Gains, 3 Minage
function ns.ShowTab(i) ns.ShowSection("eco", i) end

for _, msg in ipairs({ "DATA_CHANGED", "SCAN_PROGRESS", "ITEM_NAMES", "PVP_CHANGED", "GUILD_CHANGED", "CALENDAR_CHANGED" }) do
  ns.Listen(msg, function() Refresh() end)
end
ns.Listen("READY", ApplyPoint)
