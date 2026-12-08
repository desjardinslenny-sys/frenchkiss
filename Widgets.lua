--[[
  French Kiss - Widgets.lua
  Éléments d'interface au style de WoW. Chaque élément prend le modèle de
  Blizzard du client quand il existe (cadre à portrait, boutons rouges,
  onglets, encarts, cases à cocher), sinon un repli avec les textures
  classiques du jeu. Ainsi la fenêtre ressemble aux fenêtres du jeu.
]]

local _, ns = ...
local L = ns.L
local W = {}
ns.W = W

local floor, max, min = math.floor, math.max, math.min

-- Couleurs des polices du jeu (NORMAL, HIGHLIGHT, GREEN, RED, GRAY...)
W.C = {
  gold  = { 1.00, 0.82, 0.00 },
  white = { 1.00, 1.00, 1.00 },
  text  = { 0.93, 0.93, 0.93 },
  sub   = { 0.78, 0.78, 0.78 },
  muted = { 0.50, 0.50, 0.50 },
  green = { 0.10, 1.00, 0.10 },
  red   = { 1.00, 0.13, 0.13 },
  amber = { 1.00, 0.50, 0.25 },
}
W.HEX = { gold = "ffffd100", green = "ff19ff19", red = "ffff2020", muted = "ff808080",
  white = "ffffffff", amber = "ffff8040", sub = "ffc7c7c7" }

W.STATUSBAR = "Interface\\TargetingFrame\\UI-StatusBar"
W.HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
W.ROLE_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
W.ROLE_COORDS = {
  TANK    = { 0, 19 / 64, 22 / 64, 41 / 64 },
  HEALER  = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
  DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}
W.DIALOG_BACKDROP = {
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 32, edgeSize = 32,
  insets = { left = 11, right = 12, top = 12, bottom = 11 },
}
W.TOOLTIP_BACKDROP = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

function W.Paint(text, name) return "|c" .. W.HEX[name] .. text .. "|r" end
function W.Color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

function W.Sound(kit)
  if SOUNDKIT and SOUNDKIT[kit] then pcall(PlaySound, SOUNDKIT[kit]) end
end

---------------------------------------------------------------------------
-- Création avec le premier modèle présent dans le client
---------------------------------------------------------------------------
local function HasTemplate(t)
  if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
    local ok, info = pcall(C_XMLUtil.GetTemplateInfo, t)
    return ok and info ~= nil
  end
  return true -- impossible de savoir : on essaie
end

function W.Create(frameType, name, parent, ...)
  for i = 1, select("#", ...) do
    local template = select(i, ...)
    if template and HasTemplate(template) then
      local ok, f = pcall(CreateFrame, frameType, name, parent, template)
      if ok and f then return f, template end
    end
  end
  return CreateFrame(frameType, name, parent), nil
end

function W.Font(parent, template, color, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if color then W.Color(fs, color) end
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

-- Libellé doré, comme les titres des panneaux du jeu
function W.Label(parent, text, x, y, template)
  local fs = W.Font(parent, template or "GameFontNormal", nil)
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetText(text)
  return fs
end

function W.Tooltip(owner, lines, anchor)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  for i, l in ipairs(lines) do
    if i == 1 then
      GameTooltip:AddLine(l, 1, 0.82, 0)
    else
      GameTooltip:AddLine(l, 1, 1, 1, true)
    end
  end
  GameTooltip:Show()
end

function W.HideTooltip() GameTooltip:Hide() end

---------------------------------------------------------------------------
-- Fenêtre : cadre à portrait de Blizzard (titre, portrait, bouton fermer)
---------------------------------------------------------------------------
function W.Window(name, w, h, title, portrait)
  local f, t = W.Create("Frame", name, UIParent, "ButtonFrameTemplate", "PortraitFrameTemplate", "BackdropTemplate")
  f:SetSize(w, h)
  f.native = (t == "ButtonFrameTemplate" or t == "PortraitFrameTemplate")
  if f.native then
    if f.SetTitle then
      f:SetTitle(title)
    elseif f.TitleText then
      f.TitleText:SetText(title)
    elseif f.TitleContainer and f.TitleContainer.TitleText then
      f.TitleContainer.TitleText:SetText(title)
    end
    local p = f.portrait or (f.PortraitContainer and f.PortraitContainer.portrait)
    if f.SetPortraitToAsset then
      pcall(f.SetPortraitToAsset, f, portrait)
    elseif p and SetPortraitToTexture then
      pcall(SetPortraitToTexture, p, portrait)
    elseif p then
      p:SetTexture(portrait)
    end
    if f.Inset then f.Inset:Hide() end
    if ButtonFrameTemplate_HideButtonBar then pcall(ButtonFrameTemplate_HideButtonBar, f) end
  else
    -- repli : boîte de dialogue classique, médaille en haut à gauche
    if f.SetBackdrop then f:SetBackdrop(W.DIALOG_BACKDROP) end
    local tt = W.Font(f, "GameFontNormal", nil, "CENTER")
    tt:SetPoint("TOP", 0, -16)
    tt:SetText(title)
    local logo = f:CreateTexture(nil, "OVERLAY")
    logo:SetSize(56, 56)
    logo:SetPoint("TOPLEFT", -6, 8)
    logo:SetTexture(portrait)
    local close = W.Create("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() f:Hide() end)
    f.CloseButton = close
  end
  f.CloseButton = f.CloseButton or (name and _G[name .. "CloseButton"])
  return f
end

-- Onglets du bas de la fenêtre (comme la fiche de personnage)
function W.BottomTabs(frame, labels, onSelect)
  frame.Tabs = {}
  local name = frame:GetName()
  local prev
  for i, text in ipairs(labels) do
    local tab, t = W.Create("Button", name .. "Tab" .. i, frame, "PanelTabButtonTemplate", "CharacterFrameTabButtonTemplate", "UIPanelButtonTemplate")
    tab:SetID(i)
    tab:SetText(text)
    tab.native = (t == "PanelTabButtonTemplate" or t == "CharacterFrameTabButtonTemplate")
    if tab.native and PanelTemplates_TabResize then
      pcall(PanelTemplates_TabResize, tab, 0)
    else
      tab:SetSize(110, 24)
    end
    tab:ClearAllPoints()
    if prev then
      local gap = (tab.LeftActive or not tab.native) and 3 or -15
      tab:SetPoint("TOPLEFT", prev, "TOPRIGHT", gap, 0)
    else
      tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 11, 2)
    end
    tab:SetScript("OnClick", function(self)
      W.Sound("IG_CHARACTER_INFO_TAB")
      onSelect(self:GetID())
    end)
    frame.Tabs[i] = tab
    prev = tab
  end
  if PanelTemplates_SetNumTabs then pcall(PanelTemplates_SetNumTabs, frame, #labels) end

  function frame:SelectTab(i)
    if self.Tabs[1].native and PanelTemplates_SetTab then
      pcall(PanelTemplates_SetTab, self, i)
    else
      for j, tab in ipairs(self.Tabs) do
        if j == i then tab:LockHighlight() else tab:UnlockHighlight() end
      end
    end
  end

  function frame:SetTabText(i, text)
    local tab = self.Tabs[i]
    tab:SetText(text)
    if tab.native and PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
  end
end

-- Onglets du haut (sous-parties d'une section)
function W.TopTabs(parent, labels, onSelect, namePrefix)
  local group = CreateFrame("Frame", nil, parent)
  group:SetSize(10, 24)
  group.tabs = {}
  local prev
  for i, text in ipairs(labels) do
    local tab, t = W.Create("Button", namePrefix and (namePrefix .. i), group, "TabButtonTemplate", "UIPanelButtonTemplate")
    tab.isTab = (t == "TabButtonTemplate")
    tab:SetText(text)
    if tab.isTab and PanelTemplates_TabResize then
      pcall(PanelTemplates_TabResize, tab, 0)
    else
      local fs = tab:GetFontString()
      tab:SetSize(max(84, (fs and fs:GetStringWidth() or 60) + 28), 22)
    end
    if prev then
      tab:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", tab.isTab and 0 or 2, 0)
    else
      tab:SetPoint("BOTTOMLEFT", group, "BOTTOMLEFT", 0, 0)
    end
    tab:SetScript("OnClick", function()
      W.Sound("IG_CHARACTER_INFO_TAB")
      group:Select(i)
      onSelect(i)
    end)
    group.tabs[i] = tab
    prev = tab
  end

  function group:Select(i)
    self.selected = i
    for j, tab in ipairs(self.tabs) do
      if tab.isTab and PanelTemplates_SelectTab then
        if j == i then pcall(PanelTemplates_SelectTab, tab) else pcall(PanelTemplates_DeselectTab, tab) end
      elseif j == i then
        tab:LockHighlight()
      else
        tab:UnlockHighlight()
      end
    end
  end

  function group:SetLabel(i, text)
    local tab = self.tabs[i]
    tab:SetText(text)
    if tab.isTab and PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0) end
    if self.selected == i and tab.isTab and PanelTemplates_SelectTab then pcall(PanelTemplates_SelectTab, tab) end
  end
  return group
end

---------------------------------------------------------------------------
-- Encarts, boutons, cases, barres
---------------------------------------------------------------------------
-- Encart sombre en creux (comme les panneaux de la fiche de personnage)
function W.Inset(parent, x, y, w, h)
  local f, t = W.Create("Frame", nil, parent, "InsetFrameTemplate", "BackdropTemplate")
  f:SetSize(w, h)
  f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  if t ~= "InsetFrameTemplate" and f.SetBackdrop then
    f:SetBackdrop(W.TOOLTIP_BACKDROP)
    f:SetBackdropColor(0, 0, 0, 0.6)
    f:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.9)
  end
  return f
end

-- Bouton rouge à texte doré
function W.Button(parent, text, w, h)
  local b = W.Create("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h or 22)
  b:SetText(text)
  if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
  function b:SetActive(on) self:SetEnabled(on and true or false) end
  return b
end

function W.Check(parent, label)
  local c = W.Create("CheckButton", nil, parent, "UICheckButtonTemplate", "ChatConfigCheckButtonTemplate")
  c:SetSize(24, 24)
  if c.Text then c.Text:SetText("") end
  if c.text then c.text:SetText("") end
  c.label = W.Font(c, "GameFontHighlightSmall", W.C.text)
  c.label:SetPoint("LEFT", c, "RIGHT", 1, 1)
  c.label:SetText(label)
  c:SetHitRectInsets(0, -(c.label:GetStringWidth() + 6), 0, 0)
  return c
end

-- Boutons radio côte à côte ; group:Select(i)
function W.Radios(parent, labels, onSelect, spacing)
  local group = CreateFrame("Frame", nil, parent)
  group:SetSize(10, 20)
  group.buttons = {}
  local x = 0
  for i, text in ipairs(labels) do
    local r = W.Create("CheckButton", nil, group, "UIRadioButtonTemplate")
    r:SetSize(16, 16)
    r:SetPoint("LEFT", group, "LEFT", x, 0)
    if r.text then r.text:SetText("") end
    r.label = W.Font(r, "GameFontHighlightSmall", W.C.text)
    r.label:SetPoint("LEFT", r, "RIGHT", 2, 0)
    r.label:SetText(text)
    r:SetHitRectInsets(0, -(r.label:GetStringWidth() + 4), 0, 0)
    r:SetScript("OnClick", function()
      group:Select(i)
      onSelect(i)
    end)
    group.buttons[i] = r
    x = x + 22 + r.label:GetStringWidth() + (spacing or 12)
  end
  function group:Select(i)
    self.selected = i
    for j, r in ipairs(self.buttons) do r:SetChecked(j == i) end
  end
  return group
end

function W.Highlight(f, alpha)
  local hl = f:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture(W.HIGHLIGHT)
  hl:SetBlendMode("ADD")
  hl:SetAllPoints()
  hl:SetAlpha(alpha or 0.55)
  return hl
end

-- Surbrillance dorée permanente d'un rang choisi
function W.Selection(f)
  local t = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  t:SetTexture(W.HIGHLIGHT)
  t:SetBlendMode("ADD")
  t:SetVertexColor(1, 0.82, 0, 0.6)
  t:SetAllPoints()
  t:Hide()
  return t
end

-- Barre de statut du jeu (texture des barres de vie)
function W.Bar(parent, w, h, rgb)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetSize(w, h)
  bar:SetStatusBarTexture(W.STATUSBAR)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  rgb = rgb or { 0, 0.75, 0 }
  bar:SetStatusBarColor(rgb[1], rgb[2], rgb[3])
  bar.bg = bar:CreateTexture(nil, "BACKGROUND")
  bar.bg:SetAllPoints()
  bar.bg:SetColorTexture(0, 0, 0, 0.55)
  return bar
end

-- Petit cadre noir d'une barre (bordure d'un pixel)
function W.BarBorder(bar)
  local edges = {}
  for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, -1 } }) do
    local t = bar:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(0, 0, 0, 0.9)
    t:SetPoint(spec[1], bar, spec[1], 0, spec[4])
    t:SetPoint(spec[2], bar, spec[2], 0, spec[4])
    t:SetHeight(1)
    edges[i] = t
  end
  return edges
end

function W.Divider(parent, y, inset)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetColorTexture(0.55, 0.55, 0.55, 0.35)
  t:SetPoint("TOPLEFT", inset or 12, y)
  t:SetPoint("TOPRIGHT", -(inset or 12), y)
  t:SetHeight(1)
  return t
end

-- Flèches « page précédente / suivante » du grimoire
function W.Arrow(parent, dir, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(24, 24)
  local base = (dir < 0) and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-" or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-"
  b:SetNormalTexture(base .. "Up")
  b:SetPushedTexture(base .. "Down")
  b:SetDisabledTexture(base .. "Disabled")
  b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  b:SetScript("OnClick", function(self)
    W.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    onClick(self)
  end)
  return b
end

-- Valeur réglable : ◀ texte ▶
function W.Stepper(parent, width, onStep)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(width, 24)
  f.prev = W.Arrow(f, -1, function() onStep(-1) end)
  f.prev:SetPoint("LEFT")
  f.next = W.Arrow(f, 1, function() onStep(1) end)
  f.next:SetPoint("RIGHT")
  f.text = W.Font(f, "GameFontHighlight", W.C.white, "CENTER")
  f.text:SetPoint("LEFT", f.prev, "RIGHT", 2, 0)
  f.text:SetPoint("RIGHT", f.next, "LEFT", -2, 0)
  return f
end

function W.Edit(parent, w, maxLetters)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20)
  e:SetAutoFocus(false)
  if maxLetters then e:SetMaxLetters(maxLetters) end
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return e
end

-- Icône de rôle (tank, soigneur, dégâts) tirée de l'atlas du jeu
function W.SetRoleIcon(tex, role)
  local c = W.ROLE_COORDS[role] or W.ROLE_COORDS.DAMAGER
  tex:SetTexture(W.ROLE_TEXTURE)
  tex:SetTexCoord(c[1], c[2], c[3], c[4])
end

function W.Icon(parent, size)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetSize(size, size)
  t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  return t
end

-- Montant avec les pièces du jeu (or, argent, cuivre)
function W.Money(copper, short)
  if not copper then return "-" end
  local neg = copper < 0
  copper = math.abs(floor(copper + 0.5))
  if short and copper >= 100000 then copper = floor(copper / 10000 + 0.5) * 10000 end
  local s
  if GetCoinTextureString then
    s = GetCoinTextureString(copper)
  else
    s = ns.FormatMoney(copper, short)
  end
  return (neg and "-" or "") .. s
end
