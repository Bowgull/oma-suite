-- Offline tests for OmaRoute:  luajit tests/run.lua   (from the OmaRoute folder)
-- A fake WoW and a fake Polestar: a dungeon list, tabs, pick-up and hand-in guides that open tabs.
local W
local function world(level, off)
  W = { faction = 'Horde', level = level, tabs = {}, said = {}, inst = { nil, 'none' }, hand = {}, events = nil, timers = {} }
  _G.OmaRouteDB = (not off) and { route = true } or nil -- the route is off unless turned on (2026-12-10); these tests run it on
  _G.UnitLevel = function() return W.level end
  _G.UnitFactionGroup = function() return W.faction end
  _G.InCombatLockdown = function() return false end
  _G.date = os.date
  _G.print = function(m) W.said[#W.said + 1] = m end
  _G.C_Timer = { After = function(_, fn) W.timers[#W.timers + 1] = fn end }
  _G.GetInstanceInfo = function() return 'x', W.inst[2], 0, '', 5, 0, false, W.inst[1] end
  _G.CreateFrame = function() local fr = {}; function fr:RegisterEvent() end; function fr:SetScript(_, fn) local was = W.events; W.events = was and function(...) was(...); fn(...) end or fn end; return fr end
  _G.SlashCmdList = {}
  _G.GetBindLocation = function() return W.bind end
  W.bind = 'Undercity'
  local list = {
    { key = 'excavation-site-wetlands', name = 'Excavation Site: Wetlands', minLevel = 26, maxLevel = 33, map = 2998 },
    { key = 'city-of-dalaran', name = 'City of Dalaran', minLevel = 28, maxLevel = 35, map = 2959 },
    { key = 'scarlet-monastery', name = 'Scarlet Monastery', minLevel = 30, maxLevel = 46, map = 189 },
    { key = 'razorfen-downs', name = 'Razorfen Downs', minLevel = 37, maxLevel = 46, map = 129 },
    { key = 'the-drowned-city', name = 'The Drowned City', minLevel = 35, maxLevel = 42, map = 3001 },
    { key = 'razorfen-kraul', name = 'Razorfen Kraul', minLevel = 29, maxLevel = 38, map = 47 },
    { key = 'gnomeregan', name = 'Gnomeregan', minLevel = 29, maxLevel = 38, map = 90 },
  }
  local function open(id, title) W.tabs[#W.tabs + 1] = { guideId = id, title = title }; return id end
  _G.Polestar = {
    settings = {},
    Set = function(k, v) _G.Polestar.settings[k] = v end,
    Dungeons = {
      List = function() return list end,
      PickUp = function(k) return open('lookup/pickup/' .. k, k .. ': pick up') end,
      HandIn = function(k) return open('lookup/handin/' .. k, k .. ': hand in') end,
      HandinPlan = function(k) return { hand = W.hand[k] or {} } end,
    },
    Engine = {
      GetTabs = function() return W.tabs end,
      TabIds = function() local o = {}; for _, t in ipairs(W.tabs) do o[t.guideId] = true end; return o end,
      CloseTab = function(i) table.remove(W.tabs, i) end,
      -- The open guide and step, and Polestar's check-off (a second toggle clears a tick, as Polestar's does).
      GetGuide = function() return W.guide end,
      GetStepIndex = function() return W.step end,
      GoalDone = function(s, g) return W.manual[s .. ':' .. g] == 'tick' or (W.guide.steps[s].goals[g].done == true) end,
      ToggleGoal = function(s, g)
        local k = s .. ':' .. g
        W.toggles = W.toggles + 1
        if W.manual[k] then W.manual[k] = nil else W.manual[k] = 'tick' end
        return true
      end,
    },
    On = function(msg, fn) W.bus[msg] = W.bus[msg] or {}; table.insert(W.bus[msg], fn) end,
    QoL = { Buttons = { TargetNames = function(view, raw, npcs, here, cap, info)
      W.tn = { view = view, raw = raw, npcs = npcs, here = here, cap = cap, info = info, along = #_G.Polestar.Engine.GetAlong() }
      return { 'x' }, {}, {}, {}, { 'more' }, { 'sides' } end } },
  }
  _G.Polestar.Engine.GetAlong = function() return { { goals = { { t = 'kill' } } } } end
  W.bus, W.manual, W.toggles, W.step = {}, {}, 0, 1
  W.guide = nil -- no guide open unless a test opens one (hills())
  dofile('OmaRoute.lua')
end
local function hills()
  W.guide = { id = 'h/hills30', steps = {
    { goals = { { t = 'goto' }, { t = 'sethome', location = 'Tarren Mill', npcName = 'Innkeeper Shay' }, { t = 'accept', quest = 1 } } },
    { goals = { { t = 'talk' }, { t = 'hearth', location = 'Tarren Mill' } } },
  } }
end
local function fire(ev) W.events(nil, ev); local t = W.timers; W.timers = {}; for _, fn in ipairs(t) do fn() end end
local function bus(msg, ...) for _, fn in ipairs(W.bus[msg] or {}) do fn(...) end; local t = W.timers; W.timers = {}; for _, fn in ipairs(t) do fn() end end
local function saidHas(text) for _, m in ipairs(W.said) do if m:find(text, 1, true) then return true end end end
local function has(id) for _, t in ipairs(W.tabs) do if t.guideId == id then return true end end end
local function eq(a, b, m) if a ~= b then error((m or 'eq') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end end
local function ok(v, m) if not v then error(m or 'expected true', 2) end end

local tests = {}
-- a fake Polestar that walks: GoTo.Search knows four places, GoTo.Go starts a trip, arrive() ends it as Polestar does
local function walker()
  world(30, true)
  local now, trip, T = 100, nil, { pos = { 1, 0, 0 }, went = {}, ended = 0 }
  _G.GetTime = function() return now end
  local known = {
    ['auction house undercity'] = { { label = 'Auctioneer Far', seconds = 500, matchTier = 4 }, { label = 'Auctioneer', seconds = 60, matchTier = 4 } },
    ['paladin trainer undercity'] = { { label = 'Trainer', seconds = 20, matchTier = 4 } },
    ['tarren mill'] = { { label = 'A near miss', seconds = 5, matchTier = 1 }, { label = 'Tarren Mill', seconds = 900, matchTier = 4 } },
  }
  table.sort(known['auction house undercity'], function(a, b) return a.seconds < b.seconds end) -- Polestar hands them over quickest first
  Polestar.Compat = { GetPlayerWorldPosition = function() return unpack(T.pos) end }
  Polestar.GoTo = { Search = function(q) return known[q] or {} end, Go = function(r) T.went[#T.went + 1] = r.label; trip = { target = { r = r } }; for _, f in ipairs(W.bus.NAV_TRIP or {}) do f(trip) end; return true end }
  Polestar.Nav = { Trip = function() return trip end, EndTrip = function() trip = nil; T.ended = T.ended + 1; for _, f in ipairs(W.bus.NAV_TRIP or {}) do f(nil) end; return true end }
  function T.tick(n) for _ = 1, n or 1 do now = now + 2; local t = W.timers; W.timers = {}; for _, fn in ipairs(t) do fn() end end end
  function T.arrive() local t = trip.target; for _, f in ipairs(W.bus.NAV_ARRIVED) do f(t) end; Polestar.Nav.EndTrip() end
  function T.lose() trip = nil; for _, f in ipairs(W.bus.NAV_TRIP) do f(nil) end end
  function T.go(q) SlashCmdList.OMQ('go ' .. q); T.tick(6) end
  return T
end
tests['/omq go: quickest stop first, the next one when he closes the window, then back to the guide'] = function()
  local T = walker(); T.go('auction house undercity, paladin trainer undercity, Tarren Mill')
  eq(T.went[1], 'Trainer'); eq(OmaTrip, '1/3 w paladin trainer undercity>auction house undercity')
  T.arrive(); T.tick(); eq(OmaTrip, '1/3 h paladin trainer undercity>auction house undercity'); eq(#T.went, 1, 'waits while he is there')
  W.events(nil, 'TRAINER_CLOSED'); eq(T.went[2], 'Auctioneer', 'the near one'); T.arrive(); T.tick(3); eq(#T.went, 2)
  W.events(nil, 'TRAINER_CLOSED'); eq(#T.went, 2, 'another window says nothing'); W.events(nil, 'AUCTION_HOUSE_CLOSED'); eq(T.went[3], 'Tarren Mill', 'the right name beats a nearer half match')
  T.arrive(); T.pos = { 1, 60, 0 }; T.tick(2); eq(OmaTrip, '0/0'); ok(saidHas('last stop')); eq(#T.went, 3)
end
tests['/omq go: walking off goes on, a small step does not'] = function()
  local T = walker(); T.go('paladin trainer undercity,auction house undercity'); T.arrive()
  T.pos = { 1, 20, 20 }; T.tick(3); eq(#T.went, 1); T.pos = { 1, 40, 40 }; T.tick(2); eq(#T.went, 2)
end
tests['/omq go: a guide step that takes the arrow gives it back; his own "Back to the guide" ends the round'] = function()
  local T = walker(); T.go('paladin trainer undercity,auction house undercity')
  for _, f in ipairs(W.bus.STEP_CHANGED) do f() end; T.lose(); T.tick(); eq(#T.went, 2, 'pointed again'); eq(T.went[2], 'Trainer')
  T.tick(5); T.lose(); T.tick(); eq(#T.went, 2); eq(OmaTrip, '0/0')
end
tests['/omq stop, a second go, an unknown place, a fight'] = function()
  local T = walker(); T.go('paladin trainer undercity'); SlashCmdList.OMQ('stop'); eq(T.ended, 1); eq(OmaTrip, '0/0'); T.tick(3); eq(#T.went, 1)
  T.go('nowhere at all'); ok(saidHas('nowhere at all')); eq(OmaTrip, '0/0'); eq(#T.went, 1)
  T.go('paladin trainer undercity'); T.go('tarren mill'); eq(OmaTrip, '1/1 w tarren mill>')
  _G.InCombatLockdown = function() return true end; local n = #T.went; T.go('paladin trainer undercity'); eq(#T.went, n); ok(saidHas('in a fight'))
end
tests['/omq go without Polestar says so'] = function() world(30, true); Polestar = nil; SlashCmdList.OMQ('go tarren mill'); ok(saidHas('isn\'t ready')) end

tests['route off by default (2026-12-10): no pick-up opens at 28, no chat line'] = function()
  world(30, true)
  W.tabs = { { guideId = 'h/ash27', title = 'Ashenvale & Thousand Needles' } }
  fire('PLAYER_ENTERING_WORLD'); fire('PLAYER_LEVEL_UP'); fire('PLAYER_REGEN_ENABLED')
  ok(not has('lookup/pickup/city-of-dalaran'), 'no Dalaran pick-up'); eq(#W.tabs, 1, 'tabs untouched')
  SlashCmdList.OMAROUTE('on'); eq(OmaRouteDB.route, true, '/omroute on')
  SlashCmdList.OMAROUTE('off'); eq(OmaRouteDB.route, nil, '/omroute off')
end

tests['target list: every value Polestar returns goes back (0.4.5.1 reads more and sides)'] = function()
  world(30)
  local view = { index = 1, goals = { { t = 'turnin', npc = 2 } } }
  local r = { Polestar.QoL.Buttons.TargetNames(view, view.goals, true, true, 5, true) }
  eq(#r, 6, 'six values back'); eq(r[5] and r[5][1], 'more'); eq(r[6] and r[6][1], 'sides')
end

tests['Alliance: Polestar dungeons in route switched on at Run them; Horde left off'] = function()
  world(1); W.faction = 'Alliance'; fire('PLAYER_LOGIN')
  eq(Polestar.dungeonRoute, true); eq(Polestar.settings['behavior.dungeons'], 'run')
  world(30); fire('PLAYER_LOGIN')
  eq(Polestar.dungeonRoute, nil, 'Horde: untouched'); eq(Polestar.settings['behavior.dungeons'], nil)
end

tests['an Alliance character is never touched, at any level'] = function()
  world(30); W.faction = 'Alliance'
  W.tabs = { { guideId = 'a/redridge', title = 'Redridge Mountains' }, { guideId = 'h/ash27', title = 'Ashenvale & Thousand Needles' } }
  fire('PLAYER_ENTERING_WORLD'); W.level = 40; fire('PLAYER_LEVEL_UP')
  eq(#W.tabs, 2, 'tabs untouched'); eq(#W.said, 0, 'silent')
end

tests['a level 1 alt is left alone: no tabs closed, no pick-up, no chat line'] = function()
  world(1)
  W.tabs = { { guideId = 'a/elwynn', title = 'Elwynn Forest' }, { guideId = 'h/ash27', title = 'Ashenvale & Thousand Needles' } }
  fire('PLAYER_ENTERING_WORLD'); fire('PLAYER_LEVEL_UP')
  eq(#W.tabs, 2, 'tabs untouched'); eq(#W.said, 0, 'silent')
  W.level = 26; fire('PLAYER_LEVEL_UP')
  ok(has('lookup/pickup/city-of-dalaran'), 'starts two levels before Dalaran (28)')
end

tests['Scarlet Monastery comes twice, each visit run and handed in on its own'] = function()
  world(30)
  fire('PLAYER_ENTERING_WORLD')
  local function finish(map, key)
    W.inst = { map, 'party' }; W.hand[key] = { 1 }; fire('ZONE_CHANGED_NEW_AREA')
    W.inst = { nil, 'none' }; fire('ZONE_CHANGED_NEW_AREA'); W.hand[key] = {}; fire('QUEST_TURNED_IN')
  end
  finish(2959, 'city-of-dalaran'); finish(2998, 'excavation-site-wetlands')
  ok(has('lookup/pickup/scarlet-monastery'), 'first SM visit'); eq(OmaRouteDB.i, 3)
  finish(189, 'scarlet-monastery')
  ok(has('lookup/pickup/razorfen-kraul'), 'then Razorfen Kraul'); eq(OmaRouteDB.i, 4)
  SlashCmdList.OMAROUTE('next'); SlashCmdList.OMAROUTE('next'); SlashCmdList.OMAROUTE('next')
  ok(has('lookup/pickup/scarlet-monastery'), 'second SM visit opens its pick-up again'); eq(OmaRouteDB.i, 7)
  ok(not OmaRouteDB.ran[7], 'second visit not marked run by the first')
end

tests['login: Ashenvale tabs close, Dalaran pick-up opens first (route order, not Polestar list order)'] = function()
  world(30)
  W.tabs = { { guideId = 'h/ash27', title = 'Ashenvale & Thousand Needles' }, { guideId = 'h/ash22', title = 'Ashenvale & Silverpine Forest' }, { guideId = 'x', title = 'Hillsbrad Foothills' } }
  fire('PLAYER_ENTERING_WORLD')
  ok(not has('h/ash27') and not has('h/ash22'), 'Ashenvale closed'); ok(has('x'), 'other tab kept')
  ok(has('lookup/pickup/city-of-dalaran'), 'Dalaran pick-up open')
  ok(not has('lookup/pickup/gnomeregan'), 'Gnomeregan never in the route')
end
tests['run it, hand in, then the next dungeon opens; done tabs close'] = function()
  world(30)
  fire('PLAYER_ENTERING_WORLD')
  W.inst = { 2959, 'party' }; W.hand['city-of-dalaran'] = { 1, 2 }; fire('ZONE_CHANGED_NEW_AREA')
  W.inst = { nil, 'none' }; fire('ZONE_CHANGED_NEW_AREA')
  ok(has('lookup/handin/city-of-dalaran'), 'hand-in opens after the run')
  W.hand['city-of-dalaran'] = {}; fire('QUEST_TURNED_IN')
  ok(not has('lookup/handin/city-of-dalaran') and not has('lookup/pickup/city-of-dalaran'), 'Dalaran tabs closed')
  ok(has('lookup/pickup/excavation-site-wetlands'), 'Excavation next')
  eq(OmaRouteDB.i, 2)
end
tests['outlevelled dungeons are skipped with a line'] = function()
  world(34)
  fire('PLAYER_ENTERING_WORLD')
  ok(has('lookup/pickup/city-of-dalaran'), '34 still fits Dalaran (to 35)')
  W.level = 36; fire('PLAYER_LEVEL_UP')
  ok(has('lookup/pickup/scarlet-monastery'), 'Excavation (to 33) and Dalaran (to 35) skipped at 36: Scarlet Monastery')
  local skipped = 0; for _, m in ipairs(W.said) do if m:find('skipped') then skipped = skipped + 1 end end
  eq(skipped, 2)
end
tests['/omroute next skips; a missing dungeon is noted, not guessed'] = function()
  world(30)
  fire('PLAYER_ENTERING_WORLD')
  SlashCmdList.OMAROUTE('next')
  ok(has('lookup/pickup/excavation-site-wetlands'))
  W.tabs = {}; W.hand = {}
  _G.Polestar.Dungeons.List = function() return { { key = 'city-of-dalaran', name = 'City of Dalaran', minLevel = 28, maxLevel = 35, map = 2959 } } end
  world(30) -- reload with a list missing most of the route
  _G.Polestar.Dungeons.List = function() return { { key = 'city-of-dalaran', name = 'City of Dalaran', minLevel = 28, maxLevel = 35, map = 2959 } } end
  fire('PLAYER_ENTERING_WORLD')
  local missing = false; for _, l in ipairs(OmaRouteDB.log) do if l:find('not in Polestar: drowned city') then missing = true end end
  ok(missing, 'Drowned City (not in that list) noted')
end

tests['keep hearth: a sethome goal on the open step is ticked once, with a line; other goals untouched'] = function()
  world(30); hills()
  bus('STEP_CHANGED', 1)
  eq(W.manual['1:2'], 'tick', 'sethome ticked'); eq(W.manual['1:1'], nil, 'goto untouched'); eq(W.manual['1:3'], nil, 'accept untouched')
  eq(W.toggles, 1)
  ok(saidHas('OmaRoute:|r skipped setting your hearth to Tarren Mill; it stays at Undercity.'), 'chat line')
  bus('STEP_CHANGED', 1); bus('GUIDE_CHANGED', 'h/hills30'); fire('PLAYER_ENTERING_WORLD')
  eq(W.toggles, 1, 'never toggled again (a second toggle would clear it)')
  W.manual['1:2'] = nil; bus('STEP_CHANGED', 1)
  eq(W.manual['1:2'], nil, 'un-ticked by the player: left un-ticked this session')
  W.step = 2; bus('STEP_CHANGED', 2)
  eq(W.manual['2:1'], nil); eq(W.manual['2:2'], nil, 'hearth goal untouched'); eq(W.toggles, 1)
end

tests['keep hearth: a sethome already done (bound there) is not toggled'] = function()
  world(30); hills()
  W.guide.steps[1].goals[2].done = true
  bus('STEP_CHANGED', 1)
  eq(W.toggles, 0); ok(not saidHas('skipped setting'), 'silent')
end

tests['keep hearth: also on a tab switch (GUIDE_CHANGED) and for Alliance characters'] = function()
  world(10); W.faction = 'Alliance'
  W.guide = { id = 'a/loch', steps = { { goals = { { t = 'sethome', location = 'Thelsamar' } } } } }
  bus('GUIDE_CHANGED', 'a/loch')
  eq(W.manual['1:1'], 'tick')
end

tests['keep hearth: off by /omroute hearth off, back on with on; default on'] = function()
  world(30); hills()
  SlashCmdList.OMAROUTE('hearth off')
  eq(OmaRouteDB.keepHearth, false)
  bus('STEP_CHANGED', 1); fire('PLAYER_ENTERING_WORLD')
  eq(W.toggles, 0, 'off: nothing ticked')
  SlashCmdList.OMAROUTE('hearth on')
  eq(OmaRouteDB.keepHearth, true); eq(W.manual['1:2'], 'tick', 'on: ticked straight away')
  world(30); hills(); bus('STEP_CHANGED', 1); eq(OmaRouteDB.keepHearth, true, 'default on'); eq(W.manual['1:2'], 'tick')
end

tests['target list: people only (kill/loot goals, along and While you\'re here left out); other callers untouched'] = function()
  world(10)
  local B = _G.Polestar.QoL.Buttons
  local view = { index = 3, goals = { { t = 'kill', npc = 1 }, { t = 'turnin', npc = 2 }, { t = 'collect' }, { t = 'use', fromNpcs = {} } } }
  B.TargetNames(view, view.goals, true, true, 5, true)
  local g = W.tn.view.goals
  eq(g[1].t, 'omaroute-hidden', 'kill hidden'); eq(g[2].t, 'turnin', 'turn-in kept'); eq(g[3].t, 'omaroute-hidden', 'collect hidden'); eq(g[4].t, 'omaroute-hidden', 'loot-from-mob hidden')
  eq(W.tn.raw[1].t, 'omaroute-hidden', 'raw aligned'); eq(W.tn.npcs, true); eq(W.tn.here, false, 'no While you\'re here mobs'); eq(W.tn.along, 0, 'no Along the way goals during the call')
  eq(#_G.Polestar.Engine.GetAlong(), 1, 'Along the way restored after'); eq(view.goals[1].t, 'kill', 'Polestar\'s own view untouched')
  B.TargetNames(view, view.goals)
  eq(W.tn.view.goals[1].t, 'kill', 'the step key and target button calls untouched')
  _G.SlashCmdList.OMAROUTE('targets all')
  B.TargetNames(view, view.goals, true, true, 5, true)
  eq(W.tn.view.goals[1].t, 'kill', 'off: everything as before'); eq(W.tn.here, true)
end
tests['/omq asks Polestar for a quest guide and says what happened'] = function()
  world(10)
  local asked; _G.Polestar.Lookup = { Guide = function(kind, id) asked = kind .. ':' .. id; if id == 1 then return nil, 'tabs' end; return 'lookup/quest/' .. id end }
  _G.C_QuestLog = { GetTitleForQuestID = function(id) return id == 99156 and 'Rear Guard Patrol' or nil end }
  _G.SlashCmdList.OMQ('99156')
  eq(asked, 'quest:99156'); ok(saidHas('added to Polestar: Rear Guard Patrol (new tab).'), 'success line')
  _G.SlashCmdList.OMQ('1'); ok(saidHas('too many tabs'), 'says why')
  asked = nil; _G.SlashCmdList.OMQ('abc'); eq(asked, nil, 'no number, nothing asked'); ok(saidHas('needs a quest number'))
  _G.InCombatLockdown = function() return true end; _G.SlashCmdList.OMQ('99156'); ok(saidHas('in a fight'))
end
tests['/omq drop abandons a quest in the log, closes its Polestar tab, refuses in a fight'] = function()
  world(10)
  local log, closed, steps = { [99] = 4 }, {}, {}
  _G.C_QuestLog = { GetTitleForQuestID = function(id) return id == 99 and "Arugal's Folly" or nil end,
    GetLogIndexForQuestID = function(id) return log[id] end,
    SetSelectedQuest = function(id) steps[#steps + 1] = 'select ' .. id end,
    SetAbandonQuest = function() steps[#steps + 1] = 'set' end,
    AbandonQuest = function() steps[#steps + 1] = 'abandon' end }
  _G.Polestar.Engine = _G.Polestar.Engine or {}
  _G.Polestar.Engine.GetTabs = function() return { { guideId = 'route' }, { guideId = 'lookup/quest/99' } } end
  _G.Polestar.Engine.CloseTab = function(i) closed[#closed + 1] = i end
  _G.SlashCmdList.OMQ('drop 99')
  eq(table.concat(steps, ','), 'select 99,set,abandon'); eq(closed[1], 2, 'its Polestar tab closed, the route kept')
  ok(saidHas("dropped Arugal's Folly."), 'says so')
  _G.SlashCmdList.OMQ('drop 5'); ok(saidHas('is not in your quest log'), 'not in the log: nothing abandoned'); eq(#steps, 3)
  _G.InCombatLockdown = function() return true end; _G.SlashCmdList.OMQ('drop 99'); ok(saidHas('in a fight')); eq(#steps, 3)
end
tests['keep hearth: no error without Polestar, or with an old Polestar lacking the calls'] = function()
  world(30); hills()
  _G.Polestar = nil
  bus('STEP_CHANGED', 1); fire('PLAYER_ENTERING_WORLD'); SlashCmdList.OMAROUTE('hearth on')
  world(30)
  _G.Polestar = { Engine = { GetTabs = function() return {} end } }
  dofile('OmaRoute.lua'); SlashCmdList.OMAROUTE('hearth on'); fire('PLAYER_ENTERING_WORLD')
  world(30); W.guide = nil; bus('STEP_CHANGED', nil); eq(W.toggles, 0, 'no guide open')
end

local pass, fail = 0, 0
local names = {}; for n in pairs(tests) do names[#names + 1] = n end; table.sort(names)
for _, n in ipairs(names) do
  local good, err = pcall(tests[n])
  if good then pass = pass + 1; io.write('ok   ' .. n .. '\n') else fail = fail + 1; io.write('FAIL ' .. n .. '\n     ' .. tostring(err) .. "\n") end
end
io.write(pass .. ' passed, ' .. fail .. ' failed\n')
os.exit(fail == 0 and 0 or 1)
