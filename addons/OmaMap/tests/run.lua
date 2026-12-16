-- Offline tests for OmaMap:  luajit tests/run.lua   (from the OmaMap folder)
-- The game's frames are fakes that record every call made on them, so a test fails if OmaMap ever sets something on
-- a game frame other than the one accepted change (the minimap's mask).
local tests, calls = {}, {}
local function recorder(name, getters)
  return setmetatable({}, { __index = function(_, k)
    if getters and getters[k] then return getters[k] end
    if k:match('^Is') or k:match('^Get') then return function() return nil end end   -- reads are fine
    return function(_, ...) calls[#calls + 1] = name .. ':' .. k; return nil end
  end })
end
local function own(extra)                              -- our own widgets (and other add-ons' buttons): accept anything
  local o = { pts = {}, children = {}, text = '', size = 10 }
  for k, v in pairs(extra or {}) do o[k] = v end
  return setmetatable(o, { __index = function(t, k)
    if k == 'SetPoint' then return function(_, ...) t.pts[#t.pts + 1] = { ... } end end
    if k == 'ClearAllPoints' then return function() t.pts = {} end end
    if k:match('^Create') then return function() local c = own(); t.children[#t.children + 1] = c; return c end end
    if k == 'IsPlaying' then return function() return t.playing end end
    if k == 'Play' then return function() t.playing = true end end
    if k == 'Stop' then return function() t.playing = false end end
    if k == 'Show' then return function() t.shown = true end end
    if k == 'Hide' then return function() t.shown = false end end
    if k == 'IsShown' then return function() return t.shown == true end end
    if k == 'SetShown' then return function(_, v) t.shown = v and true or false end end
    if k == 'SetTexCoord' then return function(_, ...) t.coords = { ... } end end
    if k == 'SetSize' then return function(_, w, h) t.w, t.h = w, h end end
    if k == 'SetAlpha' then return function(_, a) t.alpha = a end end
    if k == 'SetScript' then return function(_, n, fn) t[n] = fn end end
    if k == 'SetWidth' then return function(_, w) t.w = w end end
    if k == 'SetText' then return function(_, s) t.text = s end end
    if k == 'SetFont' then return function(_, _, s) t.size = s; return true end end
    if k == 'GetStringWidth' then return function() return #t.text * t.size * (TEST_WIDE and 0.9 or 0.45) end end
    if k == 'GetName' then return function() return t.name end end
    return function() end
  end })
end
local frames, hooks, combat, timers, W, kids
local function world(opts)
  opts = opts or {}
  calls, frames, hooks, combat, timers, kids = {}, {}, {}, false, {}, {}
  _G.Minimap = recorder('Minimap', { GetWidth = function() return 198 end, GetFrameLevel = function() return 3 end,
    GetTop = function() return 1033 end, GetEffectiveScale = function() return 1 end,
    GetChildren = function() return unpack(kids) end,
    HookScript = function(_, e, fn) hooks['Minimap.' .. e] = fn end })
  _G.UIParent = { GetTop = function() return 1080 end, GetEffectiveScale = function() return 1 end }
  _G.MinimapCompassTexture = recorder('MinimapCompassTexture')
  _G.GameTimeFrame = recorder('GameTimeFrame')
  _G.AddonCompartmentFrame = recorder('AddonCompartmentFrame')
  _G.TimeManagerClockButton = opts.noClock and nil or recorder('TimeManagerClockButton')
  _G.MinimapCluster = { UpdateMinimapConfig = function() end, DielFrame = recorder('DielFrame'),
    ZoneTextButton = recorder('ZoneTextButton'), Tracking = recorder('Tracking'),
    MinimapContainer = { PlayerCoords = recorder('PlayerCoords') }, IndicatorFrame = { MailFrame = recorder('MailFrame') } }
  W = { zone = 'Ruins of Lordaeron', day = true, now = { hour = 14, min = 7 } }
  _G.GetMinimapZoneText = function() return W.zone end
  _G.C_DateAndTime = { IsDayTime = function() return W.day end }
  _G.date = function(f) if f == '*t' then return W.now end; if f == '!*t' then return W.utc or W.now end; if f == '%H' then return tostring(W.now.hour) end; return '2026-11-28 12:00' end
  _G.print = function(s) W.printed = (W.printed or '') .. s .. '\n' end
  _G.SlashCmdList = {}
  _G.CreateFrame = function() local f = own(); f.ev = {}; f.RegisterEvent = function(s, e) s.ev[e] = true end
    f.SetScript = function(s, k, fn) s[k] = fn end; frames[#frames + 1] = f; return f end
  _G.InCombatLockdown = function() return combat end
  _G.hooksecurefunc = function(t, name, fn) hooks[(t == MinimapCluster and 'Cluster.' or '') .. name] = fn end
  _G.C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = (W and W.clock or 0) + (d or 0), fn = fn } end, NewTicker = function(_, fn) W.tick = fn; return {} end }
  _G.GetMinimapShape = nil; _G.issecretvalue = nil; _G.OmaMap = nil; _G.OmaMapDB = nil
  _G.LeaPlusDB = opts.lea; _G.BetterBlizzFramesDB = opts.bbf
  W.mail, W.t, W.clock = false, 100, 0
  _G.HasNewMail = function() return W.mail end
  _G.C_Texture = { GetAtlasInfo = function(n) if n == 'ui-hud-minimap-mail-icon' and not opts.noAtlas then return { width = 32 } end end }
  _G.GetTime = function() return W.t end
  _G.SlashCmdList = SlashCmdList
  dofile('OmaMap.lua'); dofile('Mail.lua')
end
local function fire(e, arg) for _, f in ipairs(frames) do if f.ev[e] and f.OnEvent then f:OnEvent(e, arg) end end end
local function ok(v, m) if not v then error(m or 'expected true', 2) end end
local function eq(a, b, m) if a ~= b then error((m or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end end
local function near(a, b, m) if math.abs(a - b) > 0.01 then error((m or '') .. ': expected ' .. b .. ', got ' .. a, 2) end end
local function only(allowed)
  for _, c in ipairs(calls) do if not allowed[c] then error('touched a game frame: ' .. c, 2) end end
end
local function faded(region) return OmaMap.fades[region] ~= nil end
local S = 198 / 556

tests['login: art placed to the mockup, square mask, game pieces faded by our animations only'] = function()
  world(); fire('PLAYER_LOGIN')
  local p = OmaMap.base.pts[1]
  eq(p[1], 'TOPLEFT'); near(p[4], -70 * S, 'frame starts 70 art px left of the map'); near(p[5], 66 * S, 'and 66 above')
  near(OmaMap.base.w, 708 * S, 'width'); near(OmaMap.base.h, 708 * S, 'height')
  eq(OmaMap.masked, true, 'mask set')
  local n = 0; for _ in pairs(OmaMap.fades) do n = n + 1 end
  eq(n, 9, 'ring, sun, coordinates, zone bar, tracking, calendar, game clock, the 7 menu, and the game envelope (ours is drawn clear of the frame)')
  ok(faded(TimeManagerClockButton), 'game clock faded'); ok(faded(MinimapCluster.IndicatorFrame.MailFrame), 'envelope faded by our animation')
  only({ ['Minimap:SetMaskTexture'] = true })
  eq(GetMinimapShape(), 'SQUARE', 'pins and buttons told the shape')
end
tests['the game clock loads later: faded when Blizzard_TimeManager loads'] = function()
  world({ noClock = true }); fire('PLAYER_LOGIN')
  _G.TimeManagerClockButton = recorder('TimeManagerClockButton'); fire('ADDON_LOADED', 'Blizzard_TimeManager')
  ok(faded(TimeManagerClockButton), 'faded on load'); only({ ['Minimap:SetMaskTexture'] = true })
end
tests['combat: the mask waits until the fight is over'] = function()
  world(); combat = true; fire('PLAYER_LOGIN')
  eq(OmaMap.masked, false, 'not in combat'); only({})
  combat = false; fire('PLAYER_REGEN_ENABLED'); eq(OmaMap.masked, true, 'after the fight')
end
tests['the game resets its minimap: shape and fades come back, nothing else touched'] = function()
  world(); fire('PLAYER_LOGIN'); calls = {}; OmaMap.masked = false
  hooks['Cluster.UpdateMinimapConfig'](); for _, t in ipairs(timers) do t.fn() end
  eq(OmaMap.masked, true, 'mask again'); only({ ['Minimap:SetMaskTexture'] = true })
  hooks['Minimap.OnSizeChanged'](); hooks['Minimap.OnShow'](); only({ ['Minimap:SetMaskTexture'] = true })
end
tests['another add-on already says the shape: left alone'] = function()
  calls = {}; local mine = function() return 'ROUND' end
  world(); _G.GetMinimapShape = mine; dofile('OmaMap.lua'); eq(GetMinimapShape, mine, 'kept')
end
tests['clock: 12-hour, no AM/PM, blank first card under 10'] = function()
  world()
  local function d(h, m) return table.concat({ OmaMap.digits(h, m) }, ',') end
  eq(d(0, 5), '1,2,0,5', 'midnight is 12'); eq(d(9, 41), '10,9,4,1', '9:41, first card blank')
  eq(d(12, 0), '1,2,0,0', 'noon'); eq(d(13, 0), '10,1,0,0', '1:00'); eq(d(23, 59), '1,1,5,9', '11:59')
end
tests['clock: changes on the minute only, day row by day and night row at night'] = function()
  world(); fire('PLAYER_LOGIN')
  local c = OmaMap.cards[2].coords
  near(c[1], 2 * 56 / 1024, 'the 2 of 2:07'); eq(c[3], 0, 'day row')
  OmaMap.cards[2].coords = nil; W.tick(); eq(rawget(OmaMap.cards[2], 'coords'), nil, 'same minute: nothing redrawn')
  W.now = { hour = 14, min = 8 }; W.tick(); near(OmaMap.cards[4].coords[1], 8 * 56 / 1024, 'next minute')
  fire('DIEL_CYCLE_CHANGED', false); eq(OmaMap.night, false, "the game's night doesn't decide: the sky does")
  W.now = { hour = 22, min = 30 }; W.tick(); near(OmaMap.cards[4].coords[3], 82 / 256, 'night row'); eq(OmaMap.night, true)
  near(OmaMap.front[1].coords[3], 256 / 512, 'night glass turns with the digits')
  W.now = { hour = 9, min = 0 }; W.tick(); eq(OmaMap.cards[4].coords[3], 0, 'day again'); near(OmaMap.front[1].coords[3], 128 / 512, 'day glass')
end
tests['0.9.1 sky: night starts at the real sunset where Bowgull is, not when the game says'] = function()
  world(); fire('PLAYER_LOGIN')
  -- late November, Eastern time (UTC-5), a sample spot at 40.7 / -74.0: sunset about 16:29, sunrise about 7:01
  W.now = { year = 2026, month = 11, day = 28, hour = 16, min = 30 }; W.utc = { year = 2026, month = 11, day = 28, hour = 21, min = 30 }
  near(OmaMap.utcOffset(), -300, 'Eastern time')
  local r, s = OmaMap.sunTimes(W.now, 40.7, -74.0, -300)
  ok(s > 16 * 60 + 22 and s < 16 * 60 + 36, 'sunset ' .. s); ok(r > 6 * 60 + 52 and r < 7 * 60 + 10, 'sunrise ' .. r)
  W.now.min = 20; W.utc.min = 20; SlashCmdList.OMAMAP('sun 40.7 -74.0'); eq(OmaMapDB.sun.lat, 40.7); eq(OmaMap.night, false, '4:20 pm: still day')
  ok(W.printed:find('sunset 16:', 1, true), 'says when: ' .. tostring(W.printed))
  W.now.hour, W.now.min = 16, 40; W.utc.hour, W.utc.min = 21, 40; W.tick(); eq(OmaMap.night, true, '4:40 pm: night')
  W.now.hour = 22; W.utc = { year = 2026, month = 11, day = 29, hour = 3, min = 40 }; near(OmaMap.utcOffset(), -300, 'across midnight UTC')
  SlashCmdList.OMAMAP('sun 999 5'); eq(OmaMapDB.sun.lat, 40.7, 'nonsense ignored')
end
local function run(f, sec) local t = 0; while t < sec do f.OnUpdate(f, 1 / 30); t = t + 1 / 30; if not rawget(f, 'OnUpdate') then break end end; return t end
local function shown(kind)        -- the apron's pieces on screen right now, by atlas name
  local out = {}; for _, t in ipairs(OmaMap.edgeT) do if t.shown then out[t.piece] = (out[t.piece] or 0) + 1 end end; return out
end
tests['0.9 plate: hugs the name, narrower than the clock for short names, flush when close, a clear step out for long'] = function()
  world(); W.now = { hour = 10, min = 7 }; W.zone = 'Brill'; fire('PLAYER_LOGIN')
  local H = OmaMap.housingWidth(); near(H, 271 + 10 + 42, 'housing round the 4-card window')
  local brill = OmaMap.pw; ok(brill < H - 64, 'Brill: well narrower than the clock (' .. brill .. ' vs ' .. H .. ')')
  near(brill, OmaMap.name:GetStringWidth() / S + 64, 'the name plus 32 a side')
  local p = shown(); eq(p.F_DL, 2, 'joins curve down into the plate (and the left shoulder)'); eq(p.C_BL, 2, 'housing and plate bottom corners'); eq(p.C_TL, nil)
  W.zone = 'Agamand Mills'; fire('ZONE_CHANGED'); run(OmaMap.face, 2)
  near(OmaMap.pw, H, 'close to the clock with room to spare: flush'); p = shown(); eq(p.C_TL, nil); eq(p.F_UL, nil); eq(p.F_DL, 1, 'only the shoulder')
  W.zone = 'Ruins of Lordaeron'; fire('ZONE_CHANGED'); run(OmaMap.face, 2)
  ok(OmaMap.pw >= H + 64 - 0.01, 'a bit wider than the clock: a clear step out, never a sliver (' .. OmaMap.pw .. ')')
  p = shown(); eq(p.C_TL, 1, 'plate top corners'); eq(p.F_UL, 1, 'joins curve up into the housing')
  W.zone = 'Venture Co. Operations Center'; fire('ZONE_CHANGED'); run(OmaMap.face, 2)
  ok(OmaMap.name:GetStringWidth() <= (568 - 64 + 6) * S + 0.01, 'fits'); ok(OmaMap.pw <= 568, 'never wider than the rail allows')
  _G.TEST_WIDE = true; W.zone = 'Shrine of the Dormant Flame'; fire('ZONE_CHANGED'); run(OmaMap.face, 2); _G.TEST_WIDE = nil
  ok(OmaMap.nameSize < 38 * S and OmaMap.nameSize >= 38 * S * 0.77, 'a name too wide shrinks a little, never below ~80 %')
end
tests['0.9 wood: boards are never stretched, and stay still while an edge moves over them'] = function()
  world(); W.zone = 'Brill'; fire('PLAYER_LOGIN')
  local function check(why)
    local n = 0
    for _, t in ipairs(OmaMap.woodT) do
      if t.shown then
        n = n + 1; local c = t.coords; local x = t.pts[1][4] / S
        near((c[2] - c[1]) * 512, t.w / S, why .. ': one texel per 2 units across')
        near(c[1] * 512, x, why .. ': anchored to the map, so the grain never slides')
      end
    end
    ok(n >= 4, why .. ': wood drawn (' .. n .. ')')
  end
  check('still'); W.zone = 'Ruins of Lordaeron'; fire('ZONE_CHANGED'); run(OmaMap.face, 0.7); check('mid-glide'); run(OmaMap.face, 2); check('landed')
end
tests['0.9 motion: settle, old name leaves 0.15 s, plate glides from 0.06 s in, new name lands with it, then all stops'] = function()
  world(); W.zone = 'Brill'; fire('PLAYER_LOGIN'); local from = OmaMap.pw
  W.zone = 'Ruins of Lordaeron'; fire('ZONE_CHANGED')
  local f, t = OmaMap.face, 0; local moveAt, swapAt, inAt, endAt, last, maxw, halfA
  for _ = 1, 120 do
    f.OnUpdate(f, 1 / 60); t = t + 1 / 60
    local m = OmaMap.motion
    if t < 0.39 then eq(m.phase, 'settle', 'waits for the zone to settle') end
    if not halfA and m.phase == 'out' and m.tout >= 0.075 then halfA = m.alpha end
    if not moveAt and OmaMap.pw > from + 0.01 then moveAt = t end
    if not swapAt and OmaMap.name.text == 'Ruins of Lordaeron' then swapAt = t end
    if not inAt and m.phase == 'in' then inAt = t end
    if last then ok(OmaMap.pw >= last - 0.001, 'grows without going back') end; last = OmaMap.pw; maxw = math.max(maxw or 0, OmaMap.pw)
    if not rawget(f, 'OnUpdate') then endAt = t; break end
  end
  ok(halfA and halfA > 0.6, 'leaves on an ease-in: still mostly there half way (' .. tostring(halfA) .. ')')
  ok(moveAt and moveAt > 0.45 and moveAt < 0.5, 'plate starts 0.06 s into the fade: ' .. tostring(moveAt))
  ok(swapAt and swapAt > 0.54 and swapAt < 0.58, 'new text only once the old is gone: ' .. tostring(swapAt))
  ok(inAt and inAt > 0.7 and inAt < 0.82, 'new name starts 0.14 s before the plate lands: ' .. tostring(inAt))
  ok(maxw <= OmaMap.wantWidth() + 0.01, 'no overshoot'); eq(OmaMap.motion.phase, 'still'); eq(OmaMap.motion.alpha, 1)
  ok(endAt and endAt < 1.2, 'nothing runs once still (' .. tostring(endAt) .. ' s)')
end
tests['0.9 motion: a flicker back does nothing; a new zone mid-change leaves from where it is, no jump'] = function()
  world(); W.zone = 'Brill'; fire('PLAYER_LOGIN')
  W.zone = 'Undercity'; fire('ZONE_CHANGED'); OmaMap.face.OnUpdate(OmaMap.face, 0.1)
  W.zone = 'Brill'; fire('ZONE_CHANGED'); eq(OmaMap.motion.phase, 'still', 'flickered back'); eq(OmaMap.name.text, 'Brill')
  W.zone = 'Venture Co. Operations Center'; fire('ZONE_CHANGED'); run(OmaMap.face, 0.75)
  local m = OmaMap.motion; ok(m.phase == 'move' or m.phase == 'in', 'mid-change: ' .. m.phase); local pw, a = OmaMap.pw, m.alpha
  W.zone = 'Brill'; fire('ZONE_CHANGED'); eq(m.phase, 'out'); near(m.a0, a, 'fades from where the name was')
  OmaMap.face.OnUpdate(OmaMap.face, 1 / 60); ok(math.abs(OmaMap.pw - pw) < 12, 'the plate keeps going from where it was')
  run(OmaMap.face, 2); eq(OmaMap.name.text, 'Brill'); eq(OmaMap.motion.phase, 'still')
end
tests['0.9 clock: the housing grows with the clock and a flush plate glides with it'] = function()
  world(); W.now = { hour = 9, min = 59 }; W.zone = 'Silverpine Forest'; fire('PLAYER_LOGIN')
  near(OmaMap.apron.H, 215 + 10 + 42, '3-card housing'); local w3 = OmaMap.pw
  W.now = { hour = 10, min = 0 }; W.tick(); run(OmaMap.face, 2)
  near(OmaMap.apron.H, 271 + 10 + 42, '4-card housing'); ok(OmaMap.pw ~= w3 or OmaMap.pw >= OmaMap.apron.H - 64, 'plate kept its rule')
  eq(rawget(OmaMap.face, 'OnUpdate'), nil, 'stops')
end
tests['name: shaded in five bands, bright to dark, each clipping the same text; cut and glint one screen pixel off'] = function()
  world(); fire('PLAYER_LOGIN')
  eq(#OmaMap.bands, 5)
  for _, b in ipairs(OmaMap.bands) do eq(b.fs.text, 'Ruins of Lordaeron', 'same text in every band') end
  local p = OmaMap.onePixel(); local c = OmaMap.cut.pts[1]; eq(c[4], 0); near(c[5], -p, 'cut one pixel below')
  local g = OmaMap.glint.pts[1]; near(g[4], -p); near(g[5], p, 'glint one pixel up-left')
  local prevBottom
  for i, b in ipairs(OmaMap.bands) do
    local tl, br = b.clip.pts[1], b.clip.pts[2]
    if prevBottom then near(tl[5], prevBottom, 'band ' .. i .. ' starts where the last ended') end
    prevBottom = br[5]
  end
end
tests['stray add-on buttons: hidden and logged once; game buttons and others untouched'] = function()
  world()
  local details = own({ name = 'LibDBIcon10_Details', shown = true })
  local doomed = own({ name = 'OmaDoomedMinimapButton', shown = true })
  local pin = own({ name = 'PolestarPin12', shown = true })
  kids = { details, doomed, pin, recorder('MinimapZoomIn', { GetName = function() return 'MinimapZoomIn' end,
    IsForbidden = function() return false end }) }
  fire('PLAYER_LOGIN')
  eq(details.shown, false, 'Details button hidden'); eq(doomed.shown, false, 'OmaDoomed button hidden'); eq(pin.shown, true, 'pins left alone')
  ok(OmaMapDB.hidden['LibDBIcon10_Details'], 'logged'); only({ ['Minimap:SetMaskTexture'] = true })
  details.shown = true; W.printed = ''
  for _ = 1, 5 do W.tick() end
  eq(details.shown, false, 'came back, hidden again'); eq(W.printed, '', 'logged only once')
end
tests['stand down: Leatrix "Enhance minimap" on means no mask, no fades, no art'] = function()
  world({ lea = { MinimapModder = 'On' } }); fire('PLAYER_LOGIN')
  eq(OmaMap.masked, false); eq(next(OmaMap.fades), nil); eq(OmaMap.frame.shown, false); ok(OmaMap.down)
  fire('PLAYER_ENTERING_WORLD'); eq(OmaMap.masked, false, 'stays down'); only({})
end
tests['stand down: BetterBlizzFrames classic minimap on'] = function()
  world({ bbf = { classicMinimap = true } }); fire('PLAYER_LOGIN'); ok(OmaMap.down); eq(OmaMap.masked, false); only({})
end
tests['BetterBlizzFrames with its minimap options off: OmaMap runs'] = function()
  world({ bbf = { classicMinimap = false, playerAuraFiltering = true } }); fire('PLAYER_LOGIN'); eq(OmaMap.down, nil); eq(OmaMap.masked, true)
end
tests['clock: three cards for 1-9 o\'clock, four for 10-12; housing and window grow smoothly, then shrink back'] = function()
  world(); W.now = { hour = 9, min = 59 }; fire('PLAYER_LOGIN')
  eq(OmaMap.grow, 0, '9:59 starts at three cards'); eq(OmaMap.cards[1].alpha, 0, 'tens card hidden')
  near(OmaMap.apron.H, 215 + 10 + 42, 'housing at its 3-card width')
  W.now = { hour = 10, min = 0 }; W.tick()
  ok(rawget(OmaMap.face, 'OnUpdate'), 'animating'); eq(OmaMap.grow, 0, 'starts where it was')
  OmaMap.face.OnUpdate(OmaMap.face, 0.05); OmaMap.face.OnUpdate(OmaMap.face, 0.05); OmaMap.face.OnUpdate(OmaMap.face, 0.05)
  ok(OmaMap.grow > 0.5 and OmaMap.grow < 1, 'eases out: past halfway early (' .. OmaMap.grow .. ')')
  for _ = 1, 10 do OmaMap.face.OnUpdate(OmaMap.face, 0.05) end; eq(OmaMap.grow, 1); run(OmaMap.face, 1); eq(rawget(OmaMap.face, 'OnUpdate'), nil, 'stops when there (the plate follows the housing, then rests)')
  near(OmaMap.apron.H, 271 + 10 + 42, 'housing at 4 cards'); eq(OmaMap.cards[1].alpha, 1)
  local x4 = OmaMap.cardX(4); near((x4[1] + x4[5] + 48) / 2, 278, 'centred on the map')
  W.now = { hour = 13, min = 0 }; W.tick(); for _ = 1, 8 do OmaMap.face.OnUpdate(OmaMap.face, 0.05) end; eq(OmaMap.grow, 0, '1:00 back to three in 0.3 s')
end
tests['buff tooltip: the new-buff tooltip goes under the clock, right edges level with the wood'] = function()
  world(); local tip = own(); _G.BuffFrameTooltip = tip
  local hooked; _G.hooksecurefunc = function(t, name, fn) if t == tip then hooked = fn else hooks[(t == MinimapCluster and 'Cluster.' or '') .. name] = fn end end
  dofile('OmaMap.lua'); fire('PLAYER_LOGIN'); ok(hooked, 'hooked SetOwner')
  hooked(tip); local p = tip.pts[#tip.pts]
  eq(p[1], 'TOPRIGHT'); eq(p[3], 'TOPLEFT'); near(p[4], 602 * S, 'wood right edge'); near(p[5], -(743 + 24) * S, 'under the apron')
  only({ ['Minimap:SetMaskTexture'] = true })
end
tests['buff tooltip: stays away while the bags or the auction window are open, comes back after'] = function()
  world(); local tip = own(); _G.BuffFrameTooltip = tip
  _G.hooksecurefunc = function() end
  dofile('OmaMap.lua'); fire('PLAYER_LOGIN')
  local bags, ah = own(), own(); _G.KroGamepadBagsFrame = bags; _G.ImprovedForeverAuctionBuy = ah
  local function try(b, a) bags.shown = b; ah.shown = a; tip.shown = true; OmaMap.popAway(tip); return tip.shown end
  ok(not try(true, false), 'bags open: away'); ok(not try(false, true), 'auction open: away'); ok(try(false, false), 'both shut: shows')
  _G.KroGamepadBagsFrame = nil; _G.ImprovedForeverAuctionBuy = nil
end
tests['pointing at an aura: its tooltip goes in the same column, under the pop-up when that is up'] = function()
  world(); local pop, gt = own(), own(); _G.BuffFrameTooltip = pop; _G.GameTooltip = gt
  local bf = own(); _G.BuffFrame = bf; local icon = own(); icon.GetParent = function() return bf end
  local hk = {}; _G.hooksecurefunc = function(t, name, fn) if t == pop or t == gt then hk[t] = fn else hooks[(t == MinimapCluster and 'Cluster.' or '') .. name] = fn end end
  dofile('OmaMap.lua'); fire('PLAYER_LOGIN')
  hk[gt](gt, icon); local p = gt.pts[#gt.pts]; eq(p[1], 'TOPRIGHT'); eq(p[2], Minimap); near(p[4], 602 * S, 'wood right edge')
  pop.shown = true; hk[gt](gt, icon); p = gt.pts[#gt.pts]; eq(p[2], pop, 'under the pop-up'); eq(p[3], 'BOTTOMRIGHT')
  local before = #gt.pts; hk[gt](gt, own()); eq(#gt.pts, before, 'other tooltips are not touched')
  only({ ['Minimap:SetMaskTexture'] = true })
end
tests['aura tooltips: green edge for a buff, amber for a debuff; other tooltips get none'] = function()
  world(); local pop, gt = own(), own(); _G.BuffFrameTooltip = pop; _G.GameTooltip = gt
  local bf, df = own(), own(); _G.BuffFrame, _G.DebuffFrame = bf, df
  local bi, di = own(), own(); bi.GetParent = function() return bf end; di.GetParent = function() return df end
  local hk = {}; _G.hooksecurefunc = function(t, name, fn) if t == pop or t == gt then hk[t] = fn else hooks[(t == MinimapCluster and 'Cluster.' or '') .. name] = fn end end
  dofile('OmaMap.lua'); fire('PLAYER_LOGIN')
  hk[pop](pop, di); local e = OmaMap.edgeOf and OmaMap.edgeOf(pop)
  hk[gt](gt, bi)
  local function col(t) local x = OmaMap.edges and OmaMap.edges[t]; return x end
  ok(col(pop) and col(pop).shown, 'pop-up edged'); ok(col(gt) and col(gt).shown, 'hover edged')
  hk[gt](gt, own()); eq(col(gt).shown, false, 'a tooltip for anything else: no edge')
  only({ ['Minimap:SetMaskTexture'] = true })
end
tests['the apron bottom is published for the meters (at or above ~300 from the top at 1080p)'] = function()
  world(); fire('PLAYER_LOGIN')
  near(OmaMap.bottom, 47 + 743 * S, 'map top 47 + apron')
end
tests['/omamap debuffs: the debuff column starts under the buffs in the active layout, saved for a reload'] = function()
  world(); fire('PLAYER_LOGIN')
  local deb = { system = 6, systemIndex = 2, isInDefaultPosition = true, anchorInfo = { point = 'TOPRIGHT', offsetX = -250, offsetY = -10 } }
  local buf = { system = 6, systemIndex = 1, anchorInfo = { offsetX = -288, offsetY = -10 } }
  local other = { layoutName = 'Modern', systems = { { system = 6, systemIndex = 2, anchorInfo = { offsetY = -10 } } } }
  local L = { layouts = { other, { layoutName = 'Couch', systems = { buf, deb } } } }
  local saved
  _G.C_EditMode = { GetLayouts = function() return L end, SaveLayouts = function(x) saved = x end }
  _G.EditModeManagerFrame = { GetActiveLayoutInfo = function() return { layoutName = 'Couch' } end }
  _G.InCombatLockdown = function() return false end
  SlashCmdList.OMAMAP('debuffs')
  eq(deb.anchorInfo.offsetY, -46); eq(deb.isInDefaultPosition, false); eq(deb.anchorInfo.offsetX, -250, 'same column')
  eq(buf.anchorInfo.offsetY, -10, 'buffs keep their height'); eq(buf.anchorInfo.offsetX, -312, 'buffs 34 px left for the debuff timers'); eq(other.systems[1].anchorInfo.offsetY, -10, 'other layouts untouched'); ok(saved == L, 'saved')
  _G.InCombatLockdown = function() return true end; saved = nil; SlashCmdList.OMAMAP('debuffs'); eq(saved, nil, 'never in a fight')
  _G.InCombatLockdown = function() return false end
end

-- ---- the mail bat
local function advance(sec)                         -- move the clock on, running C_Timer.After callbacks in time order
  local stop = (W.clock or 0) + sec
  while true do
    table.sort(timers, function(a, b) return a.at < b.at end)
    local t = timers[1]
    if not t or t.at > stop then break end
    table.remove(timers, 1); W.clock = t.at; t.fn()
  end
  W.clock = stop
end
local B
local function login(mail, style, opts)
  world(opts); W.mail = mail; _G.OmaMapDB = { mailStyle = style or 'bat' }
  fire('PLAYER_LOGIN'); fire('PLAYER_ENTERING_WORLD'); B = OmaMap.bat
end
local function played(g) return g and g.playing == true end
tests['mail bat: no mail at login, nothing shows; the envelope stays faded'] = function()
  login(false, 'bat')
  eq(B.shown, false); ok(faded(MinimapCluster.IndicatorFrame.MailFrame), 'envelope faded')
  only({ ['Minimap:SetMaskTexture'] = true })
end
tests['mail bat: mail already waiting at login rests there, no climb'] = function()
  login(true)
  eq(B.shown, true, 'showing'); ok(not played(B.anims.rise), 'no climb at login'); eq(B.lights[2].alpha, 0.8, 'seal lit, still')
  W.t = 103; fire('UPDATE_PENDING_MAIL'); ok(not played(B.anims.rise), 'a late report at login still no climb')
end
tests['mail bat: new mail mid-session climbs once, lands, then the letter swings and the light comes on'] = function()
  login(false); W.t = 200; W.mail = true; fire('UPDATE_PENDING_MAIL')
  eq(B.shown, true); ok(played(B.anims.rise), 'climbs'); eq(B.front.shown, false, 'claws and letter wait for the landing')
  advance(0.3); eq(B.pose, 'land', 'wings open as it lands')
  advance(0.3); eq(B.pose, 'rest', 'wings fold'); eq(B.front.shown, true, 'claws and letter in front'); ok(played(B.anims.swing), 'letter swings'); ok(played(B.anims.glint), 'one glint')
  B.anims.rise.playing = false
  fire('UPDATE_PENDING_MAIL'); fire('PLAYER_ENTERING_WORLD'); fire('UPDATE_PENDING_MAIL')
  ok(not played(B.anims.rise), 'never replays at loading screens while mail waits')
  only({ ['Minimap:SetMaskTexture'] = true })
end
tests['mail bat: reading the mail drops it away; new mail later climbs again'] = function()
  login(false); W.t = 200; W.mail = true; fire('UPDATE_PENDING_MAIL'); advance(2)
  W.mail = false; fire('UPDATE_PENDING_MAIL'); ok(played(B.anims.drop), 'drops'); eq(B.lights[1].alpha, 0, 'light off')
  B.anims.drop.OnFinished(); eq(B.shown, false); eq(B.clip.shown, false)
  B.anims.rise.playing = false; W.mail = true; fire('UPDATE_PENDING_MAIL'); ok(played(B.anims.rise), 'climbs again')
end
tests['mail bat: idle moves are rare and stop when it leaves'] = function()
  login(false); W.t = 200; W.mail = true; fire('UPDATE_PENDING_MAIL'); advance(2)
  B.anims.shake.playing = false; advance(50); ok(not played(B.anims.shake), 'no jostle in the first minute')
  advance(80); ok(played(B.anims.shake), 'a jostle within two minutes')
  local idle = OmaMap.bat.IDLE
  ok(idle.blink[1] >= 45 and idle.jostle[1] >= 60 and idle.tilt[1] >= 180 and idle.ear[1] >= 180, 'blink 45 s+, jostle 1 min+, tilt and ear minutes apart')
  W.mail = false; fire('UPDATE_PENDING_MAIL'); B.anims.drop.OnFinished(); B.anims.shake.playing = false
  advance(600); ok(not played(B.anims.shake), 'no idle moves once gone')
end
tests['mail sign: bat off brings the lifted envelope; mail game gives the game its own back; bat test climbs'] = function()
  login(true)
  SlashCmdList.OMAMAP('bat off'); eq(OmaMapDB.mailStyle, 'envelope'); ok(played(B.anims.drop), 'bat drops away')
  eq(B.env.shown, true, 'our envelope shows'); ok(faded(MinimapCluster.IndicatorFrame.MailFrame), 'game envelope still faded')
  SlashCmdList.OMAMAP('mail game'); eq(B.env.shown, false, 'ours gone'); ok(not faded(MinimapCluster.IndicatorFrame.MailFrame), 'game envelope back')
  B.anims.rise.playing = false; SlashCmdList.OMAMAP('bat test'); advance(0.4); ok(not played(B.anims.rise), 'test refuses while the bat is parked')
  SlashCmdList.OMAMAP('bat on'); ok(faded(MinimapCluster.IndicatorFrame.MailFrame), 'faded again'); B.anims.rise.playing = false
  SlashCmdList.OMAMAP('bat test'); advance(0.4); ok(played(B.anims.rise), 'test climbs')
  SlashCmdList.OMAMAP('sweep')                       -- the other commands still work
  only({ ['Minimap:SetMaskTexture'] = true })
end
tests['mail sign default: the game envelope, 3 px clear of the frame, appears with mail and goes when read'] = function()
  world(); W.mail = false; _G.OmaMapDB = nil; fire('PLAYER_LOGIN'); fire('PLAYER_ENTERING_WORLD'); B = OmaMap.bat
  eq(B.style(), 'envelope', 'default'); eq(B.env.shown, false, 'no mail, nothing')
  W.mail = true; fire('UPDATE_PENDING_MAIL'); eq(B.env.shown, true, 'mail: the envelope'); eq(B.shown, false, 'no bat')
  ok(faded(MinimapCluster.IndicatorFrame.MailFrame), 'the game one faded by our animation')
  local p = B.env.pts[1]; near(p[5], (88.3 + 6.0) * S, 'lifted 6 art units (3 px) above where the game puts it')
  W.mail = false; fire('UPDATE_PENDING_MAIL'); eq(B.env.shown, false, 'read: gone')
  only({ ['Minimap:SetMaskTexture'] = true })
end
tests['mail sign: if the atlas is missing on this client, the game keeps its own envelope'] = function()
  world({ noAtlas = true }); W.mail = true; _G.OmaMapDB = nil; fire('PLAYER_LOGIN'); fire('PLAYER_ENTERING_WORLD')
  eq(OmaMap.bat.style(), 'game'); ok(not faded(MinimapCluster.IndicatorFrame.MailFrame), 'game envelope untouched')
end
tests['mail bat: stands down with OmaMap'] = function()
  world({ lea = { MinimapModder = 'On' } }); W.mail = true; fire('PLAYER_LOGIN'); fire('PLAYER_ENTERING_WORLD')
  eq(OmaMap.bat.shown, false, 'nothing shown'); ok(not faded(MinimapCluster.IndicatorFrame.MailFrame), 'envelope left alone')
end
tests['mail bat: sits between the corner and the N, its ledge on the rail, never over the map'] = function()
  login(true)
  local L = OmaMap.bat.layout
  ok(L.x0 > 30 and L.x0 + L.cw < 300, 'inside the top rail, clear of the corners: ' .. L.x0)
  local clipPts = OmaMap.bat.clip.pts
  near(clipPts[2][5], 40 * S, 'the body is clipped at the ledge, above the map (art y -40)')
end
tests['mob box in a group: only his own quest progress stays'] = function()
  world(); local gt, calls = {}, {}; local group, name = true, 'Bunji Guardian'
  _G.GameTooltip = setmetatable(gt, { __index = function() return function() end end })
  _G.Enum = _G.Enum or {}; _G.Enum.TooltipDataLineType = { QuestTitle = 17, QuestPlayer = 18, QuestObjective = 8, None = 0 }
  _G.TooltipDataProcessor = { AddLinePreCall = function(k, fn) calls[k] = fn end }
  _G.UnitName = function() return name end; _G.IsInGroup = function() return group end
  dofile('OmaMap.lua'); fire('PLAYER_LOGIN'); ok(calls[17] and calls[18] and calls[8], 'hooked the three quest rows')
  local function T(x) return { type = 17, leftText = x } end
  local function P(x) return { type = 18, leftText = x } end
  local function O(x) return { type = 8, leftText = x } end
  local function shown(lines)
    gt.processingInfo = { tooltipData = { lines = lines } }; local out = {}
    for _, r in ipairs(lines) do local fn = calls[r.type]; if not (fn and fn(gt, r)) then out[#out + 1] = r.leftText end end
    return table.concat(out, ' / ')
  end
  local photo = { { type = 0, leftText = 'Thicket Lurker' }, T('Changing Tastes'), P('Bunji Guardian'), O('3/4 Meat'), P('Arbor Gale'), O('2/4 Meat'), P('No Ox'), O('4/4 Meat') }
  eq(shown(photo), 'Thicket Lurker / Changing Tastes / 3/4 Meat')
  name = 'Bunji'; eq(shown({ T('A'), P('Arbor Gale'), O('1/4'), P('Bunji Guardian'), O('2/4') }), 'A / 2/4', 'first name only, listed second')
  eq(shown({ T('A'), P('Arbor Gale'), O('1/4'), T('B'), P('Bunji Guardian'), O('5/6'), O('1/2') }), 'B / 5/6 / 1/2', 'a quest he does not have goes whole')
  eq(shown({ T('A'), O('1/4') }), 'A / 1/4', 'no player rows: as it was')
  _G.issecretvalue = function(v) return v == 'hidden' end
  eq(shown({ T('A'), P('hidden'), O('1/4') }), 'A / hidden / 1/4', 'secret text: the box stays as it is'); _G.issecretvalue = nil
  group = false; eq(shown(photo), 'Thicket Lurker / Changing Tastes / Bunji Guardian / 3/4 Meat / Arbor Gale / 2/4 Meat / No Ox / 4/4 Meat', 'alone: untouched')
end
local names = {}; for n in pairs(tests) do names[#names + 1] = n end; table.sort(names)
local pass, fail = 0, 0
for _, n in ipairs(names) do
  local good, err = pcall(tests[n])
  if good then pass = pass + 1; io.write('ok   ', n, '\n') else fail = fail + 1; io.write('FAIL ', n, '\n  ', tostring(err), '\n') end
end
io.write(('%d passed, %d failed\n'):format(pass, fail)); os.exit(fail == 0 and 0 or 1)
