--[[
  French Kiss - Minimap.lua
  Bouton de minicarte au format standard LibDataBroker + LibDBIcon.

  Pourquoi ce format : c'est celui que reconnaissent les add-ons qui
  rangent les boutons de la minicarte (MinimapButtonButton, MBB - Minimap
  Button Bag, SexyMap, ElvUI, Minimap Button Frame...) et les barres
  « broker » (ButtonBin, Bazooka, Titan Panel, ChocolateBar...).
  Le bouton s'appelle LibDBIcon10_FrenchKiss.

  Clic gauche : ouvrir / fermer la fenêtre
  Clic droit  : ouvrir le calendrier de guilde
  Glisser     : déplacer autour de la minicarte
]]

local _, ns = ...
local L = ns.L

local NAME = "FrenchKiss"
local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBI = LibStub and LibStub("LibDBIcon-1.0", true)
local dataobj, dot

local function ReadyCount()
  local t, n = time(), 0
  for _, c in pairs(ns.db.chars) do
    for _, e in pairs(c.cds or {}) do
      if e.endsAt and e.endsAt > 0 and e.endsAt <= t then n = n + 1 end
    end
  end
  return n
end

local function FillTooltip(tt)
  tt:AddLine("French Kiss", 1, 0.82, 0)
  local nextEvent = ns.Calendar and ns.Calendar.List()[1]
  if nextEvent then
    tt:AddDoubleLine(L["Prochaine sortie"], nextEvent.title .. " · " .. ns.Calendar.FormatShort(nextEvent.when), 1, 1, 1, 1, 0.82, 0)
  end
  local alerts = ns.Guild and ns.Guild.AlertCount() or 0
  if alerts > 0 then
    tt:AddDoubleLine(L["Alertes d'inactivité"], tostring(alerts), 1, 1, 1, 1, 0.5, 0.25)
  end
  if nextEvent or alerts > 0 then tt:AddLine(" ") end
  local t, shown = time(), 0
  for _, ck in ipairs(ns.SortedChars()) do
    local c = ns.db.chars[ck]
    for _, key in ipairs(ns.ORDER) do
      local e = c.cds and c.cds[key]
      if e and shown < 10 then
        shown = shown + 1
        local left = ns.ColoredName(ck) .. " · " .. ns.TRACKED[key].short
        if not e.endsAt or e.endsAt <= t then
          tt:AddDoubleLine(left, L["prêt"], 1, 1, 1, 0.31, 0.82, 0.54)
        else
          tt:AddDoubleLine(left, ns.FormatDuration(e.endsAt - t), 1, 1, 1, 1, 0.76, 0.33)
        end
      end
    end
  end
  if shown == 0 then tt:AddLine(L["Aucune recharge connue pour l'instant."], 0.62, 0.66, 0.72) end
  local mining = ns.Market.Mining()
  if mining.owned > 0 then
    tt:AddLine(" ")
    tt:AddDoubleLine(L["Stock de minage"], ns.FormatMoney(mining.stock, true), 0.62, 0.66, 0.72, 1, 0.82, 0.3)
  end
  tt:AddLine(" ")
  tt:AddLine(L["Clic : ouvrir · Clic droit : calendrier · Glisser : déplacer"], 0.6, 0.6, 0.6)
end

local function OnClick(_, button)
  if button == "RightButton" then
    ns.ShowSection("guild", 1)
  else
    ns.ToggleMain()
  end
end

-- Texte affiché par les barres broker, et point vert sur le bouton
local function Update()
  if not ns.db then return end
  local n = ReadyCount()
  if dataobj then
    dataobj.text = (n > 0) and (n .. (n > 1 and L[" prêtes"] or L[" prête"])) or "French Kiss"
  end
  if dot then dot:SetShown(n > 0) end
end

local function AddDot(button)
  dot = button:CreateTexture(nil, "OVERLAY", nil, 7)
  dot:SetSize(7, 7)
  dot:SetPoint("TOPRIGHT", button, "TOPRIGHT", -5, -5)
  dot:SetColorTexture(0.31, 0.82, 0.54, 1)
  local mask = button:CreateMaskTexture()
  mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  mask:SetAllPoints(dot)
  dot:AddMaskTexture(mask)
  dot:Hide()
end

local function ApplyVisibility()
  if not DBI then return end
  if ns.db.settings.minimap.hide then DBI:Hide(NAME) else DBI:Show(NAME) end
end

-- Compartiment d'add-ons (## AddonCompartmentFunc dans le .toc)
function FrenchKiss_Compartment(_, button)
  OnClick(nil, button)
end

ns.Listen("READY", function()
  local s = ns.db.settings
  -- reprise des réglages de la version 0.2
  if not s.minimap then
    s.minimap = { hide = s.minimapHidden and true or false, minimapPos = s.minimapAngle or 200 }
  end

  if not LDB then return end
  dataobj = LDB:NewDataObject(NAME, {
    type = "data source",
    label = "French Kiss",
    text = "French Kiss",
    icon = ns.ICON,
    OnClick = OnClick,
    OnTooltipShow = FillTooltip,
  })
  if dataobj and DBI and not DBI:IsRegistered(NAME) then
    DBI:Register(NAME, dataobj, s.minimap)
    local button = DBI:GetMinimapButton(NAME)
    if button then AddDot(button) end
  end
  Update()
  C_Timer.NewTicker(15, Update)
end)

ns.Listen("DATA_CHANGED", Update)
ns.Listen("MINIMAP_CHANGED", ApplyVisibility)
