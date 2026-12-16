-- OmaMap 0.6 (DECISIONS 2026-11-28, "final spec" + "clock palette 1" + "compatibility choices"; 0.5: sizes, clock v2,
-- new-buff tooltip spot; 0.6: clock housing + name plaque sized to the name, with motion; all approved 2026-11-28).
-- Blizzard's achievement wood with silver edging (upscaled 4x, the grain put back), silver filigree on all four corners,
-- a silver diamond N inlaid in the top rail, and the bottom rail's centre dropping into an apron that holds a flip clock
-- behind glass (12-hour, no AM/PM, verdigris by day, sharp indigo by night (0.9.3, sheet 59 v6, lit from above)) and the subzone inlaid in silver under it.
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
local M = { masked = false, fades = {}, hidden = {}, version = '0.9.3' }
OmaMap = M

local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local function secret(v) return issecretvalue and issecretvalue(v) end
local ART = 'Interface\\AddOns\\OmaMap\\art\\'
local FRIZ = 'Fonts\\FRIZQT__.TTF'

-- ---- the art's own measurements (art/layout.json, from export_game3.py). Units: 4K-art pixels, 556 = the map's width.
-- The textures are half that (1080p-native), so the game draws them about 1:1 on its 1080p screen.
local MAPW = 556
local BASE = { x = -70, y = -66, w = 708, h = 708, tex = 1024 }
local CELL = { w = 56, h = 82, cx = 2, cy = 2, colonX = 616, colonW = 17, tw = 1024, th = 256 }
local WINT = { w = 281, h = 109, rowh = 128, tw = 512, th = 512, left = 90, right = 40, mid0 = 150, mid1 = 154 }
local CLOCK = { w4 = 271, w3 = 215, h = 99, x = 278, y = 562, cw = 48, gap = 8, colon = 17, pad = 15, hw4 = 304, hw3 = 248, hb = 677 }
local NAME = { size = 38, cy = 709 }
-- 0.9 (Bowgull 2026-11-28, sheets 57 + 58 A): the apron is cut from the frame's own worn boards and is one carved piece.
-- The wood is art/boards.tga drawn with REPEAT and coordinates anchored to the map (2 units a texel), so it is never
-- stretched and stays still while an edge slides over it. The warm-silver edge is small pieces from art/apron.tga:
-- convex corners (k), concave joins (q: the silver runs round the curve and 7 texels into both sides) and straight
-- strips (k thick). The plate under the clock hugs the name, narrower than the clock for short names ("I actually think
-- it looks kind of clean"), flush with it when within a corner and a join of it, wider for long names.
local APR = { top = 562, rail = 600, ph = 66, k = 16, q = 30, side = 21, pad = 32, min = 112, bw = 512, bh = 128, aw = 128, ah = 32 }
APR.flush = 2 * APR.k * 2                    -- closer than this (in width) and the plate is flush with the housing
local WOOD_RIGHT = 602
local function apronBottom() return CLOCK.hb + APR.ph end
M.layout = { base = BASE, apron = APR, clock = CLOCK, name = NAME }

-- wood (+1) and everything in the apron (+2); Polestar's lines sit at +3, pins at +5 and up, so they all draw over us
local wood = bare('Frame', Minimap); wood:EnableMouse(false); M.frame = wood
local face = bare('Frame', Minimap); face:EnableMouse(false); M.face = face

-- still art keeps the game's pixel snapping (crisp); the moving pieces turn it off so they glide without jumping a pixel
-- at a time (Blizzard's own rule: snapToPixelGrid false with bias 0 only on animated textures)
local function tex(parent, layer, sub, file, moving)
  local t = parent:CreateTexture(nil, layer, nil, sub); t:SetTexture(ART .. file)
  if moving and t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
  return t
end
local base = tex(wood, 'BACKGROUND', 0, 'base'); base:SetTexCoord(0, BASE.w / BASE.tex, 0, BASE.h / BASE.tex)
M.base = base
-- the apron: wood rectangles (anchored boards) under the silver pieces. A pool, laid out by M.layoutApron.
local woodT, edgeT = {}, {}
for i = 1, 7 do
  local t = wood:CreateTexture(nil, 'BORDER', nil, 0); t:SetTexture(ART .. 'boards', 'REPEAT', 'REPEAT')
  if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
  woodT[i] = t
end
for i = 1, 20 do edgeT[i] = tex(wood, 'BORDER', 1, 'apron', true) end
M.woodT, M.edgeT = woodT, edgeT
-- the clock window in three slices, back under the cards and front over them
local back, front = {}, {}
for i = 1, 3 do back[i] = tex(face, 'BACKGROUND', 0, 'window', true); front[i] = tex(face, 'OVERLAY', 1, 'window', true) end
local cards = {}
for i = 1, 4 do cards[i] = tex(face, 'ARTWORK', 0, 'cards', true) end
local colon = tex(face, 'ARTWORK', 0, 'cards', true)
M.cards, M.colon, M.back, M.front = cards, colon, back, front

-- the name, engraved in silver, matching mockup A (Bowgull 2026-11-28: "this also doesn't line up with the mockups"):
--   * the cut: a dark copy one screen pixel below;
--   * a gilt glint: a warm gold copy one pixel up-left, showing only along the top-left edges where the light catches;
--   * the silver itself in five horizontal bands, bright at the top to warm grey at the bottom (the game cannot shade a
--     line of text, so each band is the same text clipped to a fifth of its height).
-- Everything on whole screen pixels: the minimap is drawn ~1.4x its own units, so a "1 unit" offset was 1.4 px and
-- smeared the letters.
local nclip = bare('Frame', face); nclip:EnableMouse(false); if nclip.SetClipsChildren then nclip:SetClipsChildren(true) end
local nin = bare('Frame', nclip); nin:EnableMouse(false); nin:SetAllPoints(Minimap)
local cut = nin:CreateFontString(nil, 'OVERLAY', nil, 2)
local glint = nin:CreateFontString(nil, 'OVERLAY', nil, 3)
local meas = face:CreateFontString(nil, 'OVERLAY', nil, 1)      -- measures the next name before it shows
meas:SetWordWrap(false); meas:SetAlpha(0)
M.nclip, M.meas = nclip, meas
local name = face:CreateFontString(nil, 'OVERLAY', nil, 4)      -- measures the name; drawn invisible (bands draw it)
local SHADE_TOP, SHADE_BOT = { 0.988, 0.965, 0.886 }, { 0.62, 0.588, 0.494 }
local bands = {}
for i = 1, 5 do
  local clip = bare('Frame', face); clip:EnableMouse(false); if clip.SetClipsChildren then clip:SetClipsChildren(true) end
  local inner = bare('Frame', clip); inner:EnableMouse(false); inner:SetAllPoints(Minimap)
  local fs = inner:CreateFontString(nil, 'OVERLAY', nil, 5)
  local t = ((i - 0.5) / 5) ^ 0.8
  fs:SetTextColor(SHADE_TOP[1] + (SHADE_BOT[1] - SHADE_TOP[1]) * t, SHADE_TOP[2] + (SHADE_BOT[2] - SHADE_TOP[2]) * t, SHADE_TOP[3] + (SHADE_BOT[3] - SHADE_TOP[3]) * t)
  bands[i] = { clip = clip, inner = inner, fs = fs }
end
local NAMES = { cut, glint, name }
for _, b in ipairs(bands) do NAMES[#NAMES + 1] = b.fs end
for _, fs in ipairs(NAMES) do fs:SetWordWrap(false); fs:SetJustifyH('CENTER'); fs:SetShadowOffset(0, 0) end
cut:SetTextColor(0.012, 0.004, 0, 0.85)
glint:SetTextColor(1, 0.87, 0.63, 0.45)
name:SetTextColor(1, 1, 1, 0)
M.name, M.cut, M.glint, M.bands = name, cut, glint, bands

local scale = 0
local function px(v) return v * scale end
-- one screen pixel in the minimap's own units, and a value snapped to whole pixels
local function onePixel()
  local f = PixelUtil and PixelUtil.GetPixelToUIUnitFactor and PixelUtil.GetPixelToUIUnitFactor() or (768 / 1080)
  local es = Minimap.GetEffectiveScale and Minimap:GetEffectiveScale() or 1
  if not es or secret(es) or es <= 0 then es = 1 end
  return f / es
end
local function snap(v) local p = onePixel(); return math.floor(v / p + 0.5) * p end
M.onePixel, M.snap = onePixel, snap
local function setFont(size)
  for _, fs in ipairs(NAMES) do if not fs:SetFont(FRIZ, size, '') then fs:SetFontObject('GameFontNormal') end end
end
local function at(t, x, y, w, h)
  t:ClearAllPoints(); t:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(x), -px(y)); t:SetSize(px(w), px(h))
end
-- three slices of a texture row, drawn at width w with its left edge at x
local function slices(set, tw, th, u0, v0, uw, vh, left, right, mid0, x, y, w)
  local v0n, v1n = v0 / th, (v0 + vh) / th
  set[1]:SetTexCoord(u0 / tw, (u0 + left) / tw, v0n, v1n); at(set[1], x, y, left, vh)
  set[2]:SetTexCoord((u0 + mid0) / tw, (u0 + mid0 + 4) / tw, v0n, v1n); at(set[2], x + left, y, math.max(0.01, w - left - right), vh)
  set[3]:SetTexCoord((u0 + uw - right) / tw, (u0 + uw) / tw, v0n, v1n); at(set[3], x + w - right, y, right, vh)
end

-- ---- clock layout. grow = 0 shows 1-9 o'clock (three cards), 1 shows 10-12 (four); in between while it moves.
M.grow = 0
local function cardX(n)
  local used = n * CLOCK.cw + n * CLOCK.gap + CLOCK.colon
  local x0 = CLOCK.x - used / 2
  local st = CLOCK.cw + CLOCK.gap
  if n == 4 then return { x0, x0 + st, x0 + 2 * st, x0 + 2 * st + CLOCK.colon + CLOCK.gap, x0 + 3 * st + CLOCK.colon + CLOCK.gap } end
  return { x0 - st, x0, x0 + st, x0 + st + CLOCK.colon + CLOCK.gap, x0 + 2 * st + CLOCK.colon + CLOCK.gap }
end
M.cardX = cardX
function M.layoutClock()
  if scale == 0 then return end
  local g = M.grow
  M.layoutApron()
  -- a plate that is flush with the housing follows it as the clock grows or shrinks (a glide, no fade)
  if M.motion and M.motion.phase == 'still' and scale > 0 then M.retarget() end
  local w = CLOCK.w3 + (CLOCK.w4 - CLOCK.w3) * g
  local full = w + 10
  local wx = CLOCK.x - full / 2
  slices(back, WINT.tw, WINT.th, 0, 0, WINT.w, WINT.h, WINT.left, WINT.right, WINT.mid0, wx, CLOCK.y - 5, full)
  slices(front, WINT.tw, WINT.th, 0, (M.night and 2 or 1) * WINT.rowh, WINT.w, WINT.h, WINT.left, WINT.right, WINT.mid0, wx, CLOCK.y - 5, full)
  local a, b = cardX(3), cardX(4)
  local xs = {}
  for i = 1, 5 do xs[i] = a[i] + (b[i] - a[i]) * g end
  local top = CLOCK.y + CLOCK.pad - CELL.cy
  at(cards[1], xs[1] - CELL.cx, top, CELL.w, CELL.h); cards[1]:SetAlpha(g)
  at(cards[2], xs[2] - CELL.cx, top, CELL.w, CELL.h)
  at(colon, xs[3], top, CELL.colonW, CELL.h)
  at(cards[3], xs[4] - CELL.cx, top, CELL.w, CELL.h)
  at(cards[4], xs[5] - CELL.cx, top, CELL.w, CELL.h)
end

-- ---- the apron: housing (round the clock window) and plate (the name) as one carved piece of the frame's boards
M.pw = APR.min
function M.housingWidth()                  -- the clock window plus a board's width of wood each side
  return CLOCK.w3 + (CLOCK.w4 - CLOCK.w3) * (M.grow or 0) + 10 + 2 * APR.side
end
local ATL = { C_BL = { 0, 0, 8, 8 }, C_BR = { 8, 0, 8, 8 }, C_TL = { 16, 0, 8, 8 }, C_TR = { 24, 0, 8, 8 },
  F_DL = { 32, 0, 15, 15 }, F_DR = { 48, 0, 15, 15 }, F_UL = { 64, 0, 15, 15 }, F_UR = { 80, 0, 15, 15 },
  E_B = { 1.5, 16, 1, 8 }, E_T = { 5.5, 16, 1, 8 }, E_L = { 8, 17.5, 8, 1 }, E_R = { 16, 17.5, 8, 1 } }
M.ATL = ATL
local wi, ei = 0, 0
local function woodRect(x0, y0, x1, y1)
  if x1 - x0 < 0.5 or y1 - y0 < 0.5 then return end
  wi = wi + 1; local t = woodT[wi]; if not t then return end
  t:SetTexCoord(x0 / APR.bw, x1 / APR.bw, (y0 - APR.top) / APR.bh, (y1 - APR.top) / APR.bh)
  at(t, x0, y0, x1 - x0, y1 - y0); t:Show()
end
local function piece(n, x, y, w, h)
  if w < 0.5 or h < 0.5 then return end
  ei = ei + 1; local t = edgeT[ei]; if not t then return end
  local a = ATL[n]
  t:SetTexCoord(a[1] / APR.aw, (a[1] + a[3]) / APR.aw, a[2] / APR.ah, (a[2] + a[4]) / APR.ah)
  at(t, x, y, w, h); t.piece = n; t:Show()
end
-- every piece from the housing width (clock), the plate width (M.pw) and the line where they meet (J)
function M.layoutApron()
  if scale == 0 then return end
  wi, ei = 0, 0
  local K, Q, J, CX = APR.k, APR.q, CLOCK.hb, CLOCK.x
  local H, P = M.housingWidth(), M.pw
  local hx0, hx1, px0, px1 = CX - H / 2, CX + H / 2, CX - P / 2, CX + P / 2
  local B = J + APR.ph
  local d = (H - P) / 2                    -- > 0: plate narrower; < 0: wider
  local room = math.abs(d)
  local kc = math.min(K, room / 2)         -- the corner and the join share the room until there's a full one of each
  local kq = kc
  local s = kq / K                         -- a join with less room is drawn smaller, same shape
  local narrow, wide = d >= 0.5, d <= -0.5
  -- wood: housing, plate, and the joint between them (convex corners carry their own wood)
  local hc = narrow and kc or 0
  local pc = wide and kc or 0
  woodRect(hx0 + hc, APR.top, hx1 - hc, J)
  woodRect(hx0, APR.top, hx0 + hc, J - hc); woodRect(hx1 - hc, APR.top, hx1, J - hc)
  woodRect(px0 + K, J, px1 - K, B)
  woodRect(px0, J + pc, px0 + K, B - K); woodRect(px1 - K, J + pc, px1, B - K)
  woodRect(math.max(hx0, px0), J - K, math.min(hx1, px1), J + K)
  -- the shoulders: the housing's sides curve out into the rail's bottom edge
  piece('F_DL', hx0 - K, APR.rail - 14, Q, Q); piece('F_DR', hx1 - 14, APR.rail - 14, Q, Q)
  local sideTop = APR.rail + K
  local hEnd = narrow and (J - kc) or wide and (J - kq) or J
  piece('E_L', hx0, sideTop, K, hEnd - sideTop); piece('E_R', hx1 - K, sideTop, K, hEnd - sideTop)
  local pTop = narrow and (J + kq) or wide and (J + kc) or J
  piece('E_L', px0, pTop, K, B - K - pTop); piece('E_R', px1 - K, pTop, K, B - K - pTop)
  piece('C_BL', px0, B - K, K, K); piece('C_BR', px1 - K, B - K, K, K)
  piece('E_B', px0 + K, B - K, P - 2 * K, K)
  if narrow then
    -- the housing's bottom corners and edge, then a join curving down into the plate's sides
    piece('C_BL', hx0, J - kc, kc, kc); piece('C_BR', hx1 - kc, J - kc, kc, kc)
    piece('E_B', hx0 + kc, J - K, px0 - kq - hx0 - kc, K); piece('E_B', px1 + kq, J - K, hx1 - kc - px1 - kq, K)
    piece('F_DL', px0 - kq, J - 14 * s, Q * s, Q * s); piece('F_DR', px1 - 14 * s, J - 14 * s, Q * s, Q * s)
  elseif wide then
    -- the plate's top corners and edge, then a join curving up into the housing's sides
    piece('C_TL', px0, J, kc, kc); piece('C_TR', px1 - kc, J, kc, kc)
    piece('E_T', px0 + kc, J, hx0 - kq - px0 - kc, K); piece('E_T', hx1 + kq, J, px1 - kc - hx1 - kq, K)
    piece('F_UL', hx0 - kq, J - kq, Q * s, Q * s); piece('F_UR', hx1 - 14 * s, J - kq, Q * s, Q * s)
  end
  for i = wi + 1, #woodT do woodT[i]:Hide() end
  for i = ei + 1, #edgeT do edgeT[i]:Hide() end
  -- the name never shows past the plate's wood
  nclip:ClearAllPoints()
  nclip:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(px0 + 8), -px(J))
  nclip:SetPoint('BOTTOMRIGHT', Minimap, 'TOPLEFT', px(px1 - 8), -px(B))
  nclip:SetFrameLevel(face:GetFrameLevel()); nin:SetFrameLevel(face:GetFrameLevel())
  M.apron = { H = H, P = P, hx0 = hx0, hx1 = hx1, px0 = px0, px1 = px1, d = d, wood = wi, pieces = ei }
  M.layoutBands()
end
M.layoutPlaque = M.layoutApron

-- ---- motion (sheet 58 A, Bowgull 2026-11-28: "smooth motion in the way that this would expand and contract to fit
-- whatever it needed"). One OnUpdate on our own frame, running only while something moves:
--   * the clock housing grows to four cards soft (0.45 s ease-out) and shrinks quicker (0.3 s ease-in);
--   * a zone change waits 0.4 s for the zone to settle (doorways and borders flicker);
--   * the old name leaves in 0.15 s on the leaving curve; 0.06 s in, the plate starts gliding to the new name's width
--     (grow 0.46 s, shrink 0.34 s, on the arriving curve, no bounce); the new name comes in over 0.26 s, starting
--     0.14 s before the plate lands, so it settles as the wood does. Then the words hold still;
--   * the wood never moves: the edges slide over still boards;
--   * a new zone mid-change leaves from wherever the name is and glides from wherever the plate is: no jump.
local OUT, LEAD, GROW, SHRINK, IN, EARLY = 0.15, 0.06, 0.46, 0.34, 0.26, 0.14
-- cubic-bezier easing (the design guide's curves), solved for x by bisection
local function bezier(t, x1, y1, x2, y2)
  if t <= 0 then return 0 elseif t >= 1 then return 1 end
  local lo, hi, u = 0, 1, t
  for _ = 1, 24 do
    u = (lo + hi) / 2
    local x = 3 * (1 - u) ^ 2 * u * x1 + 3 * (1 - u) * u ^ 2 * x2 + u ^ 3
    if x < t then lo = u else hi = u end
  end
  return 3 * (1 - u) ^ 2 * u * y1 + 3 * (1 - u) * u ^ 2 * y2 + u ^ 3
end
local function arrive(t) return bezier(t, 0.32, 0.72, 0, 1) end
local function leave(t) return bezier(t, 0.5, 0, 0.75, 0) end
M.arrive, M.leave = arrive, leave
local mo = { g0 = 0, g1 = 0, gt = 1, gdur = 0.45, phase = 'still', alpha = 1, settle = 0, pending = nil,
  p0 = APR.min, p1 = APR.min, pt = 1, pdur = GROW, tout = 0, a0 = 1, tin = 0, started = false }
M.motion = mo
local function setNameAlpha(a) for _, fs in ipairs(NAMES) do fs:SetAlpha(a) end end
local step
local function wake() face:SetScript('OnUpdate', step) end
-- glide the plate to a width from wherever it is now
local function glideTo(w)
  if math.abs(w - M.pw) < 0.01 then mo.pt = 1; return end
  mo.p0, mo.p1, mo.pt, mo.pdur = M.pw, w, 0, (w > M.pw) and GROW or SHRINK
  wake()
end
M.glideTo = glideTo
function M.retarget() local w = M.wantWidth(); if math.abs(w - (mo.pt < 1 and mo.p1 or M.pw)) > 0.01 then glideTo(w) end end
function step(_, dt)
  dt = math.min(dt or 0, 0.05)
  local busy = false
  if mo.gt < 1 then
    mo.gt = math.min(1, mo.gt + dt / mo.gdur); local k = mo.gt
    k = (mo.g1 > mo.g0) and (1 - (1 - k) ^ 3) or (k ^ 3)
    M.grow = mo.g0 + (mo.g1 - mo.g0) * k; M.layoutClock(); busy = busy or mo.gt < 1
  end
  if mo.phase == 'settle' then
    mo.settle = mo.settle - dt
    if mo.settle <= 0 then mo.phase, mo.tout, mo.a0, mo.started = 'out', 0, mo.alpha, false end
    busy = true
  end
  if mo.phase == 'out' then
    mo.tout = mo.tout + dt
    mo.alpha = mo.a0 * (1 - leave(mo.tout / OUT)); setNameAlpha(mo.alpha)
    if not mo.started and mo.tout >= LEAD then mo.started = true; glideTo(M.wantWidth(mo.pending)) end
    if mo.tout >= OUT then
      mo.alpha = 0; setNameAlpha(0); M.setName(mo.pending); mo.pending = nil
      if not mo.started then mo.started = true; glideTo(M.wantWidth()) end
      mo.phase = 'move'
    end
    busy = true
  end
  if mo.pt < 1 then
    mo.pt = math.min(1, mo.pt + dt / mo.pdur)
    M.pw = mo.p0 + (mo.p1 - mo.p0) * arrive(mo.pt); M.layoutApron()
    busy = true
  end
  if mo.phase == 'move' and (mo.pt >= 1 or (1 - mo.pt) * mo.pdur <= EARLY) then mo.phase, mo.tin = 'in', 0 end
  if mo.phase == 'in' then
    mo.tin = mo.tin + dt; mo.alpha = arrive(mo.tin / IN); setNameAlpha(mo.alpha)
    if mo.tin >= IN and mo.pt >= 1 then mo.alpha = 1; setNameAlpha(1); mo.phase = 'still' end
    busy = true
  end
  if not busy then face:SetScript('OnUpdate', nil) end
end
function M.setGrow(target, instant)
  if instant or scale == 0 then mo.gt = 1; M.grow = target; M.layoutClock(); return end
  if math.abs(M.grow - target) < 0.001 and mo.gt >= 1 then return end
  mo.g0, mo.g1, mo.gt, mo.gdur = M.grow, target, 0, target > M.grow and 0.45 or 0.3
  wake()
end

-- the name at its size; long ones shrink a little, never below 80 %. fit() works on any font string.
local MAXW = 568
local function fit(fs, text)
  local size = snap(px(NAME.size))
  fs:SetFont(FRIZ, size, ''); fs:SetWidth(0); fs:SetText(text)
  local maxw, tries = px(MAXW - 2 * APR.pad + 6), 0
  while fs:GetStringWidth() > maxw and tries < 3 do size = size - onePixel(); fs:SetFont(FRIZ, size, ''); tries = tries + 1 end
  return size
end
function M.setName(text)
  if scale == 0 or not text then return end
  local size = fit(name, text)
  setFont(size); for _, fs in ipairs(NAMES) do fs:SetWidth(0); fs:SetText(text) end
  M.zone, M.nameSize = text, size
  M.layoutBands()
end
-- the plate for a name: the name plus a pad each side; flush with the housing when that close to it
function M.wantWidth(text)
  local fs = name
  if text and text ~= M.zone then fit(meas, text); fs = meas end
  local w = (fs:GetStringWidth() or 0) / math.max(scale, 0.0001) + 2 * APR.pad
  w = math.min(MAXW, math.max(APR.min, w))
  -- close to the housing: flush when the name still has a little wood each side, otherwise a clear step out
  local H = M.housingWidth()
  if math.abs(w - H) < APR.flush then
    if w - 2 * APR.pad + 24 <= H then w = H else w = math.min(MAXW, H + APR.flush) end
  end
  return w
end

-- the five shading bands: each clips the same text to a fifth of the letters' height (cap top to baseline-ish)
function M.layoutBands()
  if scale == 0 or not M.nameCenter then return end
  local p1 = onePixel(); local nx, ny = M.nameCenter[1], M.nameCenter[2]
  local size = M.nameSize or px(NAME.size)
  local top, bot = ny - snap(size * 0.40), ny + snap(size * 0.40)     -- the ink, measured on Friz Quadrata
  local h = (bot - top) / 5
  for i, b in ipairs(bands) do
    local y0 = (i == 1) and (top - 6 * p1) or snap(top + (i - 1) * h)
    local y1 = (i == 5) and (bot + 8 * p1) or snap(top + i * h)
    b.clip:ClearAllPoints()
    b.clip:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', M.apron and px(M.apron.px0 + 8) or (nx - px(MAXW / 2)), -y0)
    b.clip:SetPoint('BOTTOMRIGHT', Minimap, 'TOPLEFT', M.apron and px(M.apron.px1 - 8) or (nx + px(MAXW / 2)), -y1)
    b.clip:SetFrameLevel(face:GetFrameLevel()); b.inner:SetFrameLevel(face:GetFrameLevel())
    b.fs:ClearAllPoints(); b.fs:SetPoint('CENTER', Minimap, 'TOPLEFT', nx, -ny)
  end
end

function M.place()
  local w = Minimap:GetWidth()
  if not w or secret(w) or w <= 0 then return end
  scale = w / MAPW
  local lvl = Minimap:GetFrameLevel() or 3
  wood:ClearAllPoints(); wood:SetAllPoints(Minimap); wood:SetFrameLevel(lvl + 1)
  face:ClearAllPoints(); face:SetAllPoints(Minimap); face:SetFrameLevel(lvl + 2)
  at(base, BASE.x, BASE.y, BASE.w, BASE.h)
  local ny = NAME.cy
  local p1 = onePixel()
  local nx, nyy = snap(px(MAPW / 2)), snap(px(ny))
  name:ClearAllPoints(); name:SetPoint('CENTER', Minimap, 'TOPLEFT', nx, -nyy)
  cut:ClearAllPoints(); cut:SetPoint('CENTER', name, 'CENTER', 0, -p1)          -- the cut, one pixel below
  glint:ClearAllPoints(); glint:SetPoint('CENTER', name, 'CENTER', -p1, p1)     -- the gilt glint, up-left
  M.nameCenter = { nx, nyy }
  M.layoutBands()
  M.clock(true); M.zoneText(true)
  M.publish()
end

-- the apron's lowest point, in UIParent units from the screen top (OmaPad puts its meters under it)
function M.publish()
  local top = Minimap:GetTop()
  local h = UIParent and UIParent:GetTop()
  if not top or not h or secret(top) or secret(h) then return end
  local es = Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
  M.bottom = h - top * es + px(apronBottom()) * es
end

-- ---- the game's new-buff tooltip (it shows by itself for 4 s): always under the plaque, right edges level with the
-- wood (Bowgull 2026-11-28: "The new buff tooltip area is perfect. I approve.").
function M.buffTip(t)
  if M.down or scale == 0 or not t then return end
  pcall(function()
    if t.SetAnchorType then t:SetAnchorType('ANCHOR_NONE') end
    t:ClearAllPoints(); t:SetPoint('TOPRIGHT', Minimap, 'TOPLEFT', px(WOOD_RIGHT), -px(apronBottom() + 24))
  end)
end
-- pointing at a buff or debuff with the controller opens a second tooltip (GameTooltip); the game hangs it off the
-- icon, over the enemy frame. It goes in the same column, under the pop-up when that is up (Bowgull 2026-11-28: "Yes,
-- B and stacked"), so the two never cover each other or the enemy frame.
-- which aura frame a tooltip's owner sits in: 'buff', 'debuff' or nil
local function auraKind(o)
  local f = o
  for _ = 1, 5 do
    if not f then return nil end
    if f == rawget(_G, 'BuffFrame') then return 'buff' end
    if f == rawget(_G, 'DebuffFrame') then return 'debuff' end
    f = f.GetParent and f:GetParent()
  end
  return nil
end
local function auraButton(o) return auraKind(o) ~= nil end

-- the aura tooltips' edge says what they are (Bowgull 2026-11-28, mockup 51-auras/tipedge: "Tooltip looks fantastic. I
-- approve."): verdigris for a buff, amber for a debuff (the clock's day and night colours). Our own frame laid round
-- the game's tooltip: a 2 px line on its edge and a soft 8 px glow outside it; nothing set on the tooltip itself.
local EDGE = { buff = { 0.384, 0.659, 0.573 }, debuff = { 0.941, 0.588, 0.235 } }
-- v2 (2026-11-28, Bowgull: the strip version had "sharp edges ... like there's a black hole behind it"): one rounded
-- shape from two nine-slice textures (art/tipglow, art/tipline: 64 px, 16 px corners, glow margin 12 px), so the glow
-- falls off smoothly all round and the 2 px line has round corners and a lighter top edge.
local edges = {}
M.edges = edges
local NS, NC, NM = 64, 16, 12
local function nine(e, file, layer, sub, blend)
  local t = {}
  for i = 1, 9 do
    local x = e:CreateTexture(nil, layer, nil, sub); x:SetTexture(ART .. file); if blend then x:SetBlendMode(blend) end
    if x.SetSnapToPixelGrid then x:SetSnapToPixelGrid(false); x:SetTexelSnappingBias(0) end
    t[i] = x
  end
  return t
end
local function lay(t, e, c)
  local u = { 0, NC / NS, (NS - NC) / NS, 1 }
  local pts = { { 'TOPLEFT', 'TOPLEFT' }, { 'TOP', 'TOP' }, { 'TOPRIGHT', 'TOPRIGHT' }, { 'LEFT', 'LEFT' }, { 'CENTER', 'CENTER' },
    { 'RIGHT', 'RIGHT' }, { 'BOTTOMLEFT', 'BOTTOMLEFT' }, { 'BOTTOM', 'BOTTOM' }, { 'BOTTOMRIGHT', 'BOTTOMRIGHT' } }
  for row = 0, 2 do for col = 0, 2 do
    local x = t[row * 3 + col + 1]; x:ClearAllPoints()
    x:SetTexCoord(u[col + 1], u[col + 2], u[row + 1], u[row + 2])
    local l = col == 0 and 'LEFT' or col == 2 and 'RIGHT' or nil
    local tp = row == 0 and 'TOP' or row == 2 and 'BOTTOM' or nil
    -- corners fixed size; edges stretch between the corners
    if l and tp then x:SetPoint(tp .. l, e, tp .. l); x:SetSize(c, c)
    elseif tp then x:SetPoint(tp .. 'LEFT', e, tp .. 'LEFT', c, 0); x:SetPoint(tp .. 'RIGHT', e, tp .. 'RIGHT', -c, 0); x:SetHeight(c)
    elseif l then x:SetPoint('TOP' .. l, e, 'TOP' .. l, 0, -c); x:SetPoint('BOTTOM' .. l, e, 'BOTTOM' .. l, 0, c); x:SetWidth(c)
    else x:SetPoint('TOPLEFT', e, 'TOPLEFT', c, -c); x:SetPoint('BOTTOMRIGHT', e, 'BOTTOMRIGHT', -c, c) end
  end end
end
local function newEdge()
  local e = bare('Frame', UIParent); e:EnableMouse(false); e:SetFrameStrata('TOOLTIP'); e:Hide()
  e.glow = nine(e, 'tipglow', 'OVERLAY', 1, 'ADD'); e.line = nine(e, 'tipline', 'OVERLAY', 2)
  e.fadeIn = e:CreateAnimationGroup()
  local a = e.fadeIn:CreateAnimation('Alpha'); a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.18); a:SetSmoothing('OUT')
  return e
end
local function edgeFor(t)
  local e = edges[t]; if e then return e end
  e = newEdge(); edges[t] = e
  if t.HookScript then t:HookScript('OnHide', function() e:Hide() end) end
  return e
end
function M.edge(t, kind)
  if not t then return end
  local e = edges[t]
  if not kind then if e then e:Hide() end return end
  e = edgeFor(t)
  local c = EDGE[kind]
  local p = onePixel()
  -- the texture's border sits NM px in from its edge; the tooltip's own border sits ~2 px in from its frame
  local out = (NM - 2) * p
  e:ClearAllPoints(); e:SetPoint('TOPLEFT', t, 'TOPLEFT', -out, out); e:SetPoint('BOTTOMRIGHT', t, 'BOTTOMRIGHT', out, -out)
  if t.GetFrameLevel then e:SetFrameLevel((t:GetFrameLevel() or 1) + 5) end
  lay(e.glow, e, NC * p); lay(e.line, e, NC * p)
  for i = 1, 9 do e.glow[i]:SetVertexColor(c[1], c[2], c[3], 0.9); e.line[i]:SetVertexColor(c[1], c[2], c[3], 1) end
  if not e:IsShown() then e:Show(); e.fadeIn:Play() end
end

M.auraButton = auraButton
function M.hoverTip(t)
  if M.down or scale == 0 or not t then return end
  pcall(function()
    if t.SetAnchorType then t:SetAnchorType('ANCHOR_NONE') end
    t:ClearAllPoints()
    local pop = rawget(_G, 'BuffFrameTooltip')
    if pop and pop:IsShown() then t:SetPoint('TOPRIGHT', pop, 'BOTTOMRIGHT', 0, -px(16))
    else t:SetPoint('TOPRIGHT', Minimap, 'TOPLEFT', px(WOOD_RIGHT), -px(apronBottom() + 24)) end
  end)
end
-- the new-buff pop-up sat on the bags at the auction house (Bowgull 2026-12-14): while the bags or the auction window are
-- open it stays away. Pointing at a buff still shows its tooltip (that one is GameTooltip).
local function bagsUp()
  for _, n in ipairs({ 'KroGamepadBagsFrame', 'ImprovedForeverAuctionBuy' }) do
    local f = rawget(_G, n); if f and f.IsShown and f:IsShown() then return true end
  end
  return false
end
local function popAway(t) if bagsUp() and t:IsShown() then t:Hide() end end
M.popAway = popAway
local function hookBuffTip()
  local t = rawget(_G, 'BuffFrameTooltip')
  if t and not M.tipHooked and hooksecurefunc then
    M.tipHooked = true
    if t.HookScript then t:HookScript('OnShow', popAway); t:HookScript('OnUpdate', popAway) end   -- OnUpdate runs only while it is up (4 s)
    hooksecurefunc(t, 'SetOwner', function(self, owner)
      M.buffTip(self); M.edge(self, auraKind(owner) or 'buff')
      local g = rawget(_G, 'GameTooltip')               -- a pointing tooltip already up moves under the new pop-up
      if g and g:IsShown() and g.GetOwner then local ok, o = pcall(g.GetOwner, g); if ok and auraButton(o) then M.hoverTip(g) end end
    end)
  end
  local g = rawget(_G, 'GameTooltip')
  if g and not M.hoverHooked and hooksecurefunc then
    M.hoverHooked = true
    hooksecurefunc(g, 'SetOwner', function(self, owner) local k = auraKind(owner); if k then M.hoverTip(self) end; M.edge(self, k) end)
  end
end

-- ---- in a group the game lists everyone's quest progress on a mob, and the box grew up over the damage meter (Bowgull
-- 2026-12-14). Only his own progress stays: the other players' rows go, the name over his own goes too, and a quest only
-- the others have goes whole. Worked out once per tooltip; text the game keeps secret leaves the box as it is.
local planFor, plan
local function mine(text, me)
  text = text:gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', ''):gsub('^%s+', ''):gsub('%s+$', '')
  return text == me or text:sub(1, #me + 1) == me .. ' ' or me:sub(1, #text + 1) == text .. ' '
end
local function questPlan(data)
  local T, me, hide = Enum.TooltipDataLineType, UnitName('player'), {}
  if type(me) ~= 'string' or secret(me) or me == '' or type(data.lines) ~= 'table' then return hide end
  local quest, others, isMine = {}, false, true     -- the rows of the quest being read
  local function close() if others and not quest.mine then for _, r in ipairs(quest) do hide[r] = true end end end
  for _, r in ipairs(data.lines) do
    local k = r.type
    if secret(k) then return {} end
    if k == T.QuestTitle then close(); quest, others, isMine = { r }, false, true
    elseif k == T.QuestPlayer then
      if secret(r.leftText) or type(r.leftText) ~= 'string' or r.leftText == '' then return {} end
      others, isMine = true, mine(r.leftText, me); hide[r] = true
      if isMine then quest.mine = true end
    elseif k == T.QuestObjective then quest[#quest + 1] = r; if not isMine then hide[r] = true end end
  end
  close(); return hide
end
function M.questRow(tip, row)
  if tip ~= rawget(_G, 'GameTooltip') or not IsInGroup() or secret(row) then return end
  local info = tip.processingInfo
  local data = type(info) == 'table' and not secret(info) and info.tooltipData
  if type(data) ~= 'table' or secret(data) then return end
  if data ~= planFor then
    local good, h = pcall(questPlan, data); planFor, plan = data, good and h or {}
  end
  if plan[row] then return true end
end
local function hookQuestRows()
  local P, T = rawget(_G, 'TooltipDataProcessor'), Enum and Enum.TooltipDataLineType
  if M.questHooked or not (P and P.AddLinePreCall and T and T.QuestTitle and T.QuestPlayer and T.QuestObjective) then return end
  M.questHooked = true
  for _, k in ipairs({ T.QuestTitle, T.QuestPlayer, T.QuestObjective }) do P.AddLinePreCall(k, M.questRow) end
end

-- ---- clock: local time, 12-hour, no AM/PM, changes at once on the minute
local BLANK = 10
local function cardCoords(t, digit, night)
  local row = night and 1 or 0
  t:SetTexCoord(digit * CELL.w / CELL.tw, (digit + 1) * CELL.w / CELL.tw, row * CELL.h / CELL.th, (row + 1) * CELL.h / CELL.th)
end
-- ---- day and night from the real sky (Bowgull 2026-11-28: "the orange only ever just kicked in. It's 10:30 at night.
-- That is not when the sun sets"). The game's day and night follow the realm's clock, so OmaMap works out sunrise and
-- sunset itself: NOAA's solar equations for the date, the laptop's own time zone, and a latitude and longitude kept
-- in OmaMapDB.sun (set with /omamap sun <lat> <lon>; never in the add-on files). Without one it uses latitude 45 and
-- the middle of the time zone, within about 20 minutes for most of it.
local rad, deg = math.pi / 180, 180 / math.pi
function M.utcOffset()                      -- local minus UTC, in minutes
  local l, u = date('*t'), date('!*t')
  if type(l) ~= 'table' or type(u) ~= 'table' then return 0 end
  local m = (l.hour * 60 + l.min) - (u.hour * 60 + u.min)
  if l.day ~= u.day then m = m + ((l.day > u.day or (l.day == 1 and u.day > 27)) and 1440 or -1440) end
  return m
end
local MDAYS = { 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334 }
local function yday(t) return t.yday or (MDAYS[t.month or 1] + (t.day or 1)) end
-- sunrise and sunset in local minutes after midnight (nil, nil when the sun never sets or never rises)
function M.sunTimes(t, lat, lon, off)
  local g = 2 * math.pi / 365 * (yday(t) - 1)
  local eq = 229.18 * (0.000075 + 0.001868 * math.cos(g) - 0.032077 * math.sin(g) - 0.014615 * math.cos(2 * g) - 0.040849 * math.sin(2 * g))
  local decl = 0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g) - 0.006758 * math.cos(2 * g) + 0.000907 * math.sin(2 * g)
    - 0.002697 * math.cos(3 * g) + 0.00148 * math.sin(3 * g)
  local c = math.cos(90.833 * rad) / (math.cos(lat * rad) * math.cos(decl)) - math.tan(lat * rad) * math.tan(decl)
  if c > 1 or c < -1 then return nil, nil end
  local ha = math.acos(c) * deg
  return 720 - 4 * (lon + ha) - eq + off, 720 - 4 * (lon - ha) - eq + off
end
function M.isNight()
  local t = date('*t'); if type(t) ~= 'table' then return false end
  local off = M.utcOffset()
  local s = OmaMapDB and OmaMapDB.sun
  local lat = s and tonumber(s.lat) or 45
  local lon = s and tonumber(s.lon) or (off / 4)          -- the time zone's middle: 15 degrees an hour
  local rise, set = M.sunTimes(t, lat, lon, off)
  if not rise then return false end
  local now = t.hour * 60 + t.min
  return now < rise or now >= set
end
function M.digits(h24, mins)
  local h = h24 % 12; if h == 0 then h = 12 end
  return h >= 10 and 1 or BLANK, h % 10, math.floor(mins / 10), mins % 10
end
local shown
function M.clock(force)
  local t = date('*t')
  M.night = M.isNight()
  local night = M.night
  local key = t.hour * 60 + t.min + (night and 10000 or 0)
  if key == shown and not force then return end
  local first = shown == nil or force
  shown = key
  local d = { M.digits(t.hour, t.min) }
  for i = 1, 4 do cardCoords(cards[i], d[i], night) end
  local row = night and 1 or 0
  colon:SetTexCoord(CELL.colonX / CELL.tw, (CELL.colonX + CELL.colonW) / CELL.tw, row * CELL.h / CELL.th, (row + 1) * CELL.h / CELL.th)
  M.time = d
  local turned = M.shownNight ~= nil and M.shownNight ~= night; M.shownNight = night
  M.setGrow(d[1] == BLANK and 0 or 1, first)
  if first or turned then M.layoutClock() end          -- the glass's night tint follows the digits
end
function M.dayNight() M.night = M.isNight(); M.clock(true) end

-- ---- the name: the subzone, else the zone. instant at login; on a zone change the motion above
function M.zoneText(instant)
  local text = GetMinimapZoneText and GetMinimapZoneText() or ''
  if secret(text) or scale == 0 then return end
  if instant then
    M.setName(text); M.pw = M.wantWidth(); mo.pt, mo.phase, mo.alpha, mo.pending = 1, 'still', 1, nil
    setNameAlpha(1); M.layoutApron(); return
  end
  if mo.phase == 'settle' and text == M.zone then mo.phase, mo.pending = 'still', nil; return end   -- flickered back
  if text == (mo.pending or M.zone) then return end
  mo.pending = text
  if mo.phase == 'still' then mo.phase, mo.settle = 'settle', 0.4
  elseif mo.phase == 'move' or mo.phase == 'in' then mo.phase, mo.tout, mo.a0, mo.started = 'out', 0, mo.alpha, false end
  wake()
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
  M.place(); M.shape(); M.fadeAll(); M.refade(); M.zoneText(); M.sweep(); hookBuffTip(); hookQuestRows()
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

-- /omamap debuffs (Bowgull 2026-11-28: "the first debuff is sitting a little bit high and it's clipping with my first buff,
-- which is my find herbs"): the debuff column (Edit Mode aura system, index 2) starts below the buff row instead of level
-- with it. Measured on his screen: buffs y 14-56 px with their timers; 64 px = 46 UI units (1 unit = 1.406 px at UI
-- scale 1, the -10 it had drew at 14 px). Saved in the active layout; a /reload draws it (and clears any taint).
M.DEBUFF_Y = -46
-- 2026-11-28, seen after the first move: a debuff's timer is drawn left of its icon and landed on the second buff row
-- (11 buffs wrap to two rows). The buff block moves 34 px left (24 units: offsetX -288 -> -312) so the timer has 42 px
-- of room; the debuff column can't go right (the minimap frame starts 12 px from it).
M.BUFF_X = -312
function M.debuffsBelowBuffs()
  if InCombatLockdown() then print('|cffc8c6b0OmaMap:|r not in a fight.'); return end
  local L = C_EditMode and C_EditMode.GetLayouts and C_EditMode.GetLayouts()
  local info = EditModeManagerFrame and EditModeManagerFrame.GetActiveLayoutInfo and EditModeManagerFrame:GetActiveLayoutInfo()
  if not (L and L.layouts and info) then print('|cffc8c6b0OmaMap:|r Edit Mode is not ready.'); return end
  local done = false
  for _, y in ipairs(L.layouts) do
    if y.layoutName == info.layoutName then
      for _, sy in ipairs(y.systems or {}) do
        if sy.system == 6 and sy.systemIndex == 2 and sy.anchorInfo then
          sy.isInDefaultPosition = false; sy.anchorInfo.offsetY = M.DEBUFF_Y; done = true
        elseif sy.system == 6 and sy.systemIndex == 1 and sy.anchorInfo then
          sy.isInDefaultPosition = false; sy.anchorInfo.offsetX = M.BUFF_X
        end
      end
    end
  end
  if not done then print('|cffc8c6b0OmaMap:|r no debuff frame in the layout ' .. tostring(info.layoutName) .. '.'); return end
  C_EditMode.SaveLayouts(L)
  print('|cffc8c6b0OmaMap:|r debuffs start under the buffs, buffs leave room for their timers. /reload to see it.')
end
SLASH_OMAMAP1 = '/omamap'
SlashCmdList.OMAMAP = function(msg)
  msg = (msg or ''):lower()
  if msg == 'sweep' then M.sweep(); return end
  if msg == 'debuffs' then M.debuffsBelowBuffs(); return end
  local la, lo = msg:match('^sun%s+(%-?[%d%.]+)%s+(%-?[%d%.]+)$')
  if la then
    la, lo = tonumber(la), tonumber(lo)
    if la and lo and la >= -66 and la <= 66 and lo >= -180 and lo <= 180 then
      OmaMapDB = OmaMapDB or {}; OmaMapDB.sun = { lat = la, lon = lo }; M.dayNight()
      local r, st = M.sunTimes(date('*t'), la, lo, M.utcOffset())
      print(('|cffc8c6b0OmaMap:|r the clock follows your sky: sunrise %d:%02d, sunset %d:%02d today.'):format(math.floor(r / 60), math.floor(r % 60), math.floor(st / 60), math.floor(st % 60)))
    end
    return
  end
  local n = 0; for _ in pairs(M.fades) do n = n + 1 end
  local hid = {}; for k in pairs(M.hidden) do hid[#hid + 1] = k end
  print(('|cffc8c6b0OmaMap %s:|r %s, %s, %d pieces faded, %s, apron ends %s from the top. Hidden buttons: %s'):format(
    M.version, M.down and ('stood down (' .. M.down .. ')') or 'on', M.masked and 'square' or 'shape not set', n,
    M.night and 'night' or 'day', M.bottom and ('%.0f'):format(M.bottom) or '?', #hid > 0 and table.concat(hid, ', ') or 'none'))
end
