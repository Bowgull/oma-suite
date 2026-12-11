-- OmaMap mail sign (0.8.1). Default: the game's envelope, lifted 3 px off the frame (see 'which mail sign' below).
-- Parked option, the mail bat (0.8.0 test, Bowgull 2026-11-28: "Yeah, looks good", mockups 54-omamap-mail/round2).
-- When mail arrives, a Forsaken messenger bat climbs up from behind the frame's top rail, lands with its wings open,
-- folds them, hooks its claws over the edge and holds a sealed letter in its fangs. Its eyes and the amber seal light
-- up and breathe twice, then everything holds still. Rarely: a blink, a jostle of the letter, a head tilt, an ear
-- twitch. When the mail is read (opening a mailbox) it drops back down. The game's envelope is faded while it is on.
--
-- Safety, same rules as the rest of OmaMap: our own frames only, created bare and then parented, unnamed, no mouse.
-- The game's mail icon is faded by an Alpha animation of OUR frame aimed at it (OmaMap.fades), never SetAlpha/Hide.
-- All motion is AnimationGroups on our own textures, plus a few C_Timer swaps of our own texture coords. Nothing runs
-- while it waits. Art: art/mailbat.tga (Gemini, cut in mockups/.../round2/export_game.py; a new file needs a full
-- game restart, not just /reload).
--   /omamap mail       status          /omamap mail envelope | game
--   /omamap bat on | off | test       (test plays the bat's arrival now; leaves after 15 s if no mail)
local M = OmaMap
if not M then return end
local B = { shown = false, known = false, gen = 0 }
M.bat = B

local TEX = 'Interface\\AddOns\\OmaMap\\art\\mailbat'
local TW, TH, CW, CH = 1024, 512, 256, 160
local LEDGE = 132                                    -- the ledge line inside a cell (texture px)
local U = 257.6 / 256                                -- OmaMap art units per texture px
local CX, LEDGE_U = 163.3, -40                       -- bat centre and its ledge (the rail's silver edge + 3 px), art units
local X0, Y0 = CX - CW / 2 * U, LEDGE_U - LEDGE * U  -- the cell's top-left, art units from the map's top-left
local BITE, CHIN = { 130.68, 111.47 }, { 128.45, 119.95 }
local EYES, SEAL = { { 111.04, 93.62 }, { 148.08, 93.62 } }, { 140.05, 129.77 }
local POSE = { rest = 0, blink = 1, ear = 2, land = 3 }
local HIDE_U = (LEDGE - 20) * U                      -- how far down it starts: fully behind the rail
B.layout = { x0 = X0, y0 = Y0, cw = CW * U, ch = CH * U }

local function bare(kind, parent) local f = CreateFrame(kind or 'Frame'); if parent then f:SetParent(parent) end; return f end
local function secret(v) return issecretvalue and issecretvalue(v) end
local scale = 0
local function px(v) return v * scale end
local function cellCoords(t, col, row)
  t:SetTexCoord(col * CW / TW, (col + 1) * CW / TW, row * CH / TH, (row + 1) * CH / TH)
end
local function moving(t) if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end end

-- the body lives in a clip frame whose bottom is the ledge, under OmaMap's wood, so the frame hides it and it can
-- never show over the map while it climbs
local clip = bare('Frame', Minimap); clip:EnableMouse(false); if clip.SetClipsChildren then clip:SetClipsChildren(true) end
local inner = bare('Frame', clip); inner:EnableMouse(false)
local body = inner:CreateTexture(nil, 'ARTWORK'); body:SetTexture(TEX); moving(body); body:SetAllPoints(inner)
-- in front of the wood: the claws and chest tuft, the letter, and the light
local front = bare('Frame', Minimap); front:EnableMouse(false)
local claws = front:CreateTexture(nil, 'ARTWORK', nil, 1); claws:SetTexture(TEX); moving(claws)
local letter = front:CreateTexture(nil, 'ARTWORK', nil, 2); letter:SetTexture(TEX); moving(letter); cellCoords(letter, 0, 2)
local function glow(layer, sub, r, g, b)
  local t = front:CreateTexture(nil, layer, nil, sub); t:SetTexture(TEX); t:SetBlendMode('ADD'); moving(t)
  t:SetTexCoord(CW / TW, (CW + 128) / TW, 2 * CH / TH, (2 * CH + 128) / TH); t:SetVertexColor(r, g, b); t:SetAlpha(0); return t
end
local spill = glow('BORDER', 0, 0.94, 0.48, 0.17)    -- warm light from the seal on the wood under it
local seal = glow('OVERLAY', 0, 0.94, 0.48, 0.17)
local sealHot = glow('OVERLAY', 1, 1, 0.88, 0.63)
local glint = glow('OVERLAY', 2, 1, 0.94, 0.78)
local eye1, eye2 = glow('OVERLAY', 0, 1, 0.67, 0.27), glow('OVERLAY', 0, 1, 0.67, 0.27)
local LIGHTS = { spill, seal, sealHot, eye1, eye2 }
B.clip, B.inner, B.body, B.front, B.claws, B.letter, B.lights = clip, inner, body, front, claws, letter, LIGHTS
clip:Hide(); front:Hide()

local function setPose(p)
  B.pose = p; cellCoords(body, POSE[p], 0); cellCoords(claws, p == 'blink' and 0 or POSE[p], 1)
end
setPose('rest')

-- ---- placement (art units -> the minimap's own units; follows OmaMap's frame)
local function at(t, x, y, w, h)
  t:ClearAllPoints(); t:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(x), -px(y)); t:SetSize(px(w), px(h))
end
local function lightAt(t, cx, cy, r)
  t:ClearAllPoints(); t:SetPoint('CENTER', Minimap, 'TOPLEFT', px(X0 + cx * U), -px(Y0 + cy * U)); t:SetSize(px(r * 2 * U), px(r * 2 * U))
end
function B.place()
  local w = Minimap:GetWidth()
  if not w or secret(w) or w <= 0 then return end
  scale = w / 556
  local lvl = Minimap:GetFrameLevel() or 3
  clip:SetFrameLevel(lvl); inner:SetFrameLevel(lvl); front:SetFrameLevel(lvl + 3)
  clip:ClearAllPoints()
  clip:SetPoint('TOPLEFT', Minimap, 'TOPLEFT', px(X0), -px(Y0 - 60))
  clip:SetPoint('BOTTOMRIGHT', Minimap, 'TOPLEFT', px(X0 + CW * U), -px(LEDGE_U))
  at(inner, X0, Y0, CW * U, CH * U)
  front:ClearAllPoints(); front:SetAllPoints(Minimap)
  at(claws, X0, Y0, CW * U, CH * U); at(letter, X0, Y0, CW * U, CH * U)
  lightAt(spill, SEAL[1], SEAL[2] + 10, 34); lightAt(seal, SEAL[1], SEAL[2], 9); lightAt(sealHot, SEAL[1], SEAL[2], 3.5)
  lightAt(glint, SEAL[1], SEAL[2], 8); lightAt(eye1, EYES[1][1], EYES[1][2], 4.5); lightAt(eye2, EYES[2][1], EYES[2][2], 4.5)
  B.buildAnims()
end

-- ---- animations (rebuilt on placement, because offsets are in the minimap's units)
local A = {}
B.anims = A
local function group(region, final) local g = region:CreateAnimationGroup(); if final then g:SetToFinalAlpha(true) end; return g end
local measure = {}                                   -- offsets are in the minimap's units: re-set on every placement
local function add(g, kind, order, dur, smooth, set)
  local a = g:CreateAnimation(kind); a:SetOrder(order); a:SetDuration(dur); if smooth then a:SetSmoothing(smooth) end
  set(a); measure[#measure + 1] = function() set(a) end; return a
end
local function rotation(g, order, dur, deg, origin, smooth)
  return add(g, 'Rotation', order, dur, smooth or 'IN_OUT', function(a)
    a:SetDegrees(deg); a:SetOrigin('TOPLEFT', px(origin[1] * U), -px(origin[2] * U)) end)
end
function B.buildAnims()
  if A.rise then for _, m in ipairs(measure) do m() end; return end
  local function h() return px(HIDE_U) end
  -- climb: start behind the rail, rise 0.45 s with a soft landing (motion.md: arriving)
  A.rise = group(inner)
  add(A.rise, 'Translation', 1, 0, nil, function(a) a:SetOffset(0, -h()) end)
  add(A.rise, 'Translation', 2, 0.45, 'OUT', function(a) a:SetOffset(0, h()) end)
  -- leave: drop behind the rail in 0.2 s (leaving is quicker than arriving)
  A.drop = group(inner)
  add(A.drop, 'Translation', 1, 0.2, 'IN', function(a) a:SetOffset(0, -h()) end)
  A.drop:SetScript('OnFinished', function() clip:Hide(); B.shown = false end)
  A.frontOut = group(front, true)
  add(A.frontOut, 'Alpha', 1, 0.08, 'IN', function(a) a:SetFromAlpha(1); a:SetToAlpha(0) end)
  A.frontOut:SetScript('OnFinished', function() front:Hide(); front:SetAlpha(1) end)
  -- the claws and letter come in front as it lands
  A.frontIn = group(front, true)
  add(A.frontIn, 'Alpha', 1, 0.08, 'OUT', function(a) a:SetFromAlpha(0); a:SetToAlpha(1) end)
  -- the letter swings in its fangs and settles (a damped pendulum, angles add up to 0)
  A.swing = group(letter)
  local sw = { { 0.12, 7 }, { 0.24, -11 }, { 0.22, 7 }, { 0.2, -4 }, { 0.18, 1 } }
  for i, s in ipairs(sw) do rotation(A.swing, i, s[1], s[2], BITE, i == 1 and 'OUT' or 'IN_OUT') end
  -- jostle: two quick head shakes, the letter flaps after them
  A.shake = group(body)
  local sh = { { 0.09, 3 }, { 0.16, -6 }, { 0.15, 5 }, { 0.13, -3 }, { 0.1, 1 } }
  for i, s in ipairs(sh) do rotation(A.shake, i, s[1], s[2], CHIN) end
  A.flap = group(letter)
  local fl = { { 0.08, 0 }, { 0.12, 5 }, { 0.18, -9 }, { 0.17, 7 }, { 0.15, -4 }, { 0.14, 1 } }
  for i, s in ipairs(fl) do rotation(A.flap, i, s[1], s[2], BITE) end
  -- curious head tilt: over 0.4 s, hold, back 0.4 s; the letter turns with the head (same pivot)
  A.tilt, A.tiltL = group(body), group(letter)
  for _, g in ipairs({ A.tilt, A.tiltL }) do
    rotation(g, 1, 0.4, 6, CHIN); rotation(g, 2, 1.2, 0, CHIN); rotation(g, 3, 0.4, -6, CHIN)
  end
  -- light: in over 0.3 s, two breaths of 2.4 s (1 -> 0.6 -> 1), then hold at 0.8 (motion.md: loops end with meaning)
  A.light = {}
  for i, t in ipairs(LIGHTS) do
    local g = group(t, true); A.light[i] = g
    add(g, 'Alpha', 1, 0.3, 'OUT', function(a) a:SetFromAlpha(0); a:SetToAlpha(1) end)
    for k = 0, 1 do
      add(g, 'Alpha', 2 + k * 2, 1.2, 'IN_OUT', function(a) a:SetFromAlpha(1); a:SetToAlpha(0.6) end)
      add(g, 'Alpha', 3 + k * 2, 1.2, 'IN_OUT', function(a) a:SetFromAlpha(0.6); a:SetToAlpha(1) end)
    end
    add(g, 'Alpha', 6, 0.5, 'IN_OUT', function(a) a:SetFromAlpha(1); a:SetToAlpha(0.8) end)
  end
  -- one glint across the seal as the light comes on
  A.glint = group(glint, true)
  add(A.glint, 'Alpha', 1, 0.25, 'OUT', function(a) a:SetFromAlpha(0); a:SetToAlpha(0.9) end)
  add(A.glint, 'Scale', 1, 0.5, 'OUT', function(a) a:SetScaleFrom(0.4, 0.4); a:SetScaleTo(1.4, 1.4) end)
  add(A.glint, 'Alpha', 2, 0.25, 'IN', function(a) a:SetFromAlpha(0.9); a:SetToAlpha(0) end)
end

-- ---- what it does
local function lights(on)
  for i, t in ipairs(LIGHTS) do
    local g = A.light and A.light[i]
    if on == 'play' and g then t:SetAlpha(0); g:Stop(); g:Play()
    elseif on == 'still' then if g then g:Stop() end; t:SetAlpha(0.8)
    else if g then g:Stop() end; t:SetAlpha(0) end
  end
end
local function later(sec, fn)
  local gen = B.gen
  C_Timer.After(sec, function() if B.gen == gen and B.shown then fn() end end)
end
local IDLE = {
  blink = { 45, 90, function() setPose('blink'); later(0.12, function() setPose('rest') end) end },
  jostle = { 60, 120, function() A.shake:Play(); A.flap:Play() end },
  tilt = { 180, 300, function() A.tilt:Play(); A.tiltL:Play() end },
  ear = { 180, 360, function() setPose('ear'); later(0.3, function() setPose('rest') end) end },
}
B.IDLE = IDLE
local function idle(name)
  local e = IDLE[name]
  later(e[1] + math.random() * (e[2] - e[1]), function() e[3](); idle(name) end)
end
local function startIdle() for n in pairs(IDLE) do idle(n) end end

function B.arrive()                                  -- mail went from none to some: the whole moment
  if M.down or scale == 0 then return end
  B.gen = B.gen + 1; B.shown = true
  A.drop:Stop(); A.frontOut:Stop()
  setPose('rest'); clip:Show(); front:SetAlpha(0); front:Hide(); lights('off')
  A.rise:Play()
  later(0.2, function() setPose('land') end)
  later(0.5, function()
    setPose('rest'); front:Show(); A.frontIn:Play(); A.swing:Play(); lights('play'); A.glint:Play()
  end)
  later(1.0, startIdle)
end
function B.rest()                                    -- mail already waiting at login: simply there, no climb
  if M.down or scale == 0 then return end
  B.gen = B.gen + 1; B.shown = true
  setPose('rest'); clip:Show(); front:Show(); front:SetAlpha(1); lights('still')
  startIdle()
end
function B.leave()                                   -- mail read
  if not B.shown then return end
  B.gen = B.gen + 1
  for _, g in pairs(A) do if type(g) == 'table' and g.Stop and g ~= A.drop and g ~= A.frontOut then g:Stop() end end
  lights('off'); A.frontOut:Play(); A.drop:Play()
end

-- ---- the game's envelope: faded while the bat is on (an Alpha animation of OUR frame aimed at it)
local function mailFrame() local c = rawget(_G, 'MinimapCluster'); return c and c.IndicatorFrame and c.IndicatorFrame.MailFrame end
function B.fadeEnvelope(on)
  local mf = mailFrame()
  if not mf then return end
  local g = M.fades[mf]
  if on and not g and not M.down then
    pcall(function()
      if mf.IsForbidden and mf:IsForbidden() then return end
      local fg = M.frame:CreateAnimationGroup()
      local a = fg:CreateAnimation('Alpha'); a:SetTarget(mf); a:SetFromAlpha(0); a:SetToAlpha(0); a:SetDuration(3600)
      fg:SetLooping('REPEAT'); fg:Play(); M.fades[mf] = fg
    end)
  elseif not on and g then
    g:Stop(); M.fades[mf] = nil
  end
end

-- ---- which mail sign (Bowgull 2026-11-28, after seeing the bat in game: "it's too busy ... go back to the old way
-- with just what we had before and just give it a little bit more separation from the frame", then option "a"):
--   'envelope' (default): the game's own envelope picture, drawn by OmaMap 3 px higher than the game puts it, so it
--                         sits clear of the frame's silver edge. No motion: it appears with mail and goes when read.
--   'bat'               : the parked mail bat (/omamap bat on).
--   'game'              : the game's envelope itself, nothing of ours (/omamap mail game).
local ENV = { atlas = 'ui-hud-minimap-mail-icon', x = 72.7, y = -88.3 - 6.0, w = 74.5, h = 44.3 }   -- art units; 6 u = 3 px
local envF = bare('Frame', Minimap); envF:EnableMouse(false)
local env = envF:CreateTexture(nil, 'ARTWORK')
-- the atlas must exist (several retail atlases do not draw on Forever); without it we fall back to the game's envelope
local ok, info = pcall(function() return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ENV.atlas) end)
B.envAtlas = ok and info and true or false
if B.envAtlas then env:SetAtlas(ENV.atlas, false) end
env:Hide()
B.env = env
local function style()
  local s = OmaMapDB and OmaMapDB.mailStyle
  if s == 'bat' or s == 'game' then return s end
  return B.envAtlas and 'envelope' or 'game'
end
B.style = style
local function hasMail()
  local ok, v = pcall(HasNewMail)
  if not ok or secret(v) then return nil end
  return v and true or false
end
local function placeEnvelope()
  if scale == 0 then return end
  envF:ClearAllPoints(); envF:SetAllPoints(Minimap); envF:SetFrameLevel((Minimap:GetFrameLevel() or 3) + 3)
  at(env, ENV.x, ENV.y, ENV.w, ENV.h)
end
function B.check()
  if M.down then return end
  local st = style()
  local has = hasMail()
  if has == nil then return end
  if st == 'envelope' then
    env:SetShown(has); B.known = true; return
  end
  env:Hide()
  if st ~= 'bat' then return end
  -- mail the server reports in the first seconds after login was already waiting: show it resting, no climb
  local early = B.loginAt and GetTime() - B.loginAt < 10
  if not B.known or (early and has and not B.shown) then
    B.known = true
    if has and not B.shown then B.rest() end
    return
  end
  if has and not B.shown then B.arrive() elseif not has and B.shown then B.leave() end
end
local function apply()                                -- switch styles cleanly
  local st = style()
  if st ~= 'bat' and B.shown then B.leave() end
  B.fadeEnvelope(st ~= 'game')
  B.known = false; B.check()
end

-- ---- events: our own frame
local ev = bare('Frame')
for _, e in ipairs({ 'PLAYER_LOGIN', 'PLAYER_ENTERING_WORLD', 'UPDATE_PENDING_MAIL' }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript('OnEvent', function(_, e)
  if M.down then return end
  if e == 'PLAYER_ENTERING_WORLD' and not B.loginAt then B.loginAt = GetTime() end
  if e == 'PLAYER_LOGIN' then
    OmaMapDB = OmaMapDB or {}
    B.place(); B.fadeEnvelope(style() ~= 'game')
    return
  end
  B.check()
end)
-- follow OmaMap when it places its frame (size or scale changes)
local place = M.place
function M.place() place(); if not M.down then B.place(); placeEnvelope() end end

local function say(s) print('|cffc8c6b0OmaMap:|r ' .. s) end
function B.slash(cmd, arg)
  OmaMapDB = OmaMapDB or {}
  if cmd == 'bat' and arg == 'on' then OmaMapDB.mailStyle = 'bat'; apply(); say('mail bat on.')
  elseif cmd == 'bat' and arg == 'off' then OmaMapDB.mailStyle = 'envelope'; apply(); say('mail bat off, the envelope is back (lifted off the frame).')
  elseif cmd == 'mail' and arg == 'game' then OmaMapDB.mailStyle = 'game'; apply(); say('the game\'s own envelope, untouched.')
  elseif cmd == 'mail' and arg == 'envelope' then OmaMapDB.mailStyle = 'envelope'; apply(); say('the envelope, lifted off the frame.')
  elseif cmd == 'bat' and arg == 'test' then
    if style() ~= 'bat' then say('the mail bat is parked (/omamap bat on).'); return end
    B.leave(); C_Timer.After(0.3, function()
      B.arrive()
      local gen = B.gen
      C_Timer.After(15, function() if B.gen ~= gen then return end; if not hasMail() then B.leave() end end)
    end)
  else
    say(('mail sign: %s, new mail: %s. /omamap mail envelope | game, /omamap bat on | off | test'):format(style(), tostring(hasMail())))
  end
end
local slash = SlashCmdList.OMAMAP
SlashCmdList.OMAMAP = function(msg)
  local cmd, arg = (msg or ''):lower():match('^(%a+)%s*(%S*)')
  if cmd == 'bat' or cmd == 'mail' then B.slash(cmd, arg); return end
  slash(msg)
end
