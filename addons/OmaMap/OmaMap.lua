-- OmaMap 0.3 (sheet 48). Bowgull 2026-11-28: Blizzard's own dark wood with silver edging, silver filigree corners,
-- "I like the diamond for the north", the zone on a wood sign, mail as the Horde wax seal, square map, and the game's
-- sun, coordinates, top bar (zone text, tracking, calendar), mail icon and "7" add-on menu gone (his macros open
-- Polestar, Mastercraft and the meters).
--
-- All art is the game's own, used by atlas name (nothing shipped). What it changes in the game, and why that is all:
--   * Minimap:SetMaskTexture(square): the one property set on a game frame, accepted for the shape. Never in combat;
--     put back after the game resets it (UpdateMinimapConfig).
--   * The game pieces OmaMap replaces are held at alpha 0 by Alpha animations of OUR frame aimed at them, never
--     SetAlpha/Hide on them (Improved Forever's safe way, issue 40).
-- Everything else is our own frames, created bare and then parented (Forever's gamepad UI watches CreateFrame),
-- taking no clicks.
local M = { masked = false, fades = {} }
OmaMap = M

local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local function secret(v) return issecretvalue and issecretvalue(v) end
local SERIF = 'Fonts\\MORPHEUS.TTF'           -- the game's own quest-title serif

local frame = bare('Frame', Minimap); frame:EnableMouse(false); M.frame = frame
local deco = bare('Frame', Minimap); deco:EnableMouse(false); M.deco = deco      -- corners, N, sign, seal: above the wood

local function atlasTex(parent, layer, name, sub)
  local t = parent:CreateTexture(nil, layer, nil, sub or 0); t:SetAtlas(name, true); return t
end
-- an atlas drawn mirrored (the game has one corner flourish; the other three are it flipped)
local function flipped(parent, layer, name, fx, fy, w, h)
  local t = parent:CreateTexture(nil, layer)
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
  if info and info.file then
    t:SetTexture(info.file)
    local l, r, tp, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
    if fx then l, r = r, l end
    if fy then tp, b = b, tp end
    t:SetTexCoord(l, r, tp, b)
  else t:SetAtlas(name) end
  t:SetSize(w, h); return t
end

-- ---- the frame: Blizzard's dark wood nine-slice with silver edging. The painted band is 19 units, 2 of them over
-- the map; each 64-unit atlas square has 5 (or 4) clear units outside the paint.
local W = {}
W.tl = atlasTex(frame, 'BORDER', 'achievement-wood-nineslice-cornertopleft')
W.tr = atlasTex(frame, 'BORDER', 'achievement-wood-nineslice-cornertopright')
W.bl = atlasTex(frame, 'BORDER', 'achievement-wood-nineslice-cornerbottomleft')
W.br = atlasTex(frame, 'BORDER', 'achievement-wood-nineslice-cornerbottomright')
W.t = atlasTex(frame, 'BORDER', '_achievement-wood-nineslice-edgetop'); W.t:SetHorizTile(true)
W.b = atlasTex(frame, 'BORDER', '_achievement-wood-nineslice-edgebottom'); W.b:SetHorizTile(true)
W.l = atlasTex(frame, 'BORDER', '!achievement-wood-nineslice-edgeleft'); W.l:SetVertTile(true)
W.r = atlasTex(frame, 'BORDER', '!achievement-wood-nineslice-edgeright'); W.r:SetVertTile(true)
M.wood = W
local OUT = 17                                   -- the frame's outer edge, outside the map's edge

-- silver filigree at the four corners
local FIN = 'UI-CharacterCreate-Metal-Finery-Corner'
local fin = { flipped(deco, 'ARTWORK', FIN, false, false, 53, 46), flipped(deco, 'ARTWORK', FIN, true, false, 53, 46),
  flipped(deco, 'ARTWORK', FIN, false, true, 53, 46), flipped(deco, 'ARTWORK', FIN, true, true, 53, 46) }

-- N: Blizzard's silver diamond with a dark field and a silver N
local nField = deco:CreateTexture(nil, 'ARTWORK', nil, 1); nField:SetColorTexture(0.05, 0.06, 0.09, 1); nField:SetSize(19, 19); nField:SetRotation(math.rad(45))
local nFrame = atlasTex(deco, 'ARTWORK', 'dragonriding-sgvigor-frame-silver-2x', 2); nFrame:SetSize(29, 41)
local north = deco:CreateFontString(nil, 'OVERLAY')
if not north:SetFont(SERIF, 15, '') then north:SetFontObject('GameFontNormalLarge') end
north:SetText('N'); north:SetTextColor(0.9, 0.92, 0.96); north:SetShadowColor(0, 0, 0, 1); north:SetShadowOffset(1, -1)
M.north = north

-- the zone on Blizzard's wood sign, under the map
local sign = atlasTex(deco, 'ARTWORK', 'housing-woodsign-2x'); sign:SetSize(164, 25)
local zone = deco:CreateFontString(nil, 'OVERLAY')
if not zone:SetFont(SERIF, 12, '') then zone:SetFontObject('GameFontNormal') end
zone:SetShadowColor(0, 0, 0, 1); zone:SetShadowOffset(1, -1); zone:SetWidth(150); zone:SetWordWrap(false)
M.sign, M.zone = sign, zone

-- mail: the Horde wax seal on the frame's top left, a warm glow breathing behind it while mail waits
local mail = bare('Frame', Minimap); mail:EnableMouse(false); mail:SetSize(30, 28); mail:Hide()
local glow = mail:CreateTexture(nil, 'BACKGROUND'); glow:SetAtlas('ChallengeMode-SoftYellowGlow'); glow:SetBlendMode('ADD')
glow:SetVertexColor(1, 0.5, 0.2); glow:SetPoint('CENTER'); glow:SetSize(64, 64)
local seal = mail:CreateTexture(nil, 'ARTWORK'); seal:SetAtlas('Quest-Horde-WaxSeal'); seal:SetAllPoints()
local breathe = glow:CreateAnimationGroup(); breathe:SetLooping('BOUNCE')
local b1 = breathe:CreateAnimation('Alpha'); b1:SetFromAlpha(0.35); b1:SetToAlpha(0.9); b1:SetDuration(1.4); b1:SetSmoothing('IN_OUT')
M.mail, M.breathe = mail, breathe

function M.place()
  local w = Minimap:GetWidth()
  if not w or secret(w) then return end
  local lvl = Minimap:GetFrameLevel() or 3
  frame:ClearAllPoints(); frame:SetAllPoints(Minimap); frame:SetFrameLevel(lvl + 1)
  deco:ClearAllPoints(); deco:SetAllPoints(Minimap); deco:SetFrameLevel(lvl + 3)
  local o5, o4 = OUT + 5, OUT + 4
  W.tl:ClearAllPoints(); W.tl:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', -o5, o4)
  W.tr:ClearAllPoints(); W.tr:SetPoint('TOPRIGHT', Minimap, 'TOPRIGHT', o5, o4)
  W.bl:ClearAllPoints(); W.bl:SetPoint('BOTTOMLEFT', Minimap, 'BOTTOMLEFT', -o5, -o5)
  W.br:ClearAllPoints(); W.br:SetPoint('BOTTOMRIGHT', Minimap, 'BOTTOMRIGHT', o5, -o5)
  W.t:ClearAllPoints(); W.t:SetPoint('TOPLEFT', W.tl, 'TOPRIGHT'); W.t:SetPoint('BOTTOMRIGHT', W.tr, 'BOTTOMLEFT')
  W.b:ClearAllPoints(); W.b:SetPoint('TOPLEFT', W.bl, 'TOPRIGHT'); W.b:SetPoint('BOTTOMRIGHT', W.br, 'BOTTOMLEFT')
  W.l:ClearAllPoints(); W.l:SetPoint('TOPLEFT', W.tl, 'BOTTOMLEFT'); W.l:SetPoint('BOTTOMRIGHT', W.bl, 'TOPRIGHT')
  W.r:ClearAllPoints(); W.r:SetPoint('TOPLEFT', W.tr, 'BOTTOMLEFT'); W.r:SetPoint('BOTTOMRIGHT', W.br, 'TOPRIGHT')
  local f6 = OUT + 6
  fin[1]:ClearAllPoints(); fin[1]:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', -f6, f6)
  fin[2]:ClearAllPoints(); fin[2]:SetPoint('TOPRIGHT', Minimap, 'TOPRIGHT', f6, f6)
  fin[3]:ClearAllPoints(); fin[3]:SetPoint('BOTTOMLEFT', Minimap, 'BOTTOMLEFT', -f6, -f6)
  fin[4]:ClearAllPoints(); fin[4]:SetPoint('BOTTOMRIGHT', Minimap, 'BOTTOMRIGHT', f6, -f6)
  local ny = OUT - 19 / 2 + 2                        -- the middle of the top band
  nFrame:ClearAllPoints(); nFrame:SetPoint('CENTER', Minimap, 'TOP', 0, ny)
  nField:ClearAllPoints(); nField:SetPoint('CENTER', nFrame, 'CENTER')
  north:ClearAllPoints(); north:SetPoint('CENTER', nFrame, 'CENTER', 0, -1)
  sign:ClearAllPoints(); sign:SetPoint('TOP', Minimap, 'BOTTOM', 0, -(OUT + 30))
  zone:ClearAllPoints(); zone:SetPoint('CENTER', sign, 'CENTER', 0, 0)
  mail:ClearAllPoints(); mail:SetPoint('CENTER', Minimap, 'TOPLEFT', 16, -14); mail:SetFrameLevel(lvl + 4)
end

local ZONE_COLOURS = { sanctuary = { 0.41, 0.8, 0.94 }, friendly = { 0.55, 0.92, 0.45 }, hostile = { 1, 0.35, 0.3 },
  contested = { 1, 0.75, 0.3 }, arena = { 1, 0.35, 0.3 }, combat = { 1, 0.35, 0.3 } }
function M.zoneText()
  local text = GetMinimapZoneText and GetMinimapZoneText() or ''
  if secret(text) then return end
  local kind = C_PvP and C_PvP.GetZonePVPInfo and C_PvP.GetZonePVPInfo() or (GetZonePVPInfo and GetZonePVPInfo())
  local c = ZONE_COLOURS[kind] or { 0.95, 0.88, 0.7 }
  zone:SetText(text); zone:SetTextColor(c[1], c[2], c[3])
end

function M.mailState()
  local has = HasNewMail and HasNewMail()
  if secret(has) then return end
  if has then if not mail:IsShown() then mail:Show(); breathe:Play() end
  else breathe:Stop(); mail:Hide() end
end

function M.shape()
  if InCombatLockdown() then M.pending = true; return end
  M.pending = false
  Minimap:SetMaskTexture('Interface\\BUTTONS\\WHITE8X8')
  M.masked = true
end

local function targets()
  local c = rawget(_G, 'MinimapCluster') or {}
  local container = c.MinimapContainer or {}
  local ind = c.IndicatorFrame or {}
  return { rawget(_G, 'MinimapCompassTexture'), c.DielFrame, container.PlayerCoords, c.ZoneTextButton, c.Tracking,
    rawget(_G, 'GameTimeFrame'), ind.MailFrame, rawget(_G, 'AddonCompartmentFrame') }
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

if not rawget(_G, 'GetMinimapShape') then function GetMinimapShape() return 'SQUARE' end end

local ev = bare('Frame')
for _, e in ipairs({ 'PLAYER_LOGIN', 'PLAYER_ENTERING_WORLD', 'PLAYER_REGEN_ENABLED', 'ZONE_CHANGED', 'ZONE_CHANGED_INDOORS',
  'ZONE_CHANGED_NEW_AREA', 'UPDATE_PENDING_MAIL' }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript('OnEvent', function(_, e)
  if e == 'PLAYER_REGEN_ENABLED' then if M.pending then M.shape() end; return end
  if e:find('^ZONE_CHANGED') then M.zoneText(); return end
  if e == 'UPDATE_PENDING_MAIL' then M.mailState(); return end
  M.place(); M.shape(); M.fadeAll(); M.refade(); M.zoneText(); M.mailState()
end)
if hooksecurefunc then
  if Minimap.HookScript then Minimap:HookScript('OnSizeChanged', function() M.place() end) end
  if MinimapCluster and MinimapCluster.UpdateMinimapConfig then
    hooksecurefunc(MinimapCluster, 'UpdateMinimapConfig', function()
      C_Timer.After(0, function() M.shape(); M.refade() end)
    end)
  end
end
