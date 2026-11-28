-- OmaMap (sheet 46, Bowgull 2026-11-28: "I want a wooden frame", "Rounded square", "Keep today's size",
-- "I just need north"). Forever Minimap's carved wood frame round the game's minimap, made rounded-square.
--
-- What it changes in the game, and why that is all:
--   * Minimap:SetMaskTexture(rounded): the one change to a game frame, accepted by Bowgull for the shape (2026-11-28).
--     Never in combat; put back after the game resets it (rotation on/off, UpdateMinimapConfig).
--   * The game's own thin ring (MinimapCompassTexture) is faded by an Alpha animation of OUR frame aimed at it, never
--     SetAlpha/Hide on it (Improved Forever's safe way, issue 40).
-- Everything else is our own frames, created bare and then parented (Forever's gamepad UI watches CreateFrame), taking
-- no clicks. The frame is Forever Minimap's maths: a 480 px opening on 512, stretched over the map, so the wood band is
-- a thirtieth of the map's width on every side.
local ART = 'Interface\\AddOns\\OmaMap\\art\\'
local BAND = 1 / 30
local M = { masked = false, faded = false }
OmaMap = M

local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local function secret(v) return issecretvalue and issecretvalue(v) end

-- the wood frame
local frame = bare('Frame', Minimap)
frame:EnableMouse(false)
M.frame = frame
local wood = frame:CreateTexture(nil, 'ARTWORK')
wood:SetTexture(ART .. 'frame-wood-rounded')
M.wood = wood

-- N for north: our own text, at the top edge of the map, inside the wood
local north = frame:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
north:SetText('N'); north:SetTextColor(0.94, 0.86, 0.7)
north:SetShadowColor(0, 0, 0, 1); north:SetShadowOffset(1, -1)
M.north = north

function M.place()
  local w = Minimap:GetWidth()
  if not w or secret(w) then return end
  local b = w * BAND
  frame:ClearAllPoints(); frame:SetAllPoints(Minimap)
  frame:SetFrameLevel((Minimap:GetFrameLevel() or 3) + 1)
  wood:ClearAllPoints()
  wood:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', -b, b)
  wood:SetPoint('BOTTOMRIGHT', Minimap, 'BOTTOMRIGHT', b, -b)
  north:ClearAllPoints(); north:SetPoint('TOP', Minimap, 'TOP', 0, -3)
end

-- the shape: the one game-frame change, never in combat
function M.shape()
  if InCombatLockdown() then M.pending = true; return end
  M.pending = false
  Minimap:SetMaskTexture(ART .. 'rounded')
  M.masked = true
end

-- the game's thin ring: faded by our own animation (looping 0 -> 0)
function M.fadeRing()
  local ring = rawget(_G, 'MinimapCompassTexture')
  if not ring or M.faded then return end
  local ok = pcall(function()
    local g = frame:CreateAnimationGroup()
    local a = g:CreateAnimation('Alpha'); a:SetTarget(ring); a:SetFromAlpha(0); a:SetToAlpha(0); a:SetDuration(3600)
    g:SetLooping('REPEAT'); g:Play(); M.ringFade = g
  end)
  M.faded = ok
end

-- other add-ons ask this to place buttons and pins along the edge
if not rawget(_G, 'GetMinimapShape') then function GetMinimapShape() return 'SQUARE' end end

local ev = bare('Frame')
ev:RegisterEvent('PLAYER_LOGIN'); ev:RegisterEvent('PLAYER_ENTERING_WORLD'); ev:RegisterEvent('PLAYER_REGEN_ENABLED')
ev:SetScript('OnEvent', function(_, e)
  if e == 'PLAYER_REGEN_ENABLED' then if M.pending then M.shape() end; return end
  M.place(); M.shape(); M.fadeRing()
  if M.ringFade and not M.ringFade:IsPlaying() then M.ringFade:Play() end
end)
if hooksecurefunc then
  -- after-hooks only: the map's size and the game's own reset of mask and ring
  if Minimap.HookScript then Minimap:HookScript('OnSizeChanged', function() M.place() end) end
  if MinimapCluster and MinimapCluster.UpdateMinimapConfig then
    hooksecurefunc(MinimapCluster, 'UpdateMinimapConfig', function()
      C_Timer.After(0, function() M.shape(); if M.ringFade then M.ringFade:Stop(); M.ringFade:Play() end end)
    end)
  end
end
