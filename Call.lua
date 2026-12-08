--[[
  French Kiss - Call.lua
  Fenêtre « appel entrant », sonnerie et file d'appels.
  Un appel sonne pour n'importe quel perso du compte dont la recharge est
  terminée, quel que soit le perso connecté.
]]

local ADDON_NAME, ns = ...
local L = ns.L

local floor, sin = math.floor, math.sin
local format = string.format
local tinsert, tremove = table.insert, table.remove

local SOUND_FILE = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Sounds\\sonnerie.ogg"
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local AVATAR = 40

---------------------------------------------------------------------------
-- Sonnerie
---------------------------------------------------------------------------
local soundHandle

function ns.PlayRingSound()
  local s = ns.db.settings.sound
  local willPlay, handle
  if s == "ready" and SOUNDKIT and SOUNDKIT.READY_CHECK then
    willPlay, handle = PlaySound(SOUNDKIT.READY_CHECK, "Master")
  elseif s == "alerte" and SOUNDKIT and SOUNDKIT.RAID_WARNING then
    willPlay, handle = PlaySound(SOUNDKIT.RAID_WARNING, "Master")
  else
    willPlay, handle = PlaySoundFile(SOUND_FILE, "Master")
  end
  if willPlay then soundHandle = handle end
end

local function StopRingSound()
  if soundHandle then
    StopSound(soundHandle, 150)
    soundHandle = nil
  end
end

---------------------------------------------------------------------------
-- Fenêtre
---------------------------------------------------------------------------
local Call = CreateFrame("Frame", "FrenchKissCallFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
Call:SetSize(336, 128)
Call:SetFrameStrata("DIALOG")
Call:SetClampedToScreen(true)
Call:SetMovable(true)
Call:EnableMouse(true)
Call:RegisterForDrag("LeftButton")
Call:Hide()
if Call.SetBackdrop then
  Call:SetBackdrop(ns.W.DIALOG_BACKDROP) -- boîte de dialogue du jeu
end

-- Avatar rond : l'icône déborde un peu du masque pour cacher sa bordure
local avatar = Call:CreateTexture(nil, "ARTWORK")
avatar:SetSize(AVATAR + 6, AVATAR + 6)
avatar:SetPoint("TOPLEFT", Call, "TOPLEFT", 19, -19)
local avatarMask = Call:CreateMaskTexture()
avatarMask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
avatarMask:SetSize(AVATAR, AVATAR)
avatarMask:SetPoint("CENTER", avatar, "CENTER")
avatar:AddMaskTexture(avatarMask)

-- Deux ondes qui s'élargissent autour de l'avatar pendant que ça sonne
local ripples = {}
for i = 1, 2 do
  local r = Call:CreateTexture(nil, "BACKGROUND", nil, 2)
  r:SetPoint("CENTER", avatar, "CENTER")
  r:SetSize(AVATAR, AVATAR)
  r:SetColorTexture(1, 0.82, 0, 1)
  local m = Call:CreateMaskTexture()
  m:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  m:SetAllPoints(r)
  r:AddMaskTexture(m)
  r:SetAlpha(0)
  ripples[i] = r
end

local kicker = Call:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
kicker:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 11, -1)
kicker:SetJustifyH("LEFT")

local title = Call:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -4)
title:SetPoint("RIGHT", Call, "RIGHT", -20, 0)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

local sub = Call:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
sub:SetPoint("RIGHT", Call, "RIGHT", -20, 0)
sub:SetJustifyH("LEFT")
sub:SetWordWrap(false)
sub:SetTextColor(0.85, 0.85, 0.85)

local function MakeButton(text)
  local btn = ns.W.Button(Call, text, 132, 22) -- bouton rouge du jeu
  btn.label = btn:GetFontString()
  return btn
end

local laterBtn = MakeButton(L["Plus tard"])
laterBtn:SetPoint("BOTTOMLEFT", Call, "BOTTOMLEFT", 20, 18)
local answerBtn = MakeButton(L["Décrocher"])
answerBtn:SetPoint("BOTTOMRIGHT", Call, "BOTTOMRIGHT", -20, 18)

local function ApplyPoint(dy)
  dy = dy or 0
  Call:ClearAllPoints()
  local p = ns.db and ns.db.settings.callPoint
  if p then
    Call:SetPoint(p[1], UIParent, p[2], p[3], p[4] + dy)
  else
    Call:SetPoint("TOP", UIParent, "TOP", 0, -150 + dy)
  end
end

local function EaseOut(t)
  return 1 - (1 - t) ^ 3
end

-- Entrée douce (fondu + glissement), sortie plus rapide
local function Animate(mode, onDone)
  Call.anim = { mode = mode, t = 0, dur = (mode == "in") and 0.24 or 0.16, onDone = onDone }
end

local function SetAvatarRotation(rad)
  if avatar.SetRotation then avatar:SetRotation(rad) end
end

Call:SetScript("OnDragStart", function(self)
  if self.anim then
    if self.anim.mode == "out" then return end
    self.anim = nil
    self:SetAlpha(1)
  end
  self:StartMoving()
end)

Call:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  self:SetUserPlaced(false) -- c'est l'add-on qui retient la position
  local p, _, rp, x, y = self:GetPoint(1)
  ns.db.settings.callPoint = { p, rp, x, y }
end)

local MissCall -- déclarée plus bas

Call:SetScript("OnUpdate", function(self, elapsed)
  local a = self.anim
  if a then
    a.t = math.min(a.t + elapsed / a.dur, 1)
    local e = EaseOut(a.t)
    if a.mode == "in" then
      self:SetAlpha(e)
      ApplyPoint(14 * (1 - e))
    else
      self:SetAlpha(1 - e)
      ApplyPoint(8 * e)
    end
    if a.t >= 1 then
      self.anim = nil
      if a.mode == "out" then
        self:Hide()
        ApplyPoint(0)
      end
      if a.onDone then a.onDone() end
    end
  end

  if not self.ringing then return end
  local now = GetTime()

  self.rippleClock = self.rippleClock + elapsed
  for i, r in ipairs(ripples) do
    local t = (self.rippleClock / 1.6 + (i - 1) * 0.5) % 1
    local size = AVATAR + 28 * EaseOut(t)
    r:SetSize(size, size)
    r:SetAlpha(0.32 * (1 - t))
  end

  -- « vibreur » : l'icône tremble un instant à chaque sonnerie
  local w = now - self.lastRing
  if w < 0.45 then
    SetAvatarRotation(sin(w * 45) * 0.14 * (1 - w / 0.45))
  else
    SetAvatarRotation(0)
  end

  local secs = floor(now - self.startedAt)
  if secs ~= self.shownSecs then
    self.shownSecs = secs
    kicker:SetText(format(L["APPEL ENTRANT · %d:%02d"], floor(secs / 60), secs % 60))
  end

  if now >= self.nextRing then
    if self.rings >= ns.db.settings.rings then
      MissCall()
    else
      self.rings = self.rings + 1
      self.lastRing = now
      self.nextRing = now + ns.db.settings.interval
      ns.PlayRingSound()
    end
  end
end)

---------------------------------------------------------------------------
-- File d'appels
---------------------------------------------------------------------------
local queue, queued, current = {}, {}, nil
local ShowNext -- déclarée plus bas

local function ItemID(item)
  return item.char .. ":" .. item.cd
end

local function GetEntry(item)
  local c = ns.db.chars[item.char]
  return c and c.cds and c.cds[item.cd]
end

local function IsDue(item)
  local e = GetEntry(item)
  if not e or not e.endsAt or e.endsAt == 0 or e.alerted then return false end
  local t = time()
  return e.endsAt <= t and (not e.snoozeUntil or e.snoozeUntil <= t)
end

local function SubText(item)
  local who = (item.char == ns.charKey) and L["ce perso"] or ns.ColoredName(item.char)
  if item.test then return L["Appel de test · "] .. who end
  local parts = {}
  local e = GetEntry(item)
  local late = e and (time() - e.endsAt) or 0
  tinsert(parts, (late >= 60) and (L["Prêt depuis "] .. ns.FormatDuration(late)) or L["Prêt"])
  tinsert(parts, who)
  local c = ns.db.chars[item.char]
  local m = c and c.mats and c.mats[item.cd]
  if m then
    tinsert(parts, (m.possible > 0) and format(L["mats ×%d"], m.possible) or L["|cfff27373sans mats|r"])
  end
  return table.concat(parts, " · ")
end

local function ShowCall(item)
  current = item
  local def = ns.TRACKED[item.cd]

  avatar:SetTexture(ns.CooldownIcon(item.cd))
  SetAvatarRotation(0)
  title:SetText(def.name)
  sub:SetText(SubText(item))
  kicker:SetTextColor(0.55, 0.60, 0.66)
  kicker:SetText(L["APPEL ENTRANT · 0:00"])
  answerBtn.label:SetText(L["Décrocher"])

  local now = GetTime()
  Call.ringing = true
  Call.rings = 0
  Call.startedAt = now
  Call.nextRing = now -- première sonnerie tout de suite
  Call.lastRing = now
  Call.rippleClock = 0
  Call.shownSecs = 0

  Call:SetAlpha(0)
  ApplyPoint(14)
  Call:Show()
  Animate("in")

  if FlashClientIcon then FlashClientIcon() end -- fait clignoter WoW dans la barre des tâches
  local who = (item.char == ns.charKey) and L["sur ce perso"] or (L["sur "] .. ns.ColoredName(item.char))
  print(ns.PREFIX, format(L["Allô ? %s disponible %s."], def.name, who))
end

local function EndCall()
  Call.ringing = false
  StopRingSound()
  SetAvatarRotation(0)
  Animate("out", function()
    current = nil
    ShowNext()
  end)
end

-- Vrai quand il n'y a pas d'appel à traiter (ou qu'il est en train de se fermer)
local function NothingToAnswer()
  return not current or (Call.anim ~= nil and Call.anim.mode == "out")
end

local function Answer()
  if NothingToAnswer() then return end
  local item = current
  if not item.test then
    local e = GetEntry(item)
    if e then
      e.alerted = true
      e.snoozeUntil = nil
    end
    queued[ItemID(item)] = nil
    ns.Fire("DATA_CHANGED")
  end
  EndCall()
end

local function Snooze()
  if NothingToAnswer() then return end
  local item = current
  local mins = ns.db.settings.snooze
  if not item.test then
    local e = GetEntry(item)
    if e then
      e.alerted = false
      e.snoozeUntil = time() + mins * 60
    end
    queued[ItemID(item)] = nil
  end
  print(ns.PREFIX, format(L["D'accord, je te rappelle dans %d min."], mins))
  EndCall()
end

MissCall = function()
  Call.ringing = false
  StopRingSound()
  SetAvatarRotation(0)
  for _, r in ipairs(ripples) do r:SetAlpha(0) end
  kicker:SetText(L["APPEL MANQUÉ"])
  kicker:SetTextColor(0.95, 0.45, 0.45)
  answerBtn.label:SetText("OK")
end

answerBtn:SetScript("OnClick", Answer)
laterBtn:SetScript("OnClick", Snooze)

ShowNext = function()
  if current then return end
  if ns.db.settings.holdInCombat and InCombatLockdown() then return end
  while #queue > 0 do
    local item = tremove(queue, 1)
    if item.test or IsDue(item) then
      ShowCall(item)
      return
    end
    queued[ItemID(item)] = nil
  end
end

function ns.CheckAlerts()
  if not ns.db then return end
  for ck, c in pairs(ns.db.chars) do
    if ck == ns.charKey or ns.db.settings.alts then
      for key in pairs(c.cds or {}) do
        local item = { char = ck, cd = key }
        local id = ItemID(item)
        if ns.TRACKED[key] and not queued[id] and IsDue(item) then
          queued[id] = true
          tinsert(queue, item)
        end
      end
    end
  end
  ShowNext()
end

function ns.TestCall()
  tinsert(queue, 1, { char = ns.charKey, cd = "arcanite", test = true })
  ShowNext()
end

ns.Listen("READY", function()
  ApplyPoint(0)
  ns.OnEvent("PLAYER_REGEN_ENABLED", function()
    C_Timer.After(1.5, ShowNext) -- on laisse souffler après le combat
  end)
  C_Timer.After(6, ns.CheckAlerts)
  C_Timer.NewTicker(10, ns.CheckAlerts)
end)
