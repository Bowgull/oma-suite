-- OmaMap (sheets 46-47). Bowgull 2026-11-28: "I want a wooden frame", "Rounded square", "Keep today's size",
-- "I just need north", "I don't need coordinates", no day/night sun, "move the clock there instead", top bar faded
-- and OmaMap draws the name, wood about 2x, "something very rich and beautiful" for mail, "richer deeper" wood.
--
-- What it changes in the game, and why that is all:
--   * Minimap:SetMaskTexture(rounded): the one property set on a game frame, accepted for the shape. Never in
--     combat; put back after the game resets it (UpdateMinimapConfig).
--   * The game's thin ring, day/night sun, coordinates, top bar (zone text, tracking, calendar) and mail icon are
--     faded by Alpha animations of OUR frame aimed at them, never SetAlpha/Hide on them (Improved Forever's safe way).
-- Everything else is our own frames, created bare and then parented (Forever's gamepad UI watches CreateFrame),
-- taking no clicks. The frame art is Forever Minimap's own wood and brass (GPL-3, TomLabs), relit and doubled.
local ART = 'Interface\\AddOns\\OmaMap\\art\\'
local BAND = 2 / 30                      -- the wood on each side, as a share of the map's width (Forever Minimap: 1/30)
local M = { masked = false, fades = {} }
OmaMap = M

local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local function secret(v) return issecretvalue and issecretvalue(v) end

local frame = bare('Frame', Minimap)
frame:EnableMouse(false)
M.frame = frame

-- the wood
local wood = frame:CreateTexture(nil, 'ARTWORK')
wood:SetTexture(ART .. 'frame-wood-rich-rounded')
M.wood = wood

-- N for north: a slate medallion with a brass ring, set into the top of the frame
local medal = frame:CreateTexture(nil, 'OVERLAY', nil, 1)
medal:SetTexture(ART .. 'home-plate'); medal:SetSize(26, 26)
local north = frame:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
north:SetText('N'); north:SetTextColor(1, 0.86, 0.5); north:SetShadowColor(0, 0, 0, 1); north:SetShadowOffset(1, -1)
M.medal, M.north = medal, north

-- the zone plaque, hanging under the clock at the bottom
local plaque = bare('Frame', Minimap)
plaque:EnableMouse(false); plaque:SetSize(150, 30)
local plaqueTex = plaque:CreateTexture(nil, 'ARTWORK'); plaqueTex:SetAllPoints(); plaqueTex:SetTexture(ART .. 'plaque')
local zone = plaque:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
zone:SetPoint('CENTER', 0, 0); zone:SetWidth(132); zone:SetWordWrap(false); zone:SetShadowColor(0, 0, 0, 1); zone:SetShadowOffset(1, -1)
M.plaque, M.zone = plaque, zone

-- mail: Forever Minimap's sealed letter, tucked into the frame's top-left corner, with a warm glow that breathes
local mail = bare('Frame', Minimap)
mail:EnableMouse(false); mail:SetSize(30, 30); mail:Hide()
local glow = mail:CreateTexture(nil, 'BACKGROUND'); glow:SetTexture(ART .. 'mail-glow'); glow:SetBlendMode('ADD')
glow:SetPoint('CENTER'); glow:SetSize(64, 64); glow:SetVertexColor(1, 0.7, 0.3)
local letter = mail:CreateTexture(nil, 'ARTWORK'); letter:SetTexture(ART .. 'mail'); letter:SetAllPoints()
local breathe = glow:CreateAnimationGroup(); breathe:SetLooping('BOUNCE')
local b1 = breathe:CreateAnimation('Alpha'); b1:SetFromAlpha(0.45); b1:SetToAlpha(1); b1:SetDuration(1.4); b1:SetSmoothing('IN_OUT')
M.mail, M.breathe = mail, breathe

function M.place()
  local w = Minimap:GetWidth()
  if not w or secret(w) then return end
  local b = w * BAND
  frame:ClearAllPoints(); frame:SetAllPoints(Minimap)
  frame:SetFrameLevel((Minimap:GetFrameLevel() or 3) + 1)
  wood:ClearAllPoints()
  wood:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', -b, b)
  wood:SetPoint('BOTTOMRIGHT', Minimap, 'BOTTOMRIGHT', b, -b)
  medal:ClearAllPoints(); medal:SetPoint('CENTER', Minimap, 'TOP', 0, b / 2)
  north:ClearAllPoints(); north:SetPoint('CENTER', medal, 'CENTER', 0, 1)
  plaque:ClearAllPoints(); plaque:SetPoint('TOP', Minimap, 'BOTTOM', 0, -(b + 26))
  plaque:SetFrameLevel((Minimap:GetFrameLevel() or 3) + 1)
  mail:ClearAllPoints(); mail:SetPoint('CENTER', Minimap, 'TOPLEFT', 2, -2)
  mail:SetFrameLevel((Minimap:GetFrameLevel() or 3) + 3)
end

-- zone name, coloured by how safe the place is (the game's own colours)
local ZONE_COLOURS = { sanctuary = { 0.41, 0.8, 0.94 }, friendly = { 0.1, 1, 0.1 }, hostile = { 1, 0.1, 0.1 },
  contested = { 1, 0.7, 0 }, arena = { 1, 0.1, 0.1 }, combat = { 1, 0.1, 0.1 } }
function M.zoneText()
  local text = GetMinimapZoneText and GetMinimapZoneText() or ''
  if secret(text) then return end
  local kind = C_PvP and C_PvP.GetZonePVPInfo and C_PvP.GetZonePVPInfo() or (GetZonePVPInfo and GetZonePVPInfo())
  local c = ZONE_COLOURS[kind] or { 1, 0.86, 0.5 }
  zone:SetText(text); zone:SetTextColor(c[1], c[2], c[3])
end

function M.mailState()
  local has = HasNewMail and HasNewMail()
  if secret(has) then return end
  if has then if not mail:IsShown() then mail:Show(); breathe:Play() end
  else breathe:Stop(); mail:Hide() end
end

-- night warms the wood toward firelight, day leaves it as painted
function M.dayNight()
  local day = C_DateAndTime and C_DateAndTime.IsDayTime and C_DateAndTime.IsDayTime()
  if secret(day) then return end
  if day == false then wood:SetVertexColor(1, 0.9, 0.74); plaqueTex:SetVertexColor(1, 0.9, 0.74)
  else wood:SetVertexColor(1, 1, 1); plaqueTex:SetVertexColor(1, 1, 1) end
end

-- the shape: the one game-frame change, never in combat
function M.shape()
  if InCombatLockdown() then M.pending = true; return end
  M.pending = false
  Minimap:SetMaskTexture(ART .. 'rounded')
  M.masked = true
end

-- game pieces OmaMap replaces: faded by our own looping 0 -> 0 animations
local function targets()
  local c = rawget(_G, 'MinimapCluster') or {}
  local container = c.MinimapContainer or {}
  local ind = c.IndicatorFrame or {}
  return { rawget(_G, 'MinimapCompassTexture'), c.DielFrame, container.PlayerCoords, c.ZoneTextButton, c.Tracking,
    rawget(_G, 'GameTimeFrame'), ind.MailFrame }
end
function M.fadeAll()
  for _, region in ipairs(targets()) do
    if region and not M.fades[region] then
      pcall(function()
        local g = frame:CreateAnimationGroup()
        local a = g:CreateAnimation('Alpha'); a:SetTarget(region); a:SetFromAlpha(0); a:SetToAlpha(0); a:SetDuration(3600)
        g:SetLooping('REPEAT'); g:Play(); M.fades[region] = g
      end)
    end
  end
end
function M.refade() for _, g in pairs(M.fades) do g:Stop(); g:Play() end end

-- other add-ons ask this to place buttons and pins along the edge
if not rawget(_G, 'GetMinimapShape') then function GetMinimapShape() return 'SQUARE' end end

local ev = bare('Frame')
for _, e in ipairs({ 'PLAYER_LOGIN', 'PLAYER_ENTERING_WORLD', 'PLAYER_REGEN_ENABLED', 'ZONE_CHANGED', 'ZONE_CHANGED_INDOORS',
  'ZONE_CHANGED_NEW_AREA', 'UPDATE_PENDING_MAIL', 'DIEL_CYCLE_CHANGED' }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript('OnEvent', function(_, e)
  if e == 'PLAYER_REGEN_ENABLED' then if M.pending then M.shape() end; return end
  if e:find('^ZONE_CHANGED') then M.zoneText(); return end
  if e == 'UPDATE_PENDING_MAIL' then M.mailState(); return end
  if e == 'DIEL_CYCLE_CHANGED' then M.dayNight(); return end
  M.place(); M.shape(); M.fadeAll(); M.refade(); M.zoneText(); M.mailState(); M.dayNight()
end)
if hooksecurefunc then
  if Minimap.HookScript then Minimap:HookScript('OnSizeChanged', function() M.place() end) end
  if MinimapCluster and MinimapCluster.UpdateMinimapConfig then
    hooksecurefunc(MinimapCluster, 'UpdateMinimapConfig', function()
      C_Timer.After(0, function() M.shape(); M.refade() end)
    end)
  end
end
