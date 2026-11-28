-- OmaMap 0.4 (DECISIONS 2026-11-28, "final spec" + "clock palette 1" + "compatibility choices").
-- Blizzard's achievement wood with silver edging (upscaled 4x, the grain put back), silver filigree on all four corners,
-- a silver diamond N inlaid in the top rail, and the bottom rail's centre dropping into an apron that holds a flip clock
-- behind glass (12-hour, no AM/PM, verdigris by day, amber by night) and the subzone inlaid in silver under it.
-- Square map. The game's mail icon stays. Coordinates, day/night sun, the top zone bar, tracking, calendar, the game
-- clock and the "7" menu are faded.
--
-- What it changes in the game, and why that is all (the Forever controller-lockup rule, Improved Forever, issue 40):
--   * Minimap:SetMaskTexture(square): the one property set on a game frame. Never in combat; put back after the game
--     resets it (UpdateMinimapConfig).
--   * Game pieces are held at alpha 0 by Alpha animations of OUR frame aimed at them, never SetAlpha/Hide on them.
--   * Stray add-on minimap buttons (other add-ons' frames, never the game's) are hidden and logged (Bowgull: "Hide it
--     automatically").
-- Our frames are created bare and then parented (Forever's gamepad UI watches CreateFrame), unnamed, and take no clicks.
-- It stands down (no mask, no fades, no art) if another add-on is reshaping the minimap: Leatrix Plus "Enhance minimap",
-- or BetterBlizzFrames' classic minimap / minimap tweaks / hide minimap / dark mode.
local M = { masked = false, fades = {}, hidden = {}, version = '0.4.0' }
OmaMap = M

local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local function secret(v) return issecretvalue and issecretvalue(v) end
local ART = 'Interface\\AddOns\\OmaMap\\art\\'
local FRIZ = 'Fonts\\FRIZQT__.TTF'

-- ---- the art's own measurements (art/layout.json, from the mockup's export: 556 art pixels = the map's width)
local MAPW = 556
local BASE = { w = 731, h = 829, x = -77, y = -73, tex = 1024 }
local CARD = { cw = 52, ch = 80, cx = 3, cy = 2, tw = 1024, th = 256, colonX = 572, colonW = 16, colonH = 40 }
local WIN = { x = 154, y = 566, w = 248, h = 92, pad = 14, slots = { 14, 65, 116, 139, 190 } }
local COVER = { w = 258, h = 102, tw = 512, th = 256, rowy = 128, x = 149, y = 561 }
local NAME = { cy = 684, size = 32, maxw = 285 }
local APRON_BOTTOM = 718
M.layout = { base = BASE, win = WIN, cover = COVER, name = NAME, apronBottom = APRON_BOTTOM }

-- wood (+1) and everything in the apron (+2); Polestar's lines sit at +3, pins at +5 and up, so they all draw over us
local wood = bare('Frame', Minimap); wood:EnableMouse(false); M.frame = wood
local face = bare('Frame', Minimap); face:EnableMouse(false); M.face = face

local base = wood:CreateTexture(nil, 'ARTWORK')
base:SetTexture(ART .. 'base'); base:SetTexCoord(0, BASE.w / BASE.tex, 0, BASE.h / BASE.tex)
M.base = base

-- the clock: four card slots and a colon, then the glass and bezel over them
local cards = {}
for i = 1, 4 do local t = face:CreateTexture(nil, 'ARTWORK'); t:SetTexture(ART .. 'cards'); cards[i] = t end
local colon = face:CreateTexture(nil, 'ARTWORK'); colon:SetTexture(ART .. 'cards')
local cover = face:CreateTexture(nil, 'OVERLAY', nil, 1); cover:SetTexture(ART .. 'cover')
M.cards, M.colon, M.cover = cards, colon, cover

-- the name, inlaid in silver: a faint warm lip below-right, the silver letters with their cut shadow above-left
local lip = face:CreateFontString(nil, 'OVERLAY', nil, 2)
local name = face:CreateFontString(nil, 'OVERLAY', nil, 3)
for _, fs in ipairs({ lip, name }) do fs:SetWordWrap(false); fs:SetJustifyH('CENTER') end
lip:SetTextColor(1, 0.925, 0.784, 0.18)
name:SetTextColor(0.80, 0.79, 0.73); name:SetShadowColor(0.016, 0.008, 0.004, 0.85); name:SetShadowOffset(-1, 1)
M.name, M.lip = name, lip

local scale = 0
local function px(v) return v * scale end
local function setFont(size)
  for _, fs in ipairs({ lip, name }) do if not fs:SetFont(FRIZ, size, '') then fs:SetFontObject('GameFontNormal') end end
end

function M.place()
  local w = Minimap:GetWidth()
  if not w or secret(w) or w <= 0 then return end
  scale = w / MAPW
  local lvl = Minimap:GetFrameLevel() or 3
  wood:ClearAllPoints(); wood:SetAllPoints(Minimap); wood:SetFrameLevel(lvl + 1)
  face:ClearAllPoints(); face:SetAllPoints(Minimap); face:SetFrameLevel(lvl + 2)
  base:ClearAllPoints(); base:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(BASE.x), -px(BASE.y)); base:SetSize(px(BASE.w), px(BASE.h))
  for i, t in ipairs(cards) do
    local slot = WIN.slots[i < 3 and i or i + 1]
    t:ClearAllPoints(); t:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(WIN.x + slot - CARD.cx), -px(WIN.y + WIN.pad - CARD.cy))
    t:SetSize(px(CARD.cw), px(CARD.ch))
  end
  colon:ClearAllPoints(); colon:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(WIN.x + WIN.slots[3]), -px(WIN.y + WIN.h / 2 - CARD.colonH / 2))
  colon:SetSize(px(CARD.colonW), px(CARD.colonH))
  cover:ClearAllPoints(); cover:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(COVER.x), -px(COVER.y)); cover:SetSize(px(COVER.w), px(COVER.h))
  name:ClearAllPoints(); name:SetPoint('CENTER', Minimap, 'TOPLEFT', px(MAPW / 2), -px(NAME.cy))
  lip:ClearAllPoints(); lip:SetPoint('CENTER', name, 'CENTER', 1, -1)
  M.clock(true); M.zoneText()
  M.publish()
end

-- the apron's lowest point, in UIParent units from the screen top (OmaPad puts its meters under it)
function M.publish()
  local top = Minimap:GetTop()
  local h = UIParent and UIParent:GetTop()
  if not top or not h or secret(top) or secret(h) then return end
  local es = Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
  M.bottom = h - top * es + px(APRON_BOTTOM) * es
end

-- ---- clock: local time, 12-hour, no AM/PM, changes at once on the minute
local BLANK = 10
local function cardCoords(t, digit, night)
  local row = night and 1 or 0
  t:SetTexCoord(digit * CARD.cw / CARD.tw, (digit + 1) * CARD.cw / CARD.tw, row * CARD.ch / CARD.th, (row + 1) * CARD.ch / CARD.th)
end
function M.isNight()
  local ok, day = pcall(function() return C_DateAndTime and C_DateAndTime.IsDayTime and C_DateAndTime.IsDayTime() end)
  if not ok or day == nil or secret(day) then local h = tonumber(date('%H')); return h < 7 or h >= 19 end
  return not day
end
function M.digits(h24, mins)
  local h = h24 % 12; if h == 0 then h = 12 end
  return h >= 10 and 1 or BLANK, h % 10, math.floor(mins / 10), mins % 10
end
local shown
function M.clock(force)
  local t = date('*t')
  local night = M.night
  local key = t.hour * 60 + t.min + (night and 10000 or 0)
  if key == shown and not force then return end
  shown = key
  local d = { M.digits(t.hour, t.min) }
  for i = 1, 4 do cardCoords(cards[i], d[i], night) end
  local row = night and 1 or 0
  colon:SetTexCoord(CARD.colonX / CARD.tw, (CARD.colonX + CARD.colonW) / CARD.tw, row * CARD.ch / CARD.th, (row * CARD.ch + CARD.colonH) / CARD.th)
  cover:SetTexCoord(0, COVER.w / COVER.tw, row * COVER.rowy / COVER.th, (row * COVER.rowy + COVER.h) / COVER.th)
  M.time = d
end
function M.dayNight(isDay)
  if isDay == nil or secret(isDay) then M.night = M.isNight() else M.night = not isDay end
  M.clock(true)
end

-- ---- the name: the subzone, else the zone; shrinks a little if long, then trims
function M.zoneText()
  local text = GetMinimapZoneText and GetMinimapZoneText() or ''
  if secret(text) or scale == 0 then return end
  local size = px(NAME.size)
  setFont(size); name:SetWidth(0); lip:SetWidth(0); name:SetText(text); lip:SetText(text)
  local maxw = px(NAME.maxw)
  local tries = 0
  while name:GetStringWidth() > maxw and tries < 5 do
    size = size * 0.95; setFont(size); tries = tries + 1
  end
  name:SetWidth(maxw); lip:SetWidth(maxw)
  M.zone, M.nameSize = text, size
end

-- ---- the square shape
function M.shape()
  if M.down then return end
  if InCombatLockdown() then M.pending = true; return end
  M.pending = false
  Minimap:SetMaskTexture('Interface\\BUTTONS\\WHITE8X8')
  M.masked = true
end
if not rawget(_G, 'GetMinimapShape') then function GetMinimapShape() return 'SQUARE' end end

-- ---- game pieces faded (the mail icon stays)
local function targets()
  local c = rawget(_G, 'MinimapCluster') or {}
  local container = c.MinimapContainer or {}
  local list = {}
  for _, r in pairs({ rawget(_G, 'MinimapCompassTexture') or false, c.DielFrame or false, container.PlayerCoords or false,
    c.ZoneTextButton or false, c.Tracking or false, rawget(_G, 'GameTimeFrame') or false, rawget(_G, 'TimeManagerClockButton') or false,
    c.Clock or false, rawget(_G, 'AddonCompartmentFrame') or false }) do
    if r then list[#list + 1] = r end                     -- a missing piece must not end the list early
  end
  return list
end
function M.fadeAll()
  if M.down then return end
  for _, region in ipairs(targets()) do
    if region and not M.fades[region] then
      pcall(function()
        if region.IsForbidden and region:IsForbidden() then return end
        local g = wood:CreateAnimationGroup()
        local a = g:CreateAnimation('Alpha'); a:SetTarget(region); a:SetFromAlpha(0); a:SetToAlpha(0); a:SetDuration(3600)
        g:SetLooping('REPEAT'); g:Play(); M.fades[region] = g
      end)
    end
  end
end
function M.refade() for _, g in pairs(M.fades) do g:Stop(); g:Play() end end
local function keepFading() for _, g in pairs(M.fades) do if not g:IsPlaying() then g:Play() end end end

-- ---- stray add-on minimap buttons: hidden and logged (add-on frames only, matched by name)
local STRAY = { '^LibDBIcon10_', '^CheapUpgradesMinimapButton$', '^OmaDoomedMinimapButton$' }
local function stray(n) for _, p in ipairs(STRAY) do if n:find(p) then return true end end end
function M.sweep()
  if M.down or not Minimap.GetChildren then return end
  for _, f in ipairs({ Minimap:GetChildren() }) do
    pcall(function()
      if f.IsForbidden and f:IsForbidden() then return end
      local n = f.GetName and f:GetName()
      if type(n) == 'string' and stray(n) and f:IsShown() then
        f:Hide()
        if not M.hidden[n] then
          M.hidden[n] = true
          OmaMapDB = OmaMapDB or {}; OmaMapDB.hidden = OmaMapDB.hidden or {}
          OmaMapDB.hidden[n] = date('%Y-%m-%d %H:%M')
          print('|cffc8c6b0OmaMap:|r hid a minimap button: ' .. n)
        end
      end
    end)
  end
end

-- ---- stand down if another add-on is reshaping the minimap
function M.standDown()
  local why
  local lea = rawget(_G, 'LeaPlusDB')
  if type(lea) == 'table' and lea.MinimapModder == 'On' then why = 'Leatrix Plus "Enhance minimap" is on' end
  local bbf = rawget(_G, 'BetterBlizzFramesDB')
  if not why and type(bbf) == 'table' then
    for _, k in ipairs({ 'classicMinimap', 'foreverMinimapTweaks', 'hideMinimap', 'darkModeUi' }) do
      if bbf[k] == true then why = 'BetterBlizzFrames "' .. k .. '" is on'; break end
    end
  end
  M.down = why
  if why then
    wood:Hide(); face:Hide()
    for _, g in pairs(M.fades) do g:Stop() end
    print('|cffc8c6b0OmaMap:|r standing down, ' .. why .. '. Turn it off and /reload to get the frame back.')
  end
  return why
end

-- ---- events
local ticks = 0
local ev = bare('Frame')
for _, e in ipairs({ 'PLAYER_LOGIN', 'PLAYER_ENTERING_WORLD', 'PLAYER_REGEN_ENABLED', 'ZONE_CHANGED', 'ZONE_CHANGED_INDOORS',
  'ZONE_CHANGED_NEW_AREA', 'DIEL_CYCLE_CHANGED', 'ADDON_LOADED', 'UI_SCALE_CHANGED', 'DISPLAY_SIZE_CHANGED' }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript('OnEvent', function(_, e, arg)
  if e == 'PLAYER_LOGIN' then
    OmaMapDB = OmaMapDB or {}
    if M.standDown() then return end
    if C_Timer then
      M.ticker = C_Timer.NewTicker(1, function()
        M.clock(); keepFading()
        ticks = ticks + 1; if ticks % 5 == 0 then M.sweep() end
      end)
    end
  end
  if M.down then return end
  if e == 'PLAYER_REGEN_ENABLED' then if M.pending then M.shape() end; return end
  if e:find('^ZONE_CHANGED') then M.zoneText(); return end
  if e == 'DIEL_CYCLE_CHANGED' then M.dayNight(arg); return end
  if e == 'ADDON_LOADED' then if arg == 'Blizzard_TimeManager' then M.fadeAll() end; return end
  if e == 'UI_SCALE_CHANGED' or e == 'DISPLAY_SIZE_CHANGED' then M.place(); return end
  M.night = M.isNight()
  M.place(); M.shape(); M.fadeAll(); M.refade(); M.zoneText(); M.sweep()
end)
if hooksecurefunc then
  if Minimap.HookScript then
    Minimap:HookScript('OnSizeChanged', function() if not M.down then M.place() end end)
    Minimap:HookScript('OnShow', function() if not M.down then M.refade() end end)
  end
  if MinimapCluster and MinimapCluster.UpdateMinimapConfig then
    hooksecurefunc(MinimapCluster, 'UpdateMinimapConfig', function()
      C_Timer.After(0, function() if not M.down then M.shape(); M.refade(); M.place() end end)
    end)
  end
end

SLASH_OMAMAP1 = '/omamap'
SlashCmdList.OMAMAP = function(msg)
  msg = (msg or ''):lower()
  if msg == 'sweep' then M.sweep(); return end
  local n = 0; for _ in pairs(M.fades) do n = n + 1 end
  local hid = {}; for k in pairs(M.hidden) do hid[#hid + 1] = k end
  print(('|cffc8c6b0OmaMap %s:|r %s, %s, %d pieces faded, %s, apron ends %s from the top. Hidden buttons: %s'):format(
    M.version, M.down and ('stood down (' .. M.down .. ')') or 'on', M.masked and 'square' or 'shape not set', n,
    M.night and 'night' or 'day', M.bottom and ('%.0f'):format(M.bottom) or '?', #hid > 0 and table.concat(hid, ', ') or 'none'))
end
