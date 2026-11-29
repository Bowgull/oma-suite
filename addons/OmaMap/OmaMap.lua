-- OmaMap 0.6 (DECISIONS 2026-11-28, "final spec" + "clock palette 1" + "compatibility choices"; 0.5: sizes, clock v2,
-- new-buff tooltip spot; 0.6: clock housing + name plaque sized to the name, with motion; all approved 2026-11-28).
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
local M = { masked = false, fades = {}, hidden = {}, version = '0.8.1' }
OmaMap = M

local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local function secret(v) return issecretvalue and issecretvalue(v) end
local ART = 'Interface\\AddOns\\OmaMap\\art\\'
local FRIZ = 'Fonts\\FRIZQT__.TTF'

-- ---- the art's own measurements (art/layout.json, from export_game3.py). Units: 4K-art pixels, 556 = the map's width.
-- The textures are half that (1080p-native), so the game draws them about 1:1 on its 1080p screen.
-- 0.6 (Bowgull 2026-11-28, "Definitely the curve", name option "A"): the clock sits in its own housing that drops from the
-- bottom rail and stands on a name plaque sized to the name, so a short name gets a short plaque (Brill) and a long
-- one a long plaque. Both are drawn in three slices (left, stretching middle, right) so they can change width.
local MAPW = 556
local BASE = { x = -70, y = -66, w = 708, h = 708, tex = 1024 }
local HOUS = { x = 88, y = 594, w = 380, h = 92, left = 160, right = 160, shrink = 56, tw = 1024, th = 256 }
local PLQ = { y = 672, w = 794, h = 102, left = 44, right = 56, mid = 397, inset = 12, extra = 26, ph = 66, step = 34, wmax = 568, wmin = 120, namepad = 20, tw = 1024, th = 128 }
-- 0.7 (Bowgull 2026-11-28, "one shared unit"): the two concave step pieces that join the housing's sides to the base's top
local STEPS = { w = 44, h = 36, lx = -26, ly = -18, rx = -18, ry = -18, ru = 48, tw = 128, th = 64 }
local CELL = { w = 56, h = 82, cx = 2, cy = 2, colonX = 616, colonW = 17, tw = 1024, th = 256 }
local WINT = { w = 281, h = 109, rowh = 128, tw = 512, th = 512, left = 90, right = 40, mid0 = 150, mid1 = 154 }
local CLOCK = { w4 = 271, w3 = 215, h = 99, x = 278, y = 562, cw = 48, gap = 8, colon = 17, pad = 15, hw4 = 304, hw3 = 248, hb = 677 }
local NAME = { size = 38, cy = 709 }
local WOOD_RIGHT = 602
local function apronBottom() return CLOCK.hb + PLQ.ph end
M.layout = { base = BASE, housing = HOUS, plaque = PLQ, clock = CLOCK, name = NAME }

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
-- the plaque under the housing (the clock stands on it), the housing over it
local plaque, housing = {}, {}
for i = 1, 3 do plaque[i] = tex(wood, 'BORDER', 0, 'plaque', true); housing[i] = tex(wood, 'BORDER', 1, 'housing', true) end
local steps = { tex(wood, 'BORDER', 2, 'steps', true), tex(wood, 'BORDER', 2, 'steps', true) }
steps[1]:SetTexCoord(0, STEPS.w / STEPS.tw, 0, STEPS.h / STEPS.th)
steps[2]:SetTexCoord(STEPS.ru / STEPS.tw, (STEPS.ru + STEPS.w) / STEPS.tw, 0, STEPS.h / STEPS.th)
M.steps = steps
-- the clock window in three slices, back under the cards and front over them
local back, front = {}, {}
for i = 1, 3 do back[i] = tex(face, 'BACKGROUND', 0, 'window', true); front[i] = tex(face, 'OVERLAY', 1, 'window', true) end
local cards = {}
for i = 1, 4 do cards[i] = tex(face, 'ARTWORK', 0, 'cards', true) end
local colon = tex(face, 'ARTWORK', 0, 'cards', true)
M.cards, M.colon, M.back, M.front, M.plaque, M.housing = cards, colon, back, front, plaque, housing

-- the name, engraved in silver, matching mockup A (Bowgull 2026-11-28: "this also doesn't line up with the mockups"):
--   * the cut: a dark copy one screen pixel below;
--   * a gilt glint: a warm gold copy one pixel up-left, showing only along the top-left edges where the light catches;
--   * the silver itself in five horizontal bands, bright at the top to warm grey at the bottom (the game cannot shade a
--     line of text, so each band is the same text clipped to a fifth of its height).
-- Everything on whole screen pixels: the minimap is drawn ~1.4x its own units, so a "1 unit" offset was 1.4 px and
-- smeared the letters.
local cut = face:CreateFontString(nil, 'OVERLAY', nil, 2)
local glint = face:CreateFontString(nil, 'OVERLAY', nil, 3)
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
  local hw = HOUS.w - HOUS.shrink * (1 - g)
  slices(housing, HOUS.tw, HOUS.th, 0, 0, HOUS.w, HOUS.h, HOUS.left, HOUS.right, HOUS.w / 2 - 2, CLOCK.x - hw / 2, HOUS.y, hw)
  -- the step pieces ride the housing's outer corners, so its sides always curve into the base's top
  local ho = M.housingWidth()
  M.stepAlpha()
  at(steps[1], CLOCK.x - ho / 2 + STEPS.lx, CLOCK.hb + STEPS.ly, STEPS.w, STEPS.h)
  at(steps[2], CLOCK.x + ho / 2 + STEPS.rx, CLOCK.hb + STEPS.ry, STEPS.w, STEPS.h)
  -- the base hugs the name and is never narrower than the housing; while the clock grows or shrinks it follows
  if M.motion and M.motion.phase == 'still' and scale > 0 then local w = M.wantWidth(); if math.abs(w - M.pw) > 0.01 then M.pw = w; M.layoutPlaque() end end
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

-- ---- the plaque: its width follows the name
M.pw = PLQ.wmin
function M.housingWidth() return CLOCK.hw3 + (CLOCK.hw4 - CLOCK.hw3) * (M.grow or 0) end
-- 0.7.1 (Bowgull 2026-11-28, sheet 52 approved): the base hugs the name again (the zone-name study: text + 20 a side),
-- never narrower than the housing above it. The step pieces show only as far as the base reaches past the housing:
-- full at a whole step, gone when the base is flush (short names), so the unit reads as one carved block either way.
function M.stepAlpha()
  local lip = (M.pw - M.housingWidth()) / 2
  local a = math.max(0, math.min(1, (lip - 6) / (PLQ.step - 6)))
  steps[1]:SetAlpha(a); steps[2]:SetAlpha(a)
end
function M.layoutPlaque()
  if scale == 0 then return end
  M.stepAlpha()
  slices(plaque, PLQ.tw, PLQ.th, 0, 0, PLQ.w, PLQ.h, PLQ.left, PLQ.right, PLQ.mid, CLOCK.x - M.pw / 2 - PLQ.inset, PLQ.y, M.pw + PLQ.inset + PLQ.extra)
end

-- ---- motion (Bowgull 2026-11-28: "applying absolutely every single smooth motion principle"). One OnUpdate on our own
-- frame, running only while something moves:
--   * the clock housing grows to four cards soft (0.45 s ease-out) and shrinks quicker (0.3 s ease-in);
--   * a zone change waits 0.4 s for the zone to settle (doorways and borders flicker), then the old name leaves quick
--     (0.12 s ease-in), the plaque's width glides on a critically damped spring (lands in ~0.35 s, never overshoots),
--     and the new name arrives soft (0.22 s ease-out) once the plaque is within 3 art px; then the words hold still;
--   * a new zone mid-move retargets the spring from where it is and how fast it is going: no jump, no restart.
local OMEGA = 14
local mo = { g0 = 0, g1 = 0, gt = 1, gdur = 0.45, target = PLQ.wmin, v = 0, phase = 'still', alpha = 1, settle = 0, pending = nil }
M.motion = mo
local function setNameAlpha(a) for _, fs in ipairs(NAMES) do fs:SetAlpha(a) end end
local step
local function wake() face:SetScript('OnUpdate', step) end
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
    if mo.settle <= 0 then mo.phase = 'out' end
    busy = true
  end
  if mo.phase == 'out' then
    mo.alpha = math.max(0, mo.alpha - dt / 0.12); setNameAlpha(mo.alpha ^ 2)
    if mo.alpha <= 0 then M.setName(mo.pending); mo.phase = 'move'; mo.target = M.wantWidth() end
    busy = true
  end
  if mo.phase == 'move' or mo.phase == 'in' then
    local x = M.pw - mo.target
    mo.v = mo.v + (-OMEGA * OMEGA * x - 2 * OMEGA * mo.v) * dt
    M.pw = M.pw + mo.v * dt; M.layoutPlaque()
    if mo.phase == 'move' and math.abs(M.pw - mo.target) < 3 then mo.phase = 'in'; mo.tin = 0 end
    if mo.phase == 'in' then
      mo.tin = mo.tin + dt; local k = math.min(1, mo.tin / 0.22); mo.alpha = 1 - (1 - k) ^ 3; setNameAlpha(mo.alpha)
      if k >= 1 and math.abs(M.pw - mo.target) < 0.5 and math.abs(mo.v) < 2 then
        M.pw, mo.v = mo.target, 0; M.layoutPlaque(); mo.phase = 'still'
      end
    end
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

-- the name at its size; long ones shrink a little, never below 80 %
function M.setName(text)
  if scale == 0 or not text then return end
  local size = snap(px(NAME.size))
  setFont(size); for _, fs in ipairs(NAMES) do fs:SetWidth(0); fs:SetText(text) end
  local maxw = px(PLQ.wmax - 2 * PLQ.namepad + 6)
  local tries = 0
  while name:GetStringWidth() > maxw and tries < 3 do size = size - onePixel(); setFont(size); tries = tries + 1 end
  M.zone, M.nameSize = text, size
  M.layoutBands()
end
function M.wantWidth()
  local w = (name:GetStringWidth() or 0) / math.max(scale, 0.0001) + 2 * PLQ.namepad
  return math.min(PLQ.wmax, math.max(PLQ.wmin, M.housingWidth() + 4, w))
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
    b.clip:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', nx - px(PLQ.wmax / 2), -y0)
    b.clip:SetPoint('BOTTOMRIGHT', Minimap, 'TOPLEFT', nx + px(PLQ.wmax / 2), -y1)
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
local function hookBuffTip()
  local t = rawget(_G, 'BuffFrameTooltip')
  if t and not M.tipHooked and hooksecurefunc then
    M.tipHooked = true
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

-- ---- clock: local time, 12-hour, no AM/PM, changes at once on the minute
local BLANK = 10
local function cardCoords(t, digit, night)
  local row = night and 1 or 0
  t:SetTexCoord(digit * CELL.w / CELL.tw, (digit + 1) * CELL.w / CELL.tw, row * CELL.h / CELL.th, (row + 1) * CELL.h / CELL.th)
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
  local first = shown == nil or force
  shown = key
  local d = { M.digits(t.hour, t.min) }
  for i = 1, 4 do cardCoords(cards[i], d[i], night) end
  local row = night and 1 or 0
  colon:SetTexCoord(CELL.colonX / CELL.tw, (CELL.colonX + CELL.colonW) / CELL.tw, row * CELL.h / CELL.th, (row + 1) * CELL.h / CELL.th)
  M.time = d
  M.setGrow(d[1] == BLANK and 0 or 1, first)
  if first then M.layoutClock() end
end
function M.dayNight(isDay)
  if isDay == nil or secret(isDay) then M.night = M.isNight() else M.night = not isDay end
  M.clock(true)
end

-- ---- the name: the subzone, else the zone. instant at login; on a zone change the motion above
function M.zoneText(instant)
  local text = GetMinimapZoneText and GetMinimapZoneText() or ''
  if secret(text) or scale == 0 then return end
  if instant then
    M.setName(text); M.pw = M.wantWidth(); mo.target, mo.v, mo.phase, mo.alpha = M.pw, 0, 'still', 1
    setNameAlpha(1); M.layoutPlaque(); return
  end
  if mo.phase == 'settle' and text == M.zone then mo.phase, mo.pending = 'still', nil; return end   -- flickered back
  if text == (mo.pending or M.zone) then return end
  mo.pending = text
  if mo.phase == 'still' or mo.phase == 'in' then mo.phase, mo.settle = 'settle', 0.4
  elseif mo.phase == 'move' then mo.phase, mo.alpha = 'out', 0 end     -- mid-glide: the spring keeps its speed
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
  M.place(); M.shape(); M.fadeAll(); M.refade(); M.zoneText(); M.sweep(); hookBuffTip()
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
  local n = 0; for _ in pairs(M.fades) do n = n + 1 end
  local hid = {}; for k in pairs(M.hidden) do hid[#hid + 1] = k end
  print(('|cffc8c6b0OmaMap %s:|r %s, %s, %d pieces faded, %s, apron ends %s from the top. Hidden buttons: %s'):format(
    M.version, M.down and ('stood down (' .. M.down .. ')') or 'on', M.masked and 'square' or 'shape not set', n,
    M.night and 'night' or 'day', M.bottom and ('%.0f'):format(M.bottom) or '?', #hid > 0 and table.concat(hid, ', ') or 'none'))
end
