--[[
  French Kiss - PanelPvP.lua
  Section PvP > Alterac : Réputation (niveau, gains par BG, marques) et
  Bases (chronos des tours, fortins et cimetières pendant la partie).
]]

local _, ns = ...
local L = ns.L
local W, UI = ns.W, ns.UI
local C, Paint = W.C, W.Paint

local floor, max, min = math.floor, math.max, math.min
local format = string.format
local tinsert = table.insert

local PAD, CARD_H = UI.PAD, UI.CARD_H
local PVP_VIEWS = { "avrep", "avbases" }
local P = ns.PvP
local FACTION_RGB = P.FACTION_RGB

local function SignedRep(n)
  n = floor(n + 0.5)
  return (n >= 0 and "+" or "") .. ns.Thousands(n)
end

local function KV(parent, y, label)
  local k = W.Font(parent, "GameFontHighlightSmall", C.sub)
  k:SetPoint("TOPLEFT", 14, y)
  k:SetText(label)
  local v = W.Font(parent, "GameFontHighlight", C.white, "RIGHT")
  v:SetPoint("TOPRIGHT", -14, y + 1)
  return k, v
end

local function Hint(parent)
  local fs = W.Font(parent, "GameFontDisableSmall", nil)
  fs:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", PAD + 2, 6)
  fs:SetWidth(UI.W - 4)
  fs:SetWordWrap(false)
  return fs
end

-- Boutons du pied
local overlayBtn = UI.FooterButton(PVP_VIEWS, L["Overlay : oui"], 110, function()
  ns.db.settings.avOverlay = not ns.db.settings.avOverlay
  ns.Fire("PVP_CHANGED")
end)
overlayBtn:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Overlay en BG"], L["Petit cadre avec les chronos des bases et la réputation du BG, affiché seulement dans la Vallée d'Alterac."] }, "ANCHOR_TOP")
end)
overlayBtn:SetScript("OnLeave", W.HideTooltip)

local previewBtn = UI.FooterButton(PVP_VIEWS, L["Aperçu en BG"], 110, function()
  P.StartPreview()
  ns.ShowSection("pvp", 1, 2)
end)
previewBtn:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Aperçu en BG"], L["Affiche 45 s de chronos fictifs, dans cette fenêtre et dans l'overlay, pour le placer où tu veux (glisse son titre)."] }, "ANCHOR_TOP")
end)
previewBtn:SetScript("OnLeave", W.HideTooltip)

local function UpdatePvPControls()
  overlayBtn:SetText(ns.db.settings.avOverlay and L["Overlay : oui"] or L["Overlay : non"])
  previewBtn:SetActive(P.preview == nil and not P.inAV)
end

local function PvPSummary()
  local gain = P.SessionGain()
  local bgs, leftRep = P.ToExalted()
  if gain then return L["Ce BG : "] .. Paint(SignedRep(gain) .. L[" rép"], "gold") end
  if leftRep and leftRep <= 0 then return Paint(L["Exalté"], "green") .. L[" à Alterac"] end
  if bgs and bgs > 0 then return L["Exalté dans "] .. Paint(format(L["≈ %d BG"], bgs), "gold") end
  return L["Réputation d'Alterac"]
end

---------------------------------------------------------------------------
-- Réputation
---------------------------------------------------------------------------
local repPanel = UI.NewView("avrep")
local rp = { hist = {} }
local BAR_W = 226
local HISTORY_ROWS = 9

local repCard = W.Inset(repPanel, PAD, -2, 254, CARD_H)
repCard:EnableMouse(true)
W.Label(repCard, L["Réputation"], 14, -12)
rp.faction = W.Font(repCard, "GameFontHighlight", C.white)
rp.faction:SetPoint("TOPLEFT", 14, -30)

rp.standing = W.Font(repCard, "GameFontHighlightLarge", C.white)
rp.standing:SetPoint("TOPLEFT", 14, -50)

rp.ghost = W.Bar(repCard, BAR_W, 14)
rp.ghost:SetPoint("TOPLEFT", 14, -74)
rp.ghost:SetAlpha(0.4)
rp.bar = W.Bar(repCard, BAR_W, 14)
rp.bar:SetPoint("TOPLEFT", 14, -74)
rp.bar.bg:SetColorTexture(0, 0, 0, 0) -- le fond est celui de la barre fantôme
rp.bar:SetFrameLevel(rp.ghost:GetFrameLevel() + 1)
W.BarBorder(rp.ghost)
rp.barText = W.Font(rp.bar, "GameFontHighlightSmall", C.white, "CENTER")
rp.barText:SetPoint("CENTER", rp.bar, "CENTER", 0, 1)

rp.barSub = W.Font(repCard, "GameFontHighlightSmall", C.sub)
rp.barSub:SetPoint("TOPLEFT", 14, -96)
rp.barSub:SetWidth(BAR_W)
rp.barSub:SetWordWrap(false)

W.Divider(repCard, -114)
rp.k1, rp.v1 = KV(repCard, -126, L["Dernier BG"])
rp.k2, rp.v2 = KV(repCard, -150, L["Moyenne par BG"])
rp.k3, rp.v3 = KV(repCard, -174, L["Par heure de BG"])
rp.k4, rp.v4 = KV(repCard, -198, L["Exalté dans"])

rp.foot = W.Font(repCard, "GameFontDisableSmall", nil)
rp.foot:SetPoint("BOTTOMLEFT", 14, 12)
rp.foot:SetWidth(BAR_W)
rp.foot:SetWordWrap(false)

repCard:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(L["Alterac · tous tes persos"], 1, 0.82, 0)
  local any = false
  for _, ck in ipairs(ns.SortedChars()) do
    local av = ns.db.chars[ck].av
    if av and av.rep then
      any = true
      local right = format("%s · %s", P.StandingLabel(av.reaction), ns.Thousands(av.rep))
      if av.marks and av.marks > 0 then right = right .. format(L[" · %d marques"], av.marks) end
      GameTooltip:AddDoubleLine(ns.ColoredName(ck), right, 1, 1, 1, 1, 1, 1)
    end
  end
  if not any then GameTooltip:AddLine(L["Connecte tes persos une fois pour les voir ici."], 1, 1, 1, true) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L["Réputation mesurée entre l'entrée et la sortie du BG."], C.muted[1], C.muted[2], C.muted[3], true)
  GameTooltip:Show()
end)
repCard:SetScript("OnLeave", W.HideTooltip)

local marksCard = W.Inset(repPanel, PAD + 266, -2, 262, CARD_H)
W.Label(marksCard, L["Marques d'Alterac"], 14, -12)
rp.markIcon = W.Icon(marksCard, 36)
rp.markIcon:SetPoint("TOPLEFT", 14, -32)
rp.marks = W.Font(marksCard, "GameFontHighlightLarge", C.white)
rp.marks:SetPoint("TOPLEFT", rp.markIcon, "TOPRIGHT", 10, -2)
rp.marksSub = W.Font(marksCard, "GameFontDisableSmall", nil)
rp.marksSub:SetPoint("BOTTOMLEFT", rp.markIcon, "BOTTOMRIGHT", 10, 2)
rp.k5, rp.v5 = KV(marksCard, -82, L["À rendre"])

local repEdit = W.Edit(marksCard, 80, 9)
repEdit:SetJustifyH("CENTER")
repEdit:SetFrameLevel(marksCard:GetFrameLevel() + 10)
repEdit:Hide()
repEdit:SetScript("OnEnterPressed", function(self)
  local a, b = self:GetText():match("(%d+)%D+(%d+)")
  local t = ns.db.settings.avTurnIn
  if a and b then
    a, b = tonumber(a), tonumber(b)
    if a >= 1 and a <= 30 and b >= 1 and b <= 5000 then t.marks, t.rep, t.auto = a, b, false end
  else
    local n = tonumber(self:GetText():match("(%d+)"))
    if n and n >= 1 and n <= 5000 then t.rep, t.auto = n, false end
  end
  self:ClearFocus()
  self:Hide()
  ns.Fire("PVP_CHANGED")
end)
repEdit:SetScript("OnEditFocusLost", function(self) self:Hide() end)
repPanel:SetScript("OnHide", function() repEdit:Hide() end)

rp.ratio = CreateFrame("Button", nil, marksCard)
rp.ratio:SetSize(234, 18)
rp.ratio:SetPoint("TOPLEFT", 14, -102)
rp.ratio:RegisterForClicks("LeftButtonUp", "RightButtonUp")
rp.ratio.label = W.Font(rp.ratio, "GameFontNormalSmall", nil)
rp.ratio.label:SetPoint("LEFT")
rp.ratio:SetScript("OnClick", function(self, button)
  local t = ns.db.settings.avTurnIn
  if button == "RightButton" then
    t.marks, t.rep, t.auto = 3, 250, false
    ns.Fire("PVP_CHANGED")
    return
  end
  repEdit:ClearAllPoints()
  repEdit:SetPoint("RIGHT", self, "RIGHT", 0, 0)
  repEdit:SetText(format("%d / %d", t.marks, t.rep))
  repEdit:Show()
  repEdit:SetFocus()
  repEdit:HighlightText()
end)
rp.ratio:SetScript("OnEnter", function(self)
  W.Color(self.label, C.white)
  W.Tooltip(self, { L["Barème des marques"],
    L["Réputation donnée par une remise de marques au PNJ d'Alterac."],
    L["Relevé tout seul la première fois que tu rends des marques."],
    L["Clic : saisir « marques / réputation » (ex. 3 / 250). Clic droit : 3 / 250."] })
end)
rp.ratio:SetScript("OnLeave", function(self) W.Color(self.label, C.gold); W.HideTooltip() end)

W.Divider(marksCard, -126)
W.Label(marksCard, L["Derniers BG"], 14, -136, "GameFontNormalSmall")
for i = 1, HISTORY_ROWS do
  local y = -154 - (i - 1) * 17
  local h = {}
  h.date = W.Font(marksCard, "GameFontDisableSmall", nil)
  h.date:SetPoint("TOPLEFT", 14, y)
  h.result = W.Font(marksCard, "GameFontHighlightSmall", C.sub)
  h.result:SetPoint("TOPLEFT", 100, y)
  h.rep = W.Font(marksCard, "GameFontHighlightSmall", C.green, "RIGHT")
  h.rep:SetPoint("TOPRIGHT", -14, y)
  rp.hist[i] = h
end
rp.histEmpty = W.Font(marksCard, "GameFontDisableSmall", nil)
rp.histEmpty:SetPoint("TOPLEFT", 14, -156)
rp.histEmpty:SetWidth(234)
rp.histEmpty:SetSpacing(2)
rp.histEmpty:SetText(L["Aucun BG enregistré pour l'instant. Lance une Vallée d'Alterac : je compte la réputation de l'entrée à la sortie."])

local repHint = Hint(repPanel)
repHint:SetText(L["Survole la réputation pour voir tes autres persos · seuil d'Exalté : 42 000"])

repPanel.Refresh = function()
  UpdatePvPControls()
  local av = P.AVData()
  local fid = P.FactionID()
  local cur, reaction, bottom, top, fname = P.GetStanding(fid)
  rp.faction:SetText(fname or (fid and P.FALLBACK_NAMES[fid]) or "Alterac")
  local marks = P.Marks()
  local marksRep, turnIns = P.MarksRep(marks)
  local col = (reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]) or { r = 0, g = 0.6, b = 0.1 }
  rp.bar:SetStatusBarColor(col.r, col.g, col.b)
  rp.ghost:SetStatusBarColor(col.r, col.g, col.b)
  if cur then
    rp.standing:SetText(P.StandingLabel(reaction))
    local exalted = (reaction or 0) >= 8
    if exalted or not (bottom and top) or top <= bottom then
      rp.bar:SetValue(1)
      rp.ghost:SetValue(1)
      rp.barText:SetText(exalted and L["Exalté"] or ns.Thousands(cur))
      rp.barSub:SetText(exalted and L["Tout est débloqué."] or "")
    else
      local span = top - bottom
      rp.bar:SetValue((cur - bottom) / span)
      rp.ghost:SetValue(min(1, (cur + marksRep - bottom) / span))
      rp.barText:SetText(format("%s / %s", ns.Thousands(cur - bottom), ns.Thousands(span)))
      if marksRep > 0 then
        rp.barSub:SetText(Paint("+" .. ns.Thousands(marksRep), "green") .. L[" en rendant tes marques"])
      else
        rp.barSub:SetText(format(L["%s avant le niveau suivant"], ns.Thousands(top - cur)))
      end
    end
  else
    rp.standing:SetText("-")
    rp.bar:SetValue(0)
    rp.ghost:SetValue(0)
    rp.barText:SetText("")
    rp.barSub:SetText(L["Réputation pas encore lisible."])
  end

  local st = P.Stats(av)
  local gain, elapsed = P.SessionGain()
  if gain then
    rp.k1:SetText(L["Ce BG · en cours "] .. ns.FormatClock(elapsed or 0))
    rp.v1:SetText(SignedRep(gain))
    W.Color(rp.v1, C.gold)
  elseif st.last then
    local l = st.last
    local res = (l.win == true and L[" · victoire"]) or (l.win == false and L[" · défaite"]) or ""
    rp.k1:SetText(L["Dernier BG"] .. res)
    rp.v1:SetText(SignedRep(l.rep))
    W.Color(rp.v1, l.rep >= 0 and C.green or C.red)
  else
    rp.k1:SetText(L["Dernier BG"])
    rp.v1:SetText("-")
    W.Color(rp.v1, C.muted)
  end
  rp.v2:SetText(st.avg and SignedRep(st.avg) or "-")
  W.Color(rp.v2, st.avg and C.white or C.muted)
  rp.v3:SetText(st.perHour and SignedRep(st.perHour) or "-")
  W.Color(rp.v3, st.perHour and C.white or C.muted)

  local bgs, leftRep = P.ToExalted(av)
  if leftRep and leftRep <= 0 then
    rp.v4:SetText(L["atteint"])
    W.Color(rp.v4, C.green)
  elseif bgs == 0 then
    rp.v4:SetText(L["rends tes marques"])
    W.Color(rp.v4, C.green)
  elseif bgs then
    rp.v4:SetText(format(L["≈ %d BG"], bgs))
    W.Color(rp.v4, C.gold)
  else
    rp.v4:SetText(leftRep and (ns.Thousands(leftRep) .. L[" rép"]) or "-")
    W.Color(rp.v4, C.muted)
  end
  rp.foot:SetText(st.count > 0 and format(L["Sur %d BG · %d victoire%s"], st.count, st.wins, st.wins > 1 and "s" or "")
    or L["La moyenne apparaît après ton premier BG."])

  rp.markIcon:SetTexture(ns.ItemIcon(P.MARK_ID))
  rp.marks:SetText(ns.Thousands(marks))
  rp.marksSub:SetText(marks > 1 and L["marques en sacs et en banque"] or L["marque en sacs et en banque"])
  rp.k5:SetText(turnIns > 0 and format(L["À rendre · %d remise%s"], turnIns, turnIns > 1 and "s" or "") or L["À rendre"])
  rp.v5:SetText(marksRep > 0 and (SignedRep(marksRep) .. L[" rép"]) or "-")
  W.Color(rp.v5, marksRep > 0 and C.green or C.muted)
  local m, r, auto = P.TurnIn()
  rp.ratio.label:SetText(format(L["Barème : %d marque%s = %d rép%s"], m, m > 1 and "s" or "", r, auto and L[" (relevé en jeu)"] or ""))

  local h = st.history
  rp.histEmpty:SetShown(#h == 0)
  for i, line in ipairs(rp.hist) do
    local e = h[i]
    if e then
      line.date:SetText(date(L["%d/%m %H:%M"], e.t))
      local res = (e.win == true and Paint(L["Victoire"], "green")) or (e.win == false and Paint(L["Défaite"], "red")) or L["Fini"]
      line.result:SetText(res .. Paint(" · " .. ns.FormatClock(e.dur or 0), "muted"))
      line.rep:SetText(SignedRep(e.rep))
      W.Color(line.rep, e.rep >= 0 and C.green or C.red)
    end
    line.date:SetShown(e ~= nil)
    line.result:SetShown(e ~= nil)
    line.rep:SetShown(e ~= nil)
  end
end
repPanel.Summary = PvPSummary

---------------------------------------------------------------------------
-- Bases
---------------------------------------------------------------------------
local basesPanel = UI.NewView("avbases")
local bz = { cols = {} }

local strip = W.Inset(basesPanel, PAD, -2, UI.W, 54)
strip:EnableMouse(true)
W.Label(strip, L["Renforts des généraux"], 12, -10, "GameFontNormalSmall")

local function Dots(x, name, rgb)
  local fs = W.Font(strip, "GameFontHighlightSmall", C.white)
  fs:SetPoint("TOPLEFT", x, -30)
  fs:SetText(name)
  local dots = { rgb = rgb }
  for i = 1, 4 do
    local d = strip:CreateTexture(nil, "ARTWORK")
    d:SetSize(10, 10)
    d:SetPoint("LEFT", fs, "RIGHT", 8 + (i - 1) * 13, 0)
    d:SetTexture("Interface\\COMMON\\Indicator-Gray")
    dots[i] = d
  end
  return dots
end
bz.vanndar = Dots(12, "Vanndar", FACTION_RGB.Alliance)
bz.drek = Dots(176, "Drek'Thar", FACTION_RGB.Horde)

local buffLabel = W.Font(strip, "GameFontNormalSmall", nil, "RIGHT")
buffLabel:SetPoint("TOPRIGHT", -12, -10)
buffLabel:SetText(L["Fin du renfort"])
bz.buff = W.Font(strip, "GameFontHighlight", C.white, "RIGHT")
bz.buff:SetPoint("TOPRIGHT", -12, -28)

strip:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Renforts des généraux"],
    L["Sur Forever, Vanndar et Drek'Thar ont un renfort par base encore debout (+60 % au total)."],
    L["Chaque fortin (Alliance) ou tour (Horde) détruit en retire un."],
    L["Le renfort se dissipe 20 min après le début de la partie."] })
end)
strip:SetScript("OnLeave", W.HideTooltip)

local function PaintDots(dots, n, on)
  for i = 1, 4 do
    local d = dots[i]
    if on and i <= n then
      d:SetVertexColor(dots.rgb[1], dots.rgb[2], dots.rgb[3])
      d:SetAlpha(1)
    else
      d:SetVertexColor(0.5, 0.5, 0.5)
      d:SetAlpha(0.35)
    end
  end
end

local NODE_ROWS, NODE_ROW_H, NODE_W = 7, 30, 234
local COLS = {
  { title = L["À défendre"], empty = L["Rien à défendre pour l'instant."] },
  { title = L["On attaque"], empty = L["Aucune prise de notre camp."] },
}

local function NodeRowTooltip(row)
  local n = row.data
  if not n then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(n.name, 1, 0.82, 0)
  local who = (n.side == "Horde") and L["la Horde"] or L["l'Alliance"]
  if n.kind == "gy" then
    GameTooltip:AddLine(L["Cimetière en cours de prise par "] .. who .. ".", 1, 1, 1, true)
  else
    GameTooltip:AddLine(L["Assaut de "] .. who .. L[" : la base explose à la fin du chrono, sauf si elle est reprise."], 1, 1, 1, true)
  end
  if n.unknown then
    GameTooltip:AddLine(L["Prise lancée avant ton arrivée : temps restant inconnu."], C.muted[1], C.muted[2], C.muted[3], true)
  end
  GameTooltip:Show()
end

for ci, def in ipairs(COLS) do
  local col = { rows = {} }
  local card = W.Inset(basesPanel, PAD + (ci - 1) * 270, -62, 258, CARD_H - 60)
  W.Label(card, def.title, 12, -10)
  col.count = W.Font(card, "GameFontNormal", nil, "RIGHT")
  col.count:SetPoint("TOPRIGHT", -12, -10)
  for i = 1, NODE_ROWS do
    local row = CreateFrame("Button", nil, card)
    row:SetSize(NODE_W, NODE_ROW_H)
    row:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -30 - (i - 1) * NODE_ROW_H)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -3)
    row.name = W.Font(row, "GameFontHighlightSmall", C.white)
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 24, -6)
    row.name:SetWidth(150)
    row.name:SetWordWrap(false)
    row.time = W.Font(row, "GameFontHighlight", C.white, "RIGHT")
    row.time:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -5)
    row.bar = W.Bar(row, NODE_W - 24, 5)
    row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", 24, -21)
    row:SetScript("OnEnter", NodeRowTooltip)
    row:SetScript("OnLeave", W.HideTooltip)
    col.rows[i] = row
  end
  col.empty = W.Font(card, "GameFontDisableSmall", nil, "CENTER")
  col.empty:SetPoint("CENTER", card, "CENTER", 0, -6)
  col.empty:SetWidth(220)
  col.empty:SetText(def.empty)
  col.more = W.Font(card, "GameFontDisableSmall", nil, "RIGHT")
  col.more:SetPoint("BOTTOMRIGHT", -12, 8)
  bz.cols[ci] = col
end

bz.hint = W.Font(basesPanel, "GameFontDisableSmall", nil)
bz.hint:SetPoint("BOTTOMLEFT", basesPanel, "BOTTOMLEFT", PAD + 2, 6)
bz.hint:SetWidth(300)
bz.hint:SetWordWrap(false)

local warnCheck = W.Check(basesPanel, L["Alerte 1 min avant une perte"])
warnCheck:SetPoint("BOTTOMLEFT", basesPanel, "BOTTOMRIGHT", -196, 1)
warnCheck:SetScript("OnClick", function(self) ns.db.settings.avWarn = self:GetChecked() and true or false end)
warnCheck:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Alerte avant la perte d'une base"], L["Message d'alerte et son quand une de nos tours, un de nos fortins ou un de nos cimetières tombe dans moins d'une minute."] })
end)
warnCheck:SetScript("OnLeave", W.HideTooltip)

local function FillNodeRow(row, n)
  row.data = n
  ns.SetPOIIcon(row.icon, n.icon)
  row.name:SetText(n.name)
  local rgb = FACTION_RGB[n.side] or C.sub
  row.bar:SetStatusBarColor(rgb[1], rgb[2], rgb[3])
  if n.remaining then
    row.time:SetText(ns.FormatClock(n.remaining))
    W.Color(row.time, (n.remaining <= 30 and not n.ours) and C.red or C.white)
    row.bar:SetValue(max(0, min(1, n.remaining / n.total)))
    row.bar:Show()
  else
    row.time:SetText(L["en cours"])
    W.Color(row.time, C.muted)
    row.bar:Hide()
  end
  row:Show()
end

basesPanel.Refresh = function()
  UpdatePvPControls()
  local active = P.IsActive()
  local van, drek = P.GeneralStacks()
  PaintDots(bz.vanndar, van, active)
  PaintDots(bz.drek, drek, active)

  local clock, buffLeft = P.MatchClock()
  if not active then
    bz.buff:SetText(L["hors BG"])
    W.Color(bz.buff, C.muted)
  elseif not clock then
    bz.buff:SetText(L["en attente du début"])
    W.Color(bz.buff, C.sub)
  elseif buffLeft > 0 then
    bz.buff:SetText(ns.FormatClock(buffLeft) .. Paint(L["  ·  partie "] .. ns.FormatClock(clock), "muted"))
    W.Color(bz.buff, C.white)
  else
    bz.buff:SetText(L["dissipé"] .. Paint(L["  ·  partie "] .. ns.FormatClock(clock), "muted"))
    W.Color(bz.buff, C.green)
  end

  local lists = { {}, {} }
  for _, n in ipairs(P.Nodes()) do tinsert(lists[n.ours and 2 or 1], n) end
  for ci, col in ipairs(bz.cols) do
    local list = lists[ci]
    for i, row in ipairs(col.rows) do
      local n = list[i]
      if n then FillNodeRow(row, n) else row.data = nil; row:Hide() end
    end
    col.count:SetText(#list > 0 and tostring(#list) or "")
    col.empty:SetShown(#list == 0)
    col.more:SetText(#list > NODE_ROWS and format("+%d", #list - NODE_ROWS) or "")
  end

  if P.preview then
    bz.hint:SetText(L["Aperçu : données fictives pendant 45 secondes."])
  elseif not active then
    bz.hint:SetText(L["Les chronos s'affichent pendant une Vallée d'Alterac."])
  elseif P.log[1] then
    bz.hint:SetText(format("%s · %s", date("%H:%M", P.log[1].t), P.log[1].text))
  else
    bz.hint:SetText(L["Prise et destruction des bases en 5 min sur Forever."])
  end
  warnCheck:SetChecked(ns.db.settings.avWarn and true or false)
end
basesPanel.Summary = PvPSummary
