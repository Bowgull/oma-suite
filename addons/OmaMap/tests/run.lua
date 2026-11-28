-- Offline tests for OmaMap:  luajit tests/run.lua   (from the OmaMap folder)
-- The game's frames are fakes that record every call made on them, so a test fails if OmaMap ever sets something on
-- a game frame other than the one accepted change (the minimap's mask).
local tests, calls = {}, {}
local function recorder(name, getters)
  return setmetatable({}, { __index = function(_, k)
    if getters and getters[k] then return getters[k] end
    return function(_, ...) calls[#calls + 1] = name .. ':' .. k; return nil end
  end })
end
local function own()                                   -- our own widgets: accept anything, remember points
  local o = { pts = {}, children = {} }
  return setmetatable(o, { __index = function(t, k)
    if k == 'SetPoint' then return function(_, ...) t.pts[#t.pts + 1] = { ... } end end
    if k == 'ClearAllPoints' then return function() t.pts = {} end end
    if k:match('^Create') then return function() local c = own(); t.children[#t.children + 1] = c; return c end end
    if k == 'IsPlaying' then return function() return t.playing end end
    if k == 'Play' then return function() t.playing = true end end
    if k == 'Stop' then return function() t.playing = false end end
    return function() end
  end })
end
local frames, hooks, combat, timers
local function world()
  calls, frames, hooks, combat, timers = {}, {}, {}, false, {}
  _G.Minimap = recorder('Minimap', { GetWidth = function() return 198 end, GetFrameLevel = function() return 3 end,
    HookScript = function(_, e, fn) hooks['Minimap.' .. e] = fn end })
  _G.MinimapCompassTexture = recorder('MinimapCompassTexture')
  _G.MinimapCluster = { UpdateMinimapConfig = function() end }
  _G.CreateFrame = function() local f = own(); f.ev = {}; f.RegisterEvent = function(s, e) s.ev[e] = true end
    f.SetScript = function(s, k, fn) s[k] = fn end; frames[#frames + 1] = f; return f end
  _G.InCombatLockdown = function() return combat end
  _G.hooksecurefunc = function(t, name, fn) hooks[(t == MinimapCluster and 'Cluster.' or '') .. name] = fn end
  _G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
  _G.GetMinimapShape = nil; _G.issecretvalue = nil; _G.OmaMap = nil
  dofile('OmaMap.lua')
end
local function fire(e) for _, f in ipairs(frames) do if f.ev[e] and f.OnEvent then f:OnEvent(e) end end end
local function eq(a, b, m) if a ~= b then error((m or '') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end end
local function only(allowed)
  for _, c in ipairs(calls) do if not allowed[c] then error('touched a game frame: ' .. c, 2) end end
end

tests['login: wood band is a thirtieth of the map on every side, mask set, ring faded by our animation only'] = function()
  world(); fire('PLAYER_LOGIN')
  local w = OmaMap.wood.pts
  eq(#w, 2, 'two anchors'); eq(w[1][4], -198 / 30, 'left'); eq(w[1][5], 198 / 30, 'top'); eq(w[2][4], 198 / 30, 'right')
  eq(OmaMap.masked, true, 'mask set'); eq(OmaMap.faded, true, 'ring faded')
  only({ ['Minimap:SetMaskTexture'] = true })
  eq(GetMinimapShape(), 'SQUARE', 'pins and buttons told the shape')
end
tests['combat: the mask waits until the fight is over'] = function()
  world(); combat = true; fire('PLAYER_LOGIN')
  eq(OmaMap.masked, false, 'not in combat'); eq(#calls, 0, 'nothing touched')
  combat = false; fire('PLAYER_REGEN_ENABLED'); eq(OmaMap.masked, true, 'after the fight')
end
tests['the game resets its minimap: shape and ring fade come back, nothing else touched'] = function()
  world(); fire('PLAYER_LOGIN'); calls = {}; OmaMap.masked = false
  hooks['Cluster.UpdateMinimapConfig'](); for _, t in ipairs(timers) do t() end
  eq(OmaMap.masked, true, 'mask again'); only({ ['Minimap:SetMaskTexture'] = true })
  hooks['Minimap.OnSizeChanged'](); only({ ['Minimap:SetMaskTexture'] = true })
end
tests['another add-on already says the shape: left alone'] = function()
  calls = {}; local mine = function() return 'ROUND' end
  world(); _G.GetMinimapShape = mine; dofile('OmaMap.lua'); eq(GetMinimapShape, mine, 'kept')
end

local names = {}; for n in pairs(tests) do names[#names + 1] = n end; table.sort(names)
local pass, fail = 0, 0
for _, n in ipairs(names) do
  local good, err = pcall(tests[n])
  if good then pass = pass + 1; io.write('ok   ', n, '\n') else fail = fail + 1; io.write('FAIL ', n, '\n  ', tostring(err), '\n') end
end
io.write(('%d passed, %d failed\n'):format(pass, fail)); os.exit(fail == 0 and 0 or 1)
