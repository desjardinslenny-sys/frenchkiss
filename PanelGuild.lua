--[[
  French Kiss - PanelGuild.lua
  Section French Kiss : Calendrier (sorties raid et inscriptions), Alertes
  (membres absents depuis plusieurs jours) et Membres (en ligne, message
  du jour).
]]

local _, ns = ...
local L = ns.L
local W, UI = ns.W, ns.UI
local C, Paint = W.C, W.Paint

local floor, max, min = math.floor, math.max, math.min
local format = string.format
local tinsert = table.insert

local PAD, CARD_H = UI.PAD, UI.CARD_H
local G, Cal = ns.Guild, ns.Calendar

local function ClassName(name, class)
  local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  return cc and ("|c" .. cc.colorStr .. name .. "|r") or name
end

local function Hint(parent, text)
  local fs = W.Font(parent, "GameFontDisableSmall", nil)
  fs:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", PAD + 2, 6)
  fs:SetWidth(UI.W - 4)
  fs:SetWordWrap(false)
  if text then fs:SetText(text) end
  return fs
end

local function NotInGuild(parent)
  local fs = W.Font(parent, "GameFontHighlight", C.sub, "CENTER")
  fs:SetPoint("CENTER", parent, "CENTER", 0, 10)
  fs:SetWidth(400)
  fs:SetSpacing(3)
  fs:SetText(L["Tu n'es pas dans une guilde sur ce perso.\nConnecte un perso de French Kiss pour voir cette page."])
  fs:Hide()
  return fs
end

-- Droits du perso, en haut à droite de la section
local rights = CreateFrame("Frame", nil, UI.Main)
rights:SetSize(200, 20)
rights:SetPoint("TOPRIGHT", UI.Main, "TOPRIGHT", -14, -36)
rights.text = W.Font(rights, "GameFontDisableSmall", nil, "RIGHT")
rights.text:SetPoint("RIGHT")
UI.SectionControl("guild", rights)

local function UpdateRights()
  if not G.InGuild() then
    rights.text:SetText("")
  elseif G.CanManage() then
    rights.text:SetText(Paint(L["Officier"], "gold") .. L[" : tu gères le calendrier"])
  else
    rights.text:SetText(L["Membre : tu t'inscris aux sorties"])
  end
end

---------------------------------------------------------------------------
-- Calendrier
---------------------------------------------------------------------------
local calPanel = UI.NewView("calendar")
local cal = { rows = {}, offset = 0, roster = {}, rosterOffset = 0, selected = nil }
local LIST_ROWS, LIST_ROW_H = 7, 38
local ROSTER_ROWS = 6

local listCard = W.Inset(calPanel, PAD, -2, 200, CARD_H)
W.Label(listCard, L["Événements"], 12, -10)

local syncBtn = CreateFrame("Button", nil, listCard)
syncBtn:SetSize(20, 20)
syncBtn:SetPoint("TOPRIGHT", listCard, "TOPRIGHT", -8, -6)
syncBtn:SetNormalTexture("Interface\\Buttons\\UI-RefreshButton")
syncBtn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
syncBtn:SetScript("OnClick", function()
  Cal.Sync(true)
  print(ns.PREFIX, L["demande de synchronisation envoyée aux membres en ligne."])
end)
syncBtn:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Synchroniser"], L["Redemande tout le calendrier aux membres de la guilde en ligne qui ont l'add-on."] })
end)
syncBtn:SetScript("OnLeave", W.HideTooltip)

local function SelectEvent(id)
  cal.selected = id
  cal.rosterOffset = 0
  UI.Refresh()
end

local STATUS_ICON = {
  yes = "Interface\\RaidFrame\\ReadyCheck-Ready",
  maybe = "Interface\\RaidFrame\\ReadyCheck-Waiting",
  no = "Interface\\RaidFrame\\ReadyCheck-NotReady",
}

for i = 1, LIST_ROWS do
  local row = CreateFrame("Button", nil, listCard)
  row:SetSize(188, LIST_ROW_H)
  row:SetPoint("TOPLEFT", listCard, "TOPLEFT", 6, -30 - (i - 1) * LIST_ROW_H)
  W.Highlight(row, 0.4)
  row.sel = W.Selection(row)
  row.date = W.Font(row, "GameFontNormalSmall", nil)
  row.date:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -5)
  row.title = W.Font(row, "GameFontHighlightSmall", C.white)
  row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -20)
  row.title:SetWidth(132)
  row.title:SetWordWrap(false)
  row.status = row:CreateTexture(nil, "ARTWORK")
  row.status:SetSize(16, 16)
  row.status:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -3)
  row.count = W.Font(row, "GameFontDisableSmall", nil, "RIGHT")
  row.count:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -21)
  row:SetScript("OnClick", function(self) if self.id then SelectEvent(self.id) end end)
  cal.rows[i] = row
end

cal.listEmpty = W.Font(listCard, "GameFontDisableSmall", nil, "CENTER")
cal.listEmpty:SetPoint("CENTER", listCard, "CENTER", 0, 0)
cal.listEmpty:SetWidth(170)
cal.listEmpty:SetSpacing(2)

listCard:EnableMouseWheel(true)
listCard:SetScript("OnMouseWheel", function(_, delta)
  cal.offset = max(0, cal.offset - delta)
  UI.Refresh()
end)

-- Détail de l'événement
local detail = W.Inset(calPanel, PAD + 208, -2, 320, CARD_H)
cal.title = W.Font(detail, "GameFontNormalLarge", nil)
cal.title:SetPoint("TOPLEFT", 14, -12)
cal.title:SetWidth(220)
cal.title:SetWordWrap(false)
cal.size = W.Font(detail, "GameFontHighlight", C.white, "RIGHT")
cal.size:SetPoint("TOPRIGHT", -14, -14)
cal.when = W.Font(detail, "GameFontHighlightSmall", C.white)
cal.when:SetPoint("TOPLEFT", 14, -34)
cal.by = W.Font(detail, "GameFontDisableSmall", nil)
cal.by:SetPoint("TOPLEFT", 14, -50)
cal.desc = W.Font(detail, "GameFontHighlightSmall", C.sub)
cal.desc:SetPoint("TOPLEFT", 14, -66)
cal.desc:SetWidth(292)
cal.desc:SetHeight(26)
cal.desc:SetJustifyV("TOP")
cal.desc:SetWordWrap(true)

local detailWidgets = {}
local function D(widget) tinsert(detailWidgets, widget); return widget end

D(W.Divider(detail, -96, 14))
D(W.Label(detail, L["Ton inscription"], 14, -106, "GameFontNormalSmall"))
cal.me = D(W.Font(detail, "GameFontHighlightSmall", C.white))
cal.me:SetPoint("TOPLEFT", 14, -126)
cal.me:SetWidth(200)
cal.me:SetWordWrap(false)

-- Choix du rôle (tank, soigneur, dégâts)
cal.roleButtons = {}
for i, role in ipairs(Cal.ROLES) do
  local b = D(CreateFrame("Button", nil, detail))
  b:SetSize(22, 22)
  b:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -14 - (3 - i) * 26, -120)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  W.SetRoleIcon(b.icon, role)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b.role = role
  b:SetScript("OnClick", function(self)
    Cal.SetMyRole(self.role)
    local e = cal.selected and Cal.Get(cal.selected)
    local mine = Cal.MySignup(e)
    if e and mine then Cal.SignUp(e.id, mine.st, self.role) else UI.Refresh() end
  end)
  b:SetScript("OnEnter", function(self)
    W.Tooltip(self, { Cal.ROLE_LABEL[self.role], L["Rôle annoncé pour ce raid. Détecté d'après tes talents, tu peux le changer ici."] })
  end)
  b:SetScript("OnLeave", W.HideTooltip)
  cal.roleButtons[i] = b
end

cal.statusButtons = {}
for i, st in ipairs({ "yes", "maybe", "no" }) do
  local b = D(W.Button(detail, Cal.STATUS_LABEL[st], 92, 22))
  b:SetPoint("TOPLEFT", detail, "TOPLEFT", 14 + (i - 1) * 98, -146)
  b.st = st
  b:SetScript("OnClick", function(self)
    local e = cal.selected and Cal.Get(cal.selected)
    if not e then return end
    W.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
    local spec = Cal.MySpec()
    Cal.SignUp(e.id, self.st, spec.role)
  end)
  cal.statusButtons[i] = b
end

D(W.Divider(detail, -176, 14))
cal.comp = D(W.Font(detail, "GameFontHighlightSmall", C.white))
cal.comp:SetPoint("TOPLEFT", 14, -186)
cal.comp:SetWidth(292)
cal.comp:SetWordWrap(false)

for i = 1, ROSTER_ROWS * 2 do
  local col = (i > ROSTER_ROWS) and 1 or 0
  local r = (i - 1) % ROSTER_ROWS
  local e = D(CreateFrame("Button", nil, detail))
  e:SetSize(146, 15)
  e:SetPoint("TOPLEFT", detail, "TOPLEFT", 14 + col * 150, -204 - r * 15)
  e.icon = e:CreateTexture(nil, "ARTWORK")
  e.icon:SetSize(12, 12)
  e.icon:SetPoint("LEFT")
  e.text = W.Font(e, "GameFontHighlightSmall", C.white)
  e.text:SetPoint("LEFT", e.icon, "RIGHT", 4, 0)
  e.text:SetWidth(128)
  e.text:SetWordWrap(false)
  e:SetScript("OnEnter", function(self)
    local p = self.data
    if not p then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ClassName(p.short, p.class))
    GameTooltip:AddLine(Cal.STATUS_LABEL[p.st] or "", 1, 0.82, 0)
    GameTooltip:AddDoubleLine(L["Rôle"], Cal.ROLE_LABEL[p.role] or "-", C.sub[1], C.sub[2], C.sub[3], 1, 1, 1)
    if p.spec and p.spec ~= "" then
      GameTooltip:AddDoubleLine(L["Spé"], p.spec .. (p.pts ~= "" and (" (" .. p.pts .. ")") or ""), C.sub[1], C.sub[2], C.sub[3], 1, 1, 1)
    end
    if p.t then GameTooltip:AddLine(L["Réponse : "] .. ns.FormatAgo(p.t), C.muted[1], C.muted[2], C.muted[3]) end
    GameTooltip:Show()
  end)
  e:SetScript("OnLeave", W.HideTooltip)
  cal.roster[i] = e
end

cal.rosterEmpty = D(W.Font(detail, "GameFontDisableSmall", nil))
cal.rosterEmpty:SetPoint("TOPLEFT", 14, -206)
cal.rosterEmpty:SetText(L["Personne n'a encore répondu."])
cal.rosterMore = D(W.Font(detail, "GameFontDisableSmall", nil, "RIGHT"))
cal.rosterMore:SetPoint("BOTTOMRIGHT", -12, 8)

detail:EnableMouseWheel(true)
detail:SetScript("OnMouseWheel", function(_, delta)
  cal.rosterOffset = max(0, cal.rosterOffset - delta * 2)
  UI.Refresh()
end)

cal.detailEmpty = W.Font(detail, "GameFontHighlight", C.sub, "CENTER")
cal.detailEmpty:SetPoint("CENTER", detail, "CENTER", 0, 10)
cal.detailEmpty:SetWidth(270)
cal.detailEmpty:SetSpacing(3)

cal.notInGuild = NotInGuild(calPanel)
local calHint = Hint(calPanel, L["Inscription en jeu : chaque membre a besoin de l'add-on French Kiss"])

---------------------------------------------------------------------------
-- Éditeur d'événement (officiers)
---------------------------------------------------------------------------
local editor = CreateFrame("Frame", nil, UI.Main, "BackdropTemplate")
editor:SetSize(372, 268)
editor:SetPoint("CENTER", UI.Main, "CENTER", 0, -10)
editor:SetFrameStrata("DIALOG")
editor:EnableMouse(true)
editor:SetBackdrop(W.DIALOG_BACKDROP)
editor:Hide()
local ed = { day = 1, minutes = 21 * 60, size = 40, preset = 0 }

ed.heading = W.Font(editor, "GameFontNormal", nil, "CENTER")
ed.heading:SetPoint("TOP", 0, -18)

local function FieldLabel(text, y)
  local fs = W.Font(editor, "GameFontNormalSmall", nil, "RIGHT")
  fs:SetPoint("TOPRIGHT", editor, "TOPLEFT", 104, y)
  fs:SetText(text)
end

FieldLabel(L["Titre"], -50)
ed.title = W.Edit(editor, 186, 40)
ed.title:SetPoint("TOPLEFT", editor, "TOPLEFT", 118, -45)
ed.prev = W.Arrow(editor, -1, function()
  ed.preset = (ed.preset - 2) % #Cal.PRESETS + 1
  local p = Cal.PRESETS[ed.preset]
  ed.title:SetText(p[1])
  ed.size = p[2]
  ed.sizeRadios:Select(ed.size == 10 and 1 or ed.size == 20 and 2 or 3)
end)
ed.prev:SetPoint("LEFT", ed.title, "RIGHT", 4, 0)
ed.next = W.Arrow(editor, 1, function()
  ed.preset = ed.preset % #Cal.PRESETS + 1
  local p = Cal.PRESETS[ed.preset]
  ed.title:SetText(p[1])
  ed.size = p[2]
  ed.sizeRadios:Select(ed.size == 10 and 1 or ed.size == 20 and 2 or 3)
end)
ed.next:SetPoint("LEFT", ed.prev, "RIGHT", -2, 0)
ed.next:SetScript("OnEnter", function(self) W.Tooltip(self, { L["Raids connus"], L["Les flèches proposent les raids du jeu, avec leur taille."] }) end)
ed.next:SetScript("OnLeave", W.HideTooltip)

FieldLabel(L["Taille"], -82)
ed.sizeRadios = W.Radios(editor, { L["Raid 10"], L["Raid 20"], L["Raid 40"] }, function(i) ed.size = Cal.SIZES[i] end, 14)
ed.sizeRadios:SetPoint("TOPLEFT", editor, "TOPLEFT", 114, -80)

local function DayTime()
  local t = date("*t")
  t.day = t.day + ed.day
  t.hour, t.min, t.sec = floor(ed.minutes / 60), ed.minutes % 60, 0
  return time(t)
end

FieldLabel("Date", -112)
ed.date = W.Stepper(editor, 196, function(step)
  ed.day = max(0, min(90, ed.day + step))
  ed.date.text:SetText(Cal.FormatLong(DayTime()):match(L["^(.-) à"]) or "")
end)
ed.date:SetPoint("TOPLEFT", editor, "TOPLEFT", 112, -106)

FieldLabel(L["Heure"], -142)
ed.time = W.Stepper(editor, 110, function(step)
  ed.minutes = (ed.minutes + step * 30) % (24 * 60)
  ed.time.text:SetText(format("%02d:%02d", floor(ed.minutes / 60), ed.minutes % 60))
end)
ed.time:SetPoint("TOPLEFT", editor, "TOPLEFT", 112, -136)

FieldLabel("Note", -174)
ed.desc = W.Edit(editor, 226, 160)
ed.desc:SetPoint("TOPLEFT", editor, "TOPLEFT", 118, -169)

ed.save = W.Button(editor, L["Enregistrer"], 110, 22)
ed.save:SetPoint("BOTTOMRIGHT", editor, "BOTTOM", -4, 22)
ed.cancel = W.Button(editor, L["Annuler"], 110, 22)
ed.cancel:SetPoint("BOTTOMLEFT", editor, "BOTTOM", 4, 22)
ed.cancel:SetScript("OnClick", function() editor:Hide() end)

local function RefreshEditorTexts()
  ed.date.text:SetText(Cal.FormatLong(DayTime()):match(L["^(.-) à"]) or "")
  ed.time.text:SetText(format("%02d:%02d", floor(ed.minutes / 60), ed.minutes % 60))
  ed.sizeRadios:Select(ed.size == 10 and 1 or ed.size == 20 and 2 or 3)
end

local function OpenEditor(e)
  ed.id = e and e.id or nil
  ed.heading:SetText(e and L["Modifier l'événement"] or L["Nouvel événement"])
  if e then
    local today = date("*t")
    today.hour, today.min, today.sec = 0, 0, 0
    ed.day = max(0, floor((e.when - time(today)) / 86400))
    local t = date("*t", e.when)
    ed.minutes = t.hour * 60 + t.min
    ed.size = e.size or 40
    ed.title:SetText(e.title or "")
    ed.desc:SetText(e.desc or "")
  else
    ed.day, ed.minutes, ed.size, ed.preset = 1, 21 * 60, 40, 0
    ed.title:SetText("")
    ed.desc:SetText("")
  end
  RefreshEditorTexts()
  editor:Show()
  ed.title:SetFocus()
end

ed.save:SetScript("OnClick", function()
  local ok, res = Cal.Save({ id = ed.id, title = ed.title:GetText(), size = ed.size, when = DayTime(), desc = ed.desc:GetText() })
  if ok then
    editor:Hide()
    cal.selected = res.id
    W.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
  else
    print(ns.PREFIX, res)
  end
end)
editor:SetScript("OnHide", function() ed.title:ClearFocus(); ed.desc:ClearFocus() end)
calPanel:SetScript("OnHide", function() editor:Hide() end)

-- Boutons du pied (officiers)
local function Selected() return cal.selected and Cal.Get(cal.selected) end
local delBtn = UI.FooterButton({ "calendar" }, L["Supprimer"], 86, function()
  local e = Selected()
  if not e then return end
  if IsShiftKeyDown() then
    Cal.Delete(e.id)
    cal.selected = nil
  else
    print(ns.PREFIX, format(L["Maj + clic sur « Supprimer » pour effacer « %s »."], e.title))
  end
end)
delBtn.visibleIf = function() return G.CanManage() and Selected() ~= nil end
delBtn:SetScript("OnEnter", function(self) W.Tooltip(self, { L["Supprimer"], L["Maj + clic : supprime l'événement pour toute la guilde."] }, "ANCHOR_TOP") end)
delBtn:SetScript("OnLeave", W.HideTooltip)
local editBtn = UI.FooterButton({ "calendar" }, L["Modifier"], 80, function()
  local e = Selected()
  if e then OpenEditor(e) end
end)
editBtn.visibleIf = function() return G.CanManage() and Selected() ~= nil end
local newBtn = UI.FooterButton({ "calendar" }, L["Nouvel événement"], 128, function() OpenEditor(nil) end)
newBtn.visibleIf = function() return G.CanManage() end

local function RefreshDetail(e)
  for _, w in ipairs(detailWidgets) do w:SetShown(e ~= nil) end
  for _, fs in ipairs({ cal.title, cal.size, cal.when, cal.by, cal.desc }) do fs:SetShown(e ~= nil) end
  cal.detailEmpty:SetShown(e == nil)
  if not e then
    if #Cal.List() == 0 then
      cal.detailEmpty:SetText(G.CanManage() and L["Crée la première sortie avec « Nouvel événement »."]
        or L["Aucune sortie prévue pour l'instant.\nLes officiers créent les raids ici."])
    else
      cal.detailEmpty:SetText(L["Choisis un événement à gauche."])
    end
    return
  end
  cal.title:SetText(e.title)
  cal.size:SetText(L["Raid "] .. (e.size or 40))
  cal.when:SetText(Cal.FormatLong(e.when))
  local author = e.author and (Ambiguate and Ambiguate(e.author, "guild") or e.author) or "?"
  cal.by:SetText(L["Organisé par "] .. author)
  cal.desc:SetText(e.desc ~= "" and e.desc or "")

  local spec = Cal.MySpec()
  local mine = Cal.MySignup(e)
  local role = (mine and mine.role) or spec.role
  local myName = UnitName("player") or "?"
  local specText = spec.spec ~= "" and (spec.spec .. (spec.pts ~= "" and (" (" .. spec.pts .. ")") or "")) or L["sans spé"]
  cal.me:SetText(ClassName(myName, spec.class) .. Paint(" · " .. specText, "sub"))
  for _, b in ipairs(cal.roleButtons) do
    local on = b.role == role
    b.icon:SetDesaturated(not on)
    b:SetAlpha(on and 1 or 0.45)
  end
  local past = e.when < G.Now()
  for _, b in ipairs(cal.statusButtons) do
    if mine and mine.st == b.st then b:LockHighlight() else b:UnlockHighlight() end
    b:SetActive(not past)
  end

  local c = Cal.Counts(e)
  cal.comp:SetText(format("%s %d/%d  ·  %s %d  ·  %s %d  ·  %s %d  ·  %s",
    Paint(L["Inscrits"], "gold"), c.yes, e.size or 40,
    "|T" .. W.ROLE_TEXTURE .. ":12:12:0:0:64:64:0:19:22:41|t", c.TANK,
    "|T" .. W.ROLE_TEXTURE .. ":12:12:0:0:64:64:20:39:1:20|t", c.HEALER,
    "|T" .. W.ROLE_TEXTURE .. ":12:12:0:0:64:64:20:39:22:41|t", c.DAMAGER,
    Paint(format(L["%d peut-être"], c.maybe), "muted")))

  local roster = Cal.Roster(e)
  local maxOffset = max(0, #roster - ROSTER_ROWS * 2)
  cal.rosterOffset = min(cal.rosterOffset, maxOffset)
  for i, entry in ipairs(cal.roster) do
    local p = roster[i + cal.rosterOffset]
    entry.data = p
    if p then
      W.SetRoleIcon(entry.icon, p.role)
      entry.icon:SetDesaturated(p.st ~= "yes")
      local text = ClassName(p.short, p.class)
      if p.st == "maybe" then text = text .. Paint(" ?", "muted") end
      if p.st == "no" then text = Paint(p.short .. L[" (absent)"], "muted") end
      entry.text:SetText(text)
      entry:Show()
    else
      entry:Hide()
    end
  end
  cal.rosterEmpty:SetShown(#roster == 0)
  cal.rosterMore:SetText(maxOffset > 0 and L["molette pour voir la suite"] or "")
end

calPanel.Refresh = function()
  UpdateRights()
  local inGuild = G.InGuild()
  listCard:SetShown(inGuild)
  detail:SetShown(inGuild)
  calHint:SetShown(inGuild)
  cal.notInGuild:SetShown(not inGuild)
  if not inGuild then return end

  local list = Cal.List()
  if cal.selected and not Cal.Get(cal.selected) then cal.selected = nil end
  if not cal.selected and list[1] then cal.selected = list[1].id end
  local maxOffset = max(0, #list - LIST_ROWS)
  cal.offset = min(cal.offset, maxOffset)
  for i, row in ipairs(cal.rows) do
    local e = list[i + cal.offset]
    row.id = e and e.id
    if e then
      row.date:SetText(Cal.FormatShort(e.when))
      row.title:SetText(e.title)
      local mine = Cal.MySignup(e)
      if mine then
        row.status:SetTexture(STATUS_ICON[mine.st])
      else
        row.status:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
      end
      local c = Cal.Counts(e)
      row.count:SetText(format("%d/%d", c.yes, e.size or 40))
      row.sel:SetShown(e.id == cal.selected)
      row:SetAlpha(e.when < G.Now() and 0.55 or 1)
      row:Show()
    else
      row:Hide()
    end
  end
  cal.listEmpty:SetShown(#list == 0)
  cal.listEmpty:SetText(L["Aucun événement à venir."])
  RefreshDetail(Selected())
end

calPanel.Summary = function()
  if not G.InGuild() then return L["Pas de guilde"] end
  local n, todo = #Cal.List(), Cal.Unanswered()
  if n == 0 then return L["Aucune sortie prévue"] end
  local s = format(L["%d sortie%s prévue%s"], n, n > 1 and "s" or "", n > 1 and "s" or "")
  if todo > 0 then s = s .. " · " .. Paint(format(L["%d sans réponse"], todo), "gold") end
  return s
end

---------------------------------------------------------------------------
-- Alertes
---------------------------------------------------------------------------
local alertPanel = UI.NewView("alerts")
local al = { rows = {}, offset = 0 }
local ALERT_ROWS, ALERT_ROW_H = 7, 34

local top = W.Inset(alertPanel, PAD, -2, UI.W, 50)
W.Label(top, L["Seuil d'inactivité"], 12, -9, "GameFontNormalSmall")
al.stepper = W.Stepper(top, 130, function(step) G.SetThreshold(G.Threshold() + step) end)
al.stepper:SetPoint("TOPLEFT", top, "TOPLEFT", 6, -21)

al.chat = W.Check(top, L["Prévenir dans le chat à la connexion"])
al.chat:SetPoint("TOPLEFT", top, "TOPLEFT", 160, -21)
al.chat:SetScript("OnClick", function(self) ns.db.settings.inactiveChat = self:GetChecked() and true or false end)
al.chat:SetScript("OnEnter", function(self)
  W.Tooltip(self, { L["Prévenir dans le chat"], L["À la connexion d'un officier, un message liste les membres qui viennent de passer le seuil."] })
end)
al.chat:SetScript("OnLeave", W.HideTooltip)

al.count = W.Font(top, "GameFontHighlight", C.white, "RIGHT")
al.count:SetPoint("TOPRIGHT", -12, -26)

local alertList = W.Inset(alertPanel, PAD, -58, UI.W, CARD_H - 56)

for i = 1, ALERT_ROWS do
  local row = CreateFrame("Frame", nil, alertList)
  row:SetSize(UI.W - 12, ALERT_ROW_H)
  row:SetPoint("TOPLEFT", alertList, "TOPLEFT", 6, -6 - (i - 1) * ALERT_ROW_H)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.text = W.Font(row, "GameFontHighlightSmall", C.white)
  row.text:SetPoint("TOPLEFT", row, "TOPLEFT", 32, -4)
  row.text:SetWidth(360)
  row.text:SetWordWrap(false)
  row.sub = W.Font(row, "GameFontDisableSmall", nil)
  row.sub:SetPoint("TOPLEFT", row, "TOPLEFT", 32, -19)
  row.sub:SetWidth(380)
  row.sub:SetWordWrap(false)
  row.new = W.Font(row, "GameFontNormalSmall", nil, "RIGHT")
  row.new:SetPoint("RIGHT", row, "RIGHT", -52, 0)
  row.seen = W.Button(row, L["Vu"], 42, 20)
  row.seen:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  row.seen:SetScript("OnClick", function(self) G.MarkSeen(self:GetParent().name) end)
  al.rows[i] = row
end

al.empty = W.Font(alertList, "GameFontHighlight", C.sub, "CENTER")
al.empty:SetPoint("CENTER", alertList, "CENTER", 0, 0)
al.empty:SetWidth(400)
al.empty:SetSpacing(3)

alertPanel:EnableMouseWheel(true)
alertPanel:SetScript("OnMouseWheel", function(_, delta)
  al.offset = max(0, al.offset - delta)
  UI.Refresh()
end)

al.notInGuild = NotInGuild(alertPanel)
local alertHint = Hint(alertPanel, L["D'après la dernière connexion de chaque membre (liste de guilde relue toutes les 5 min)"])

local seenAll = UI.FooterButton({ "alerts" }, L["Tout marquer vu"], 124, function() G.MarkSeen(nil) end)
seenAll.visibleIf = function() return G.AlertCount() > 0 end

local function DaysText(d)
  d = floor(d)
  return d > 1 and format(L["%d jours"], d) or format(L["%d jour"], d)
end

alertPanel.Refresh = function()
  UpdateRights()
  local inGuild = G.InGuild()
  top:SetShown(inGuild)
  alertList:SetShown(inGuild)
  alertHint:SetShown(inGuild)
  al.notInGuild:SetShown(not inGuild)
  if not inGuild then return end

  local limit = G.Threshold()
  al.stepper.text:SetText(DaysText(limit))
  al.chat:SetChecked(ns.db.settings.inactiveChat and true or false)
  local unseen = G.AlertCount()
  al.count:SetText(unseen > 0 and Paint(format(L["%d nouvelle%s alerte%s"], unseen, unseen > 1 and "s" or "", unseen > 1 and "s" or ""), "gold") or "")

  local list = G.Alerts()
  local maxOffset = max(0, #list - ALERT_ROWS)
  al.offset = min(al.offset, maxOffset)
  for i, row in ipairs(al.rows) do
    local a = list[i + al.offset]
    row.name = a and a.name
    if a then
      if a.back then
        row.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        row.text:SetText(ClassName(a.short, a.class) .. Paint(L[" est de retour"], "sub"))
        row.sub:SetText(format(L["Revenu le %s · %s"], date(L["%d/%m à %H:%M"], a.back), a.rank))
        row.new:SetText("")
        row.seen:Hide()
      else
        row.icon:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
        row.text:SetText(ClassName(a.short, a.class) .. L[" : sans connexion depuis "] .. Paint(DaysText(a.days), "gold"))
        row.sub:SetText(format(L["%s · niveau %d · alerte du %s"], a.rank ~= "" and a.rank or L["Membre"], a.level, date("%d/%m", a.first or 0)))
        row.new:SetText(a.seen and "" or L["Nouveau"])
        row.seen:SetShown(not a.seen)
      end
      row:Show()
    else
      row:Hide()
    end
  end
  al.empty:SetShown(#list == 0)
  if not G.rosterReady then
    al.empty:SetText(L["Lecture de la liste de guilde..."])
  else
    al.empty:SetText(format(L["Personne n'est absent depuis plus de %s."], DaysText(limit)))
  end
end

alertPanel.Summary = function()
  if not G.InGuild() then return L["Pas de guilde"] end
  local n = 0
  for _, a in ipairs(G.Alerts()) do if not a.back then n = n + 1 end end
  if n == 0 then return L["Aucun membre absent"] end
  return format(L["%d membre%s absent%s depuis plus de %s"], n, n > 1 and "s" or "", n > 1 and "s" or "", DaysText(G.Threshold()))
end

---------------------------------------------------------------------------
-- Membres
---------------------------------------------------------------------------
local memberPanel = UI.NewView("members")
local mb = { rows = {}, offset = 0 }
local MEMBER_ROWS, MEMBER_ROW_H = 13, 20

local mLeft = W.Inset(memberPanel, PAD, -2, 216, CARD_H)
local mLogo = mLeft:CreateTexture(nil, "ARTWORK")
mLogo:SetSize(52, 52)
mLogo:SetPoint("TOPLEFT", 8, -8)
mLogo:SetTexture(ns.LOGO)
mb.name = W.Font(mLeft, "GameFontNormalLarge", nil)
mb.name:SetPoint("TOPLEFT", mLogo, "TOPRIGHT", 6, -8)
mb.name:SetWidth(140)
mb.name:SetWordWrap(false)
mb.sub = W.Font(mLeft, "GameFontHighlightSmall", C.sub)
mb.sub:SetPoint("TOPLEFT", mb.name, "BOTTOMLEFT", 0, -4)
mb.rank = W.Font(mLeft, "GameFontDisableSmall", nil)
mb.rank:SetPoint("TOPLEFT", 14, -70)
W.Divider(mLeft, -88)
W.Label(mLeft, L["Message du jour"], 14, -98, "GameFontNormalSmall")
mb.motd = W.Font(mLeft, "GameFontHighlightSmall", C.white)
mb.motd:SetPoint("TOPLEFT", 14, -116)
mb.motd:SetWidth(188)
mb.motd:SetHeight(180)
mb.motd:SetJustifyV("TOP")
mb.motd:SetSpacing(2)
mb.motd:SetWordWrap(true)

local mRight = W.Inset(memberPanel, PAD + 228, -2, 300, CARD_H)
local G_COL = { level = 166, zone = 178 }
local function GuildHeader(text, x, rightAligned)
  local fs = W.Font(mRight, "GameFontNormalSmall", nil, rightAligned and "RIGHT" or "LEFT")
  if rightAligned then
    fs:SetPoint("TOPRIGHT", mRight, "TOPLEFT", 8 + x, -10)
  else
    fs:SetPoint("TOPLEFT", mRight, "TOPLEFT", 8 + x, -10)
  end
  fs:SetText(text)
end
GuildHeader(L["En ligne"], 6)
GuildHeader(L["Niv."], G_COL.level, true)
GuildHeader("Zone", G_COL.zone)

for i = 1, MEMBER_ROWS do
  local row = CreateFrame("Button", nil, mRight)
  row:SetSize(284, MEMBER_ROW_H)
  row:SetPoint("TOPLEFT", mRight, "TOPLEFT", 8, -26 - (i - 1) * MEMBER_ROW_H)
  W.Highlight(row, 0.35)
  row.name = W.Font(row, "GameFontHighlightSmall", C.white)
  row.name:SetPoint("LEFT", row, "LEFT", 6, 0)
  row.name:SetWidth(122)
  row.name:SetWordWrap(false)
  row.level = W.Font(row, "GameFontHighlightSmall", C.sub, "RIGHT")
  row.level:SetPoint("RIGHT", row, "LEFT", G_COL.level, 0)
  row.zone = W.Font(row, "GameFontDisableSmall", nil)
  row.zone:SetPoint("LEFT", row, "LEFT", G_COL.zone, 0)
  row.zone:SetWidth(102)
  row.zone:SetWordWrap(false)
  row:SetScript("OnEnter", function(self)
    local m = self.data
    if not m then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ClassName(m.short, m.class))
    if m.rank ~= "" then GameTooltip:AddLine(m.rank, 1, 0.82, 0) end
    GameTooltip:AddDoubleLine(L["Niveau"], tostring(m.level), C.sub[1], C.sub[2], C.sub[3], 1, 1, 1)
    if m.zone ~= "" then GameTooltip:AddDoubleLine("Zone", m.zone, C.sub[1], C.sub[2], C.sub[3], 1, 1, 1) end
    if m.status == 1 then GameTooltip:AddLine(L["Absent"], C.amber[1], C.amber[2], C.amber[3]) end
    if m.status == 2 then GameTooltip:AddLine(L["Ne pas déranger"], C.red[1], C.red[2], C.red[3]) end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", W.HideTooltip)
  mb.rows[i] = row
end
mb.scrollInfo = W.Font(mRight, "GameFontDisableSmall", nil, "RIGHT")
mb.scrollInfo:SetPoint("BOTTOMRIGHT", mRight, "BOTTOMRIGHT", -12, 10)

memberPanel:EnableMouseWheel(true)
memberPanel:SetScript("OnMouseWheel", function(_, delta)
  mb.offset = max(0, mb.offset - delta * 3)
  UI.Refresh()
end)

mb.notInGuild = NotInGuild(memberPanel)
UI.FooterButton({ "members", "alerts" }, L["Actualiser"], 96, function() G.Request(true) end)

memberPanel.Refresh = function()
  UpdateRights()
  local info = G.Info()
  mLeft:SetShown(info ~= nil)
  mRight:SetShown(info ~= nil)
  mb.notInGuild:SetShown(info == nil)
  if not info then return end
  mb.name:SetText(info.name)
  mb.sub:SetText(info.total > 0 and format(L["%d en ligne · %d membres"], info.online, info.total) or L["chargement..."])
  mb.rank:SetText(info.myRank and (L["Ton rang : "] .. info.myRank) or "")
  if info.motd ~= "" then
    mb.motd:SetText(info.motd)
    W.Color(mb.motd, C.white)
  else
    mb.motd:SetText(L["Pas de message du jour."])
    W.Color(mb.motd, C.muted)
  end
  local list = info.members
  local maxOffset = max(0, #list - MEMBER_ROWS)
  mb.offset = min(mb.offset, maxOffset)
  for i, row in ipairs(mb.rows) do
    local m = list[i + mb.offset]
    row.data = m
    if m then
      local name = ClassName(m.short, m.class)
      if m.status == 1 then name = name .. Paint(L[" absent"], "muted") end
      row.name:SetText(name)
      row.level:SetText(m.level > 0 and tostring(m.level) or "")
      row.zone:SetText(m.zone)
      row:Show()
    else
      row:Hide()
    end
  end
  mb.scrollInfo:SetText(maxOffset > 0 and L["molette pour défiler"] or "")
end

memberPanel.Summary = function()
  local info = G.Info()
  if not info then return L["Pas de guilde"] end
  return format(L["%s : %s en ligne"], info.name, Paint(tostring(info.online), "gold"))
end
