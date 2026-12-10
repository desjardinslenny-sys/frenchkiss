--[[
  French Kiss - AuctionButton.lua
  Bouton posé sur la fenêtre de l'hôtel des ventes à chaque ouverture : il
  propose de scanner les prix des objets suivis par l'add-on (crafts, minerais,
  barres, pierres, gemmes). Rien ne part tant qu'on ne clique pas.
]]

local _, ns = ...
local L = ns.L
local W = ns.W
local format = string.format

local B = {}
ns.AuctionButton = B

local button

local function Estimate(n) return math.ceil(n * 0.45) end

local function IdleText()
  return format(L["French Kiss : scanner %d objets"], ns.Market.SCAN_COUNT)
end

function B.Update()
  if not button then return end
  local M = ns.Market
  if M.IsScanning() then
    local done, all = M.Progress()
    button:SetText(format(L["Scan %d/%d"], done, all))
    button:SetActive(false)
  else
    button:SetText(IdleText())
    button:SetActive(M.CanScan())
  end
end

local function OnEnter(self)
  local M = ns.Market
  local lines = {
    L["Scanner l'hôtel des ventes"],
    format(L["Met à jour le prix des %d objets suivis : crafts, minerais, barres, pierres et gemmes (environ %d s)."],
      M.SCAN_COUNT, Estimate(M.SCAN_COUNT)),
    L["Dernier scan : "] .. ns.FormatAgo(ns.db.lastScan),
  }
  if W then
    W.Tooltip(self, lines, "ANCHOR_TOP")
  else
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    for i, l in ipairs(lines) do
      if i == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 1, 1, 1, true) end
    end
    GameTooltip:Show()
  end
end

local function Create()
  -- AuctionHouseFrame (Blizzard_AuctionHouseUI) existe quand AUCTION_HOUSE_SHOW arrive ;
  -- sinon on se rabat sur le haut de l'écran.
  local host = AuctionHouseFrame
  local parent = host or UIParent
  if W then
    button = W.Button(parent, IdleText(), 230, 22)
  else
    button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(230, 22)
    function button:SetActive(on) self:SetEnabled(on and true or false) end
  end
  button.host = host
  button:SetFrameStrata("HIGH")
  button:ClearAllPoints()
  if host then
    -- au-dessus du coin haut droit de la fenêtre de l'HV, sans rien masquer
    button:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -4, 2)
  else
    button:SetPoint("TOP", UIParent, "TOP", 0, -110)
  end
  button:SetScript("OnClick", function() ns.Market.StartScan() end)
  button:SetScript("OnEnter", OnEnter)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function B.Get() return button end

ns.Listen("READY", function()
  ns.OnEvent("AUCTION_HOUSE_SHOW", function()
    if not ns.Market.Supported() then return end -- client sans l'HV moderne
    if not button then Create() end
    B.Update()
    button:Show()
  end)
  ns.OnEvent("AUCTION_HOUSE_CLOSED", function()
    if button then button:Hide() end
  end)
end)

ns.Listen("SCAN_PROGRESS", B.Update)
