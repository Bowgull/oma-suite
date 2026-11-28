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
local SERIF = 'Interface\\AddOns\\OmaMap\\fonts\\Cinzel.ttf'   -- Cinzel (SIL Open Font License, fonts/OFL.txt)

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

-- N: a diamond plate: a silver-edged square turned 45 degrees round a dark field, with a silver N
local nEdge = deco:CreateTexture(nil, 'ARTWORK', nil, 1); nEdge:SetColorTexture(1, 1, 1, 1); nEdge:SetSize(23, 23); nEdge:SetRotation(math.rad(45))
if nEdge.SetGradient and CreateColor then nEdge:SetGradient('VERTICAL', CreateColor(0.42, 0.45, 0.5, 1), CreateColor(0.93, 0.95, 0.98, 1)) end
local nField = deco:CreateTexture(nil, 'ARTWORK', nil, 2); nField:SetColorTexture(0.05, 0.06, 0.09, 1); nField:SetSize(19, 19); nField:SetRotation(math.rad(45))
local nFrame = nEdge
local north = deco:CreateFontString(nil, 'OVERLAY')
if not north:SetFont(SERIF, 13, '') then north:SetFontObject('GameFontNormal') end
north:SetText('N'); north:SetTextColor(0.9, 0.92, 0.96); north:SetShadowColor(0, 0, 0, 1); north:SetShadowOffset(1, -1)
M.north = north

-- the zone on a small plaque made of the same dark wood and silver as the frame, under the map
local signF = bare('Frame', Minimap); signF:EnableMouse(false); signF:SetSize(160, 30)
local signPanel = signF:CreateTexture(nil, 'BACKGROUND'); signPanel:SetColorTexture(0.06, 0.04, 0.03, 0.92)
signPanel:SetPoint('TOPLEFT', 5, -5); signPanel:SetPoint('BOTTOMRIGHT', -5, 5)
local S = {}
local SK = 0.5                                       -- the frame's pieces at half size
for key, name in pairs({ tl = 'achievement-wood-nineslice-cornertopleft', tr = 'achievement-wood-nineslice-cornertopright',
  bl = 'achievement-wood-nineslice-cornerbottomleft', br = 'achievement-wood-nineslice-cornerbottomright',
  t = '_achievement-wood-nineslice-edgetop', b = '_achievement-wood-nineslice-edgebottom',
  l = '!achievement-wood-nineslice-edgeleft', r = '!achievement-wood-nineslice-edgeright' }) do
  local t = signF:CreateTexture(nil, 'BORDER'); t:SetAtlas(name); t:SetSize(64 * SK, 64 * SK); S[key] = t
end
S.t:SetHorizTile(true); S.b:SetHorizTile(true); S.l:SetVertTile(true); S.r:SetVertTile(true)
local m5, m4 = 5 * SK, 4 * SK
S.tl:SetPoint('TOPLEFT', -m5, m4); S.tr:SetPoint('TOPRIGHT', m5, m4); S.bl:SetPoint('BOTTOMLEFT', -m5, -m5); S.br:SetPoint('BOTTOMRIGHT', m5, -m5)
S.t:SetPoint('TOPLEFT', S.tl, 'TOPRIGHT'); S.t:SetPoint('BOTTOMRIGHT', S.tr, 'BOTTOMLEFT')
S.b:SetPoint('TOPLEFT', S.bl, 'TOPRIGHT'); S.b:SetPoint('BOTTOMRIGHT', S.br, 'BOTTOMLEFT')
S.l:SetPoint('TOPLEFT', S.tl, 'BOTTOMLEFT'); S.l:SetPoint('BOTTOMRIGHT', S.bl, 'TOPRIGHT')
S.r:SetPoint('TOPLEFT', S.tr, 'BOTTOMLEFT'); S.r:SetPoint('BOTTOMRIGHT', S.br, 'TOPRIGHT')
local zone = signF:CreateFontString(nil, 'OVERLAY')
if not zone:SetFont(SERIF, 12, '') then zone:SetFontObject('GameFontNormal') end
zone:SetShadowColor(0, 0, 0, 1); zone:SetShadowOffset(1, -1); zone:SetWidth(144); zone:SetWordWrap(false); zone:SetPoint('CENTER', 0, 0)
local sign = signF
M.sign, M.zone = sign, zone

-- mail: nothing shown yet (2026-11-28, "What is that red stamp get rid of it I hate it"); the design is still to come
local mail = bare('Frame', Minimap); mail:EnableMouse(false); mail:SetSize(1, 1); mail:Hide()
local breathe = mail:CreateAnimationGroup()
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
  north:ClearAllPoints(); north:SetPoint('CENTER', nFrame, 'CENTER', 0, 0)
  sign:ClearAllPoints(); sign:SetPoint('TOP', Minimap, 'BOTTOM', 0, -(OUT + 34)); sign:SetFrameLevel(lvl + 2)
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
  M.hasMail = has and true or false   -- remembered for the mail design to come; nothing drawn yet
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

-- which game art this client really has (saved for Claude to read; nothing shown)
local CHECK = { 'dragonriding-sgvigor-frame-silver-2x', 'housing-woodsign-2x', 'adventure-mission-silver-ring', 'communities-ring-gold',
  'UI-CharacterCreate-Metal-Finery-Corner', 'achievement-wood-nineslice-cornertopleft', 'challenges-medal-silver',
  'ui-hud-unitframe-target-portraiton-boss-rare-silver-2x', 'Quest-Horde-WaxSeal', 'ui-frame-metal-cornertopleft-2x', 'ChallengeMode-SoftYellowGlow' }
local function checkArt()
  OmaMapDB = OmaMapDB or {}; OmaMapDB.atlas = {}
  for _, n in ipairs(CHECK) do
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(n)
    OmaMapDB.atlas[n] = info and (tostring(info.file) .. ' ' .. tostring(info.width) .. 'x' .. tostring(info.height)) or 'missing'
  end
end

local ev = bare('Frame')
for _, e in ipairs({ 'PLAYER_LOGIN', 'PLAYER_ENTERING_WORLD', 'PLAYER_REGEN_ENABLED', 'ZONE_CHANGED', 'ZONE_CHANGED_INDOORS',
  'ZONE_CHANGED_NEW_AREA', 'UPDATE_PENDING_MAIL' }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript('OnEvent', function(_, e)
  if e == 'PLAYER_REGEN_ENABLED' then if M.pending then M.shape() end; return end
  if e:find('^ZONE_CHANGED') then M.zoneText(); return end
  if e == 'UPDATE_PENDING_MAIL' then M.mailState(); return end
  M.place(); M.shape(); M.fadeAll(); M.refade(); M.zoneText(); M.mailState()
  if e == 'PLAYER_LOGIN' then pcall(checkArt) end
end)
if hooksecurefunc then
  if Minimap.HookScript then Minimap:HookScript('OnSizeChanged', function() M.place() end) end
  if MinimapCluster and MinimapCluster.UpdateMinimapConfig then
    hooksecurefunc(MinimapCluster, 'UpdateMinimapConfig', function()
      C_Timer.After(0, function() M.shape(); M.refade() end)
    end)
  end
end

-- ================= mail lab =================
-- OmaMap mail lab (2026-11-28, Bowgull: three rich animated mail options, "the mail icon should live outside the
-- frame"). Shown only by /omamap mail 1|2|3 (and /omamap mail off); nothing runs otherwise. Our own frames only.
--   1  bat courier: the game's own Undercity bat model (creature/bat/bat.m2) hovering beside the frame with a letter
--   2  silver lantern: the game's lantern item model (misc_1h_lantern_a_01.m2) hanging by a chain, a warm glow breathing
--   3  flying letter: a letter that sails in, tucks into a silver slot on the frame and glows softly
local M = OmaMap
if not M then return end
local Lab = {}
M.lab = Lab
local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local BAT, LANTERN = 804504, 147001
local LETTER = 'Interface\\Icons\\INV_Letter_15'

local host = bare('Frame', Minimap); host:EnableMouse(false); host:SetSize(1, 1); host:Hide()
host:SetPoint('TOPRIGHT', Minimap, 'TOPLEFT', -24, 4)       -- outside the frame, on its left near the top
Lab.host = host

local function glowTex(parent, size, r, g, b)
  local t = parent:CreateTexture(nil, 'BACKGROUND'); t:SetAtlas('ChallengeMode-SoftYellowGlow'); t:SetBlendMode('ADD')
  t:SetVertexColor(r, g, b); t:SetSize(size, size); return t
end
local function breathe(tex, lo, hi, dur)
  local g = tex:CreateAnimationGroup(); g:SetLooping('BOUNCE')
  local a = g:CreateAnimation('Alpha'); a:SetFromAlpha(lo); a:SetToAlpha(hi); a:SetDuration(dur); a:SetSmoothing('IN_OUT'); return g
end
local function arrive(frame, dx, dy, dur)
  local g = frame:CreateAnimationGroup()
  local t = g:CreateAnimation('Translation'); t:SetOffset(dx, dy); t:SetDuration(0); t:SetOrder(1)
  local t2 = g:CreateAnimation('Translation'); t2:SetOffset(-dx, -dy); t2:SetDuration(dur); t2:SetSmoothing('OUT'); t2:SetOrder(2)
  local a = g:CreateAnimation('Alpha'); a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(dur * 0.6); a:SetOrder(2)
  return g
end

-- 1: bat courier
local batF = bare('Frame', host); batF:SetSize(70, 70); batF:SetPoint('TOPRIGHT', host, 'TOPRIGHT', 0, 0); batF:Hide()
local batGlow = glowTex(batF, 90, 0.55, 0.75, 1); batGlow:SetPoint('CENTER'); batGlow:SetAlpha(0.35)
local bat = bare('PlayerModel', batF); bat:SetAllPoints(); bat:EnableMouse(false)
local batLetter = batF:CreateTexture(nil, 'OVERLAY'); batLetter:SetTexture(LETTER); batLetter:SetSize(18, 18)
batLetter:SetPoint('BOTTOM', batF, 'BOTTOM', 2, 6); batLetter:SetTexCoord(0.08, 0.92, 0.08, 0.92)
local batIn = arrive(batF, -60, 40, 0.9)
Lab[1] = { frame = batF, show = function()
  pcall(bat.SetModel, bat, BAT); pcall(bat.SetPortraitZoom, bat, 0); pcall(bat.SetCamDistanceScale, bat, 1.6)
  pcall(bat.SetFacing, bat, math.rad(-25)); pcall(bat.SetAnimation, bat, 0)
  batF:Show(); batIn:Play()
end }

-- 2: silver lantern on a chain
local lanF = bare('Frame', host); lanF:SetSize(60, 90); lanF:SetPoint('TOPRIGHT', host, 'TOPRIGHT', 0, 0); lanF:Hide()
local chain = lanF:CreateTexture(nil, 'BACKGROUND'); chain:SetColorTexture(0.72, 0.74, 0.78, 1); chain:SetSize(2, 22); chain:SetPoint('TOP')
local lanGlow = glowTex(lanF, 110, 1, 0.62, 0.25); lanGlow:SetPoint('CENTER', 0, -18)
local lanBreathe = breathe(lanGlow, 0.35, 0.9, 1.4)
local lan = bare('PlayerModel', lanF); lan:SetPoint('TOPLEFT', 0, -14); lan:SetPoint('BOTTOMRIGHT'); lan:EnableMouse(false)
local lanLetter = lanF:CreateTexture(nil, 'OVERLAY'); lanLetter:SetTexture(LETTER); lanLetter:SetSize(16, 16)
lanLetter:SetPoint('CENTER', 0, -18); lanLetter:SetTexCoord(0.08, 0.92, 0.08, 0.92); lanLetter:SetAlpha(0.85)
local swing = lanF:CreateAnimationGroup()
local s1 = swing:CreateAnimation('Translation'); s1:SetOffset(4, 0); s1:SetDuration(0.5); s1:SetSmoothing('OUT'); s1:SetOrder(1)
local s2 = swing:CreateAnimation('Translation'); s2:SetOffset(-7, 0); s2:SetDuration(0.8); s2:SetSmoothing('IN_OUT'); s2:SetOrder(2)
local s3 = swing:CreateAnimation('Translation'); s3:SetOffset(3, 0); s3:SetDuration(0.6); s3:SetSmoothing('IN'); s3:SetOrder(3)
Lab[2] = { frame = lanF, show = function()
  pcall(lan.SetModel, lan, LANTERN); pcall(lan.SetPortraitZoom, lan, 0); pcall(lan.SetCamDistanceScale, lan, 1.2)
  pcall(lan.SetFacing, lan, math.rad(20))
  lanF:Show(); swing:Play(); lanBreathe:Play()
end }

-- 3: flying letter into a silver slot
local letF = bare('Frame', host); letF:SetSize(40, 40); letF:SetPoint('TOPRIGHT', host, 'TOPRIGHT', -4, -8); letF:Hide()
local slot = letF:CreateTexture(nil, 'BACKGROUND', nil, 0); slot:SetColorTexture(1, 1, 1, 1); slot:SetSize(36, 36); slot:SetPoint('CENTER')
if slot.SetGradient and CreateColor then slot:SetGradient('VERTICAL', CreateColor(0.38, 0.41, 0.46, 1), CreateColor(0.92, 0.94, 0.98, 1)) end
local slotIn = letF:CreateTexture(nil, 'BACKGROUND', nil, 1); slotIn:SetColorTexture(0.05, 0.06, 0.09, 1); slotIn:SetSize(31, 31); slotIn:SetPoint('CENTER')
local m = letF:CreateMaskTexture(); m:SetTexture('Interface\\CHARACTERFRAME\\TempPortraitAlphaMask', 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE'); m:SetAllPoints(slot)
slot:AddMaskTexture(m)
local m2 = letF:CreateMaskTexture(); m2:SetTexture('Interface\\CHARACTERFRAME\\TempPortraitAlphaMask', 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE'); m2:SetAllPoints(slotIn)
slotIn:AddMaskTexture(m2)
local letGlow = glowTex(letF, 70, 1, 0.7, 0.35); letGlow:SetPoint('CENTER')
local letGlowB = breathe(letGlow, 0.25, 0.75, 1.5)
local letter = letF:CreateTexture(nil, 'ARTWORK'); letter:SetTexture(LETTER); letter:SetSize(24, 24); letter:SetPoint('CENTER')
letter:SetTexCoord(0.08, 0.92, 0.08, 0.92)
local lm = letF:CreateMaskTexture(); lm:SetTexture('Interface\\CHARACTERFRAME\\TempPortraitAlphaMask', 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE'); lm:SetAllPoints(letter)
letter:AddMaskTexture(lm)
local fly = letF:CreateAnimationGroup()
local f0 = fly:CreateAnimation('Translation'); f0:SetOffset(-140, 60); f0:SetDuration(0); f0:SetOrder(1)
local f1 = fly:CreateAnimation('Translation'); f1:SetOffset(110, -20); f1:SetDuration(0.55); f1:SetSmoothing('IN'); f1:SetOrder(2)
local f2 = fly:CreateAnimation('Translation'); f2:SetOffset(30, -40); f2:SetDuration(0.35); f2:SetSmoothing('OUT'); f2:SetOrder(3)
local fa = fly:CreateAnimation('Alpha'); fa:SetFromAlpha(0); fa:SetToAlpha(1); fa:SetDuration(0.3); fa:SetOrder(2)
fly:SetScript('OnFinished', function() letGlowB:Play() end)
Lab[3] = { frame = letF, show = function() letF:Show(); fly:Play() end }

function Lab.show(n)
  for i = 1, 3 do Lab[i].frame:Hide() end
  lanBreathe:Stop(); letGlowB:Stop()
  if not Lab[n] then host:Hide(); return end
  host:Show(); Lab[n].show()
end

SLASH_OMAMAP1 = '/omamap'
SlashCmdList.OMAMAP = function(msg)
  local n = (msg or ''):match('^mail%s+(%S+)')
  if n then Lab.show(tonumber(n)); return end
  print('|cffe8c860OmaMap:|r /omamap mail 1 (bat), 2 (lantern), 3 (letter), off')
end
