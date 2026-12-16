-- OmaBook: what the Paladin Book on the phone remote needs, saved with the character (Bowgull 2026-11-26, sheet 18).
-- Read-only: it never changes a setting, a bar or a bag. It gathers the character's state into OmaBookDB.json, one
-- JSON string, kept fresh in memory and written to disk by the game itself on /reload and logout. Couch Mode reads that
-- file (GET /book) and Aang turns it into the book. Nothing here is live: the book says "as of your last reload".
--
--   json = { v, at, name, realm, faction, class, zone, level, money (copper), xp, xpMax, unspent, talents = { [name] = rank },
--            spells = { name, ... }, train = { { name, lvl, rank, cost, id } }, fresh = { name, ... }, skills = { [name] = rank }, caps = { [profession] = max rank }, weapon = { id, name, dps }, bags = { [itemID] = count },
--            done = { [questID] = true }, log = { questID, ... }, cu = { rich, max, list = { { id, name, slot, price, pct } } } }

local V = 1
-- the class quests whose completion the book checks (from Polestar's own Forever paladin guides)
local QUESTS = { 2998, 1806, 78093, 1661, 8418, 7647 }   -- Tome of Divinity (Redemption), Verigan's Fist, Cloak of the Divine Storm, Tome of Nobility, Holy Mightstone, Charger
-- the Forsaken (Horde) paladin's (2026-11-27, Polestar's Horde guides): Bandarion Keep start and end, A Lesson in
-- Divinity start and end (Redemption), A Moon-Kissed Blade, Old Fire-Eye (Wolfsbane), A Paladin's Steed, Justice and Retribution
for _, q in ipairs({ 99152, 95803, 94427, 94441, 95036, 95140, 94971, 97185 }) do QUESTS[#QUESTS + 1] = q end

local function try(f) local ok, r = pcall(f); if ok then return r end end

-- a small JSON writer: tables with string keys become objects, sequences become arrays
local function esc(s) return (s:gsub('[%c"\\]', function(c)
  if c == '"' then return '\\"' elseif c == '\\' then return '\\\\' elseif c == '\n' then return '\\n' end
  return string.format('\\u%04x', c:byte()) end)) end
local function enc(v)
  local t = type(v)
  if t == 'string' then return '"' .. esc(v) .. '"' end
  if t == 'number' then if v ~= v or v == math.huge or v == -math.huge then return 'null' end; return (v % 1 == 0) and string.format('%d', v) or string.format('%.14g', v) end
  if t == 'boolean' then return tostring(v) end
  if t ~= 'table' then return 'null' end
  local n = #v
  if n > 0 or next(v) == nil then
    local out = {}; for i = 1, n do out[i] = enc(v[i]) end; return '[' .. table.concat(out, ',') .. ']'
  end
  local keys = {}; for k in pairs(v) do keys[#keys + 1] = tostring(k) end; table.sort(keys)
  local out = {}
  for _, k in ipairs(keys) do local x = v[k]; if x == nil then x = v[tonumber(k)] end; out[#out + 1] = '"' .. esc(k) .. '":' .. enc(x) end
  return '{' .. table.concat(out, ',') .. '}'
end

local function spellName(id) return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and (GetSpellInfo(id))) end

local function talents()
  local ranks, unspent = {}, 0
  local cfg = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
  local info = cfg and C_Traits.GetConfigInfo(cfg)
  for _, tree in ipairs(info and info.treeIDs or {}) do
    for _, c in ipairs(C_Traits.GetTreeCurrencyInfo and C_Traits.GetTreeCurrencyInfo(cfg, tree, false) or {}) do unspent = unspent + (c.quantity or 0) end
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
      local n = C_Traits.GetNodeInfo(cfg, nodeID)
      local rank = n and (n.activeRank or n.ranksPurchased or 0) or 0
      if rank > 0 then
        local entry = n.activeEntry and n.activeEntry.entryID or (n.entryIDs and n.entryIDs[1])
        local e = entry and C_Traits.GetEntryInfo(cfg, entry)
        local def = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
        local sid = def and (def.spellID or def.overriddenSpellID)
        local name = sid and spellName(sid)
        if name then ranks[name] = rank end
      end
    end
  end
  return ranks, unspent
end

-- known spells, plus the spellbook's "future" spells you're already high enough to learn (train) or will be soon
local knownNames = {}
local function spells()
  local out, seen, train, names = {}, {}, {}, {}
  local future = Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
  local flyout = Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout
  local function known(n, passive)
    names[n] = true   -- passives too (Parry), for the trainer list below
    if not seen[n] and not passive then seen[n] = true; out[#out + 1] = n end
  end
  local level = UnitLevel('player') or 0
  if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
    for t = 1, C_SpellBook.GetNumSpellBookSkillLines() do
      local line = C_SpellBook.GetSpellBookSkillLineInfo(t)
      for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local s = C_SpellBook.GetSpellBookItemInfo(i, Enum.SpellBookSpellBank.Player)
        if s and s.name and future and s.itemType == future then
          local lvl = s.spellID and C_Spell.GetSpellLevelLearned and C_Spell.GetSpellLevelLearned(s.spellID)
          if lvl and lvl > 0 and lvl <= level + 2 then train[#train + 1] = { name = s.name, lvl = lvl } end
        elseif s and flyout and s.itemType == flyout then
          -- a spellbook folder ("Auras", "Blessings") is not a spell: the spells inside it are
          local fid = s.actionID
          local slots
          if fid and GetFlyoutInfo then slots = select(3, GetFlyoutInfo(fid)) end
          for k = 1, slots or 0 do
            local sid, _, isKnown, name = GetFlyoutSlotInfo(fid, k)
            name = name or (sid and spellName(sid))
            if isKnown and name then known(name) end
          end
        elseif s and s.name then known(s.name, s.isPassive) end
      end
    end
  end
  if #out > 0 then knownNames = names end   -- a spellbook read empty (the game shutting down) keeps the last good list
  table.sort(out)
  table.sort(train, function(a, b) if a.lvl ~= b.lvl then return a.lvl < b.lvl end return a.name < b.name end)
  return out, train
end

-- weapon skills and professions. Forever has no GetSkillLineInfo (checked in game 2026-11-26): a weapon skill is a
-- spell you know (IsPlayerSpell), and professions such as First Aid come from GetProfessions / GetProfessionInfo.
local WEAPON_SPELLS = { [196] = 'Axes', [197] = 'Two-Handed Axes', [198] = 'Maces', [199] = 'Two-Handed Maces', [200] = 'Polearms',
  [201] = 'Swords', [202] = 'Two-Handed Swords', [227] = 'Staves', [1180] = 'Daggers' }
-- What the class trainer has for you now: Polestar's Forever trainer lists (QoL/ClassSpells.lua via Spells.NewAt), every
-- level up to yours, spells you don't know yet (a higher rank only once the rank below is known or bought with it).
-- rank 0 or 1 = a spell you've never had; 2+ = an upgrade. nil when Polestar isn't there (the spellbook list is used).
local function trainable(level)
  local S = rawget(_G, 'Polestar') and Polestar.QoL and Polestar.QoL.Spells
  if not (S and S.NewAt) then return nil end
  local out = {}
  for lvl = 1, level do
    for _, e in ipairs(S.NewAt(lvl) or {}) do
      local name = spellName(e.id)
      -- a first rank Polestar lists by another spell ID than the one in the spellbook (Forever's Judgement) is known
      -- and a rank already bought (IsPlayerSpell on that rank's own ID) is never listed again
      if name and not ((e.rank or 0) <= 1 and knownNames[name]) and not (IsPlayerSpell and IsPlayerSpell(e.id)) then out[#out + 1] = { name = name, lvl = lvl, rank = e.rank or 0, cost = e.cost or 0, id = e.id } end
    end
  end
  return out
end

local function skills()
  local out = {}
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local name, header, _, rank = GetSkillLineInfo(i)
      if name and not header then out[name] = rank end
    end
  end
  local known = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
  if known then for id, name in pairs(WEAPON_SPELLS) do if out[name] == nil and known(id) then out[name] = 1 end end end
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }   -- primary 1, primary 2, archaeology, fishing, cooking, first aid: any may be nil
    for k = 1, 8 do
      local i = list[k]
      if i then
        local name, _, rank = GetProfessionInfo(i)
        if name then out[name] = rank end
      end
    end
  end
  return out
end

-- each profession's current cap (75, 150, 225...): the phone's "train the next rank" card (2026-11-28)
local function caps()
  local out = {}
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }
    for k = 1, 8 do
      local i = list[k]
      if i then
        local name, _, _, max = GetProfessionInfo(i)
        if name and type(max) == 'number' and max > 0 then out[name] = max end
      end
    end
  end
  return out
end

local function weapon()
  local id = GetInventoryItemID and GetInventoryItemID('player', 16)
  if not id then return nil end
  local link = GetInventoryItemLink('player', 16)
  local stats = link and ((C_Item and C_Item.GetItemStats and C_Item.GetItemStats(link)) or (GetItemStats and GetItemStats(link))) or {}
  local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (link and link:match('%[(.-)%]'))
  -- weapon subclass (4 one-hand mace, 5 two-hand mace, 6 polearm, 1 two-hand axe, 8 two-hand sword...): picks the stone
  local sub = C_Item and C_Item.GetItemInfoInstant and select(7, C_Item.GetItemInfoInstant(id))
  return { id = id, name = name, dps = stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT, sub = sub }
end

local function bags()
  local out = {}
  local slots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
  for bag = 0, 4 do
    for slot = 1, (slots(bag) or 0) do
      local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then out[tostring(info.itemID)] = (out[tostring(info.itemID)] or 0) + (info.stackCount or 1) end
    end
  end
  return out
end

local function quests()
  local done, log = {}, {}
  local isDone = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
  for _, q in ipairs(QUESTS) do if isDone and isDone(q) then done[tostring(q)] = true end end
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
      local q = C_QuestLog.GetInfo(i)
      if q and not q.isHeader and q.questID then log[#log + 1] = q.questID end
    end
  end
  return done, log
end

-- Cheap Upgrades' own list (CheapUpgrades.results: link, name, slot, price, pct), the ten best, and its mode
local function cheapUpgrades()
  local cu = rawget(_G, 'CheapUpgrades')
  if type(cu) ~= 'table' then return nil end
  local list, at = {}, {}
  for _, r in ipairs(type(cu.results) == 'table' and cu.results or {}) do
    local id = type(r.link) == 'string' and tonumber(r.link:match('item:(%d+)'))
    local row = { id = id, name = r.name, slot = r.slot, price = r.price, pct = r.pct }
    local k = r.name or id
    if k and at[k] then   -- the same item from two sellers: keep the cheaper one
      local old = list[at[k]]
      if (row.price or math.huge) < (old.price or math.huge) then list[at[k]] = row end
    elseif #list < 10 then list[#list + 1] = row; if k then at[k] = #list end end
  end
  local db = type(cu.db) == 'table' and cu.db or {}
  return { rich = db.richMode and true or false, max = db.maxPrice, list = list }
end

local function gather()
  local d = { v = V, at = time(), name = UnitName('player'), realm = GetRealmName(), faction = (UnitFactionGroup('player')),
    class = select(2, UnitClass('player')), zone = GetRealZoneText and GetRealZoneText() or nil, level = UnitLevel('player'), money = GetMoney and GetMoney() or nil, xp = UnitXP('player'), xpMax = UnitXPMax('player') }
  d.talents, d.unspent = {}, 0
  local ok, t, u = pcall(talents); if ok then d.talents, d.unspent = t, u end
  d.spells, d.train = {}, {}
  local ok3, sp, tr = pcall(spells); if ok3 then d.spells, d.train = sp, tr end
  local ok4, pt = pcall(trainable, d.level or 0); if ok4 and pt then d.train = pt end
  d.skills = try(skills) or {}
  d.caps = try(caps) or {}
  d.weapon = try(weapon)
  d.bags = try(bags) or {}
  local ok2, done, log = pcall(quests); if ok2 then d.done, d.log = done, log end
  d.cu = try(cheapUpgrades)
  return d
end

-- the last good read: while the game shuts the interface down (a reload or logout) some lists come back empty, so
-- an empty skills or spells list then keeps the one read a moment earlier
local last = {}
local base             -- the spells known when this session started (the first good read after a login or reload)
local function save()
  local ok, d = pcall(gather)
  if not ok then return end
  -- A real logout (not a /reload) wipes the game's answers before this runs: no gold, no xp, no talents, no bags (seen
  -- 2026-12-12). Writing that would lose the good read from seconds ago, so the one already here stays.
  if (d.money or 0) == 0 and (d.xpMax or 0) == 0 and next(d.talents or {}) == nil and next(d.bags or {}) == nil then return end
  OmaBookDB = OmaBookDB or {}
  -- "fresh" = learned since this session began. The game writes this save at the next reload, so the phone shows
  -- those spells as new from that reload until the one after it (Bowgull: "new for that level, next reload it goes away").
  if not base and type(d.spells) == 'table' and #d.spells > 0 then base = {}; for _, n in ipairs(d.spells) do base[n] = true end end
  d.fresh = {}
  if base then for _, n in ipairs(d.spells or {}) do if not base[n] then d.fresh[#d.fresh + 1] = n end end end
  for _, k in ipairs({ 'skills', 'spells' }) do
    if type(d[k]) == 'table' and next(d[k]) == nil and type(last[k]) == 'table' and next(last[k]) ~= nil then d[k] = last[k] end
  end
  last = d
  OmaBookDB = OmaBookDB or {}
  OmaBookDB.json = enc(d)
  OmaBookDB.at = d.at
end
_G.OmaBook = { save = save, enc = enc }   -- for the offline tests

-- saved at login (once the game has settled), level-ups, bag and spell changes (gently), and just before logout
local f = CreateFrame('Frame')
local queued = false
local function soon() if queued then return end; queued = true; C_Timer.After(3, function() queued = false; save() end) end
for _, e in ipairs({ 'PLAYER_ENTERING_WORLD', 'PLAYER_LEVEL_UP', 'BAG_UPDATE_DELAYED', 'SPELLS_CHANGED', 'TRAIT_CONFIG_UPDATED', 'QUEST_TURNED_IN', 'PLAYER_EQUIPMENT_CHANGED', 'PLAYER_MONEY', 'ZONE_CHANGED_NEW_AREA', 'PLAYER_LOGOUT' }) do
  f:RegisterEvent(e)
end
f:SetScript('OnEvent', function(_, e) if e == 'PLAYER_LOGOUT' then save() else soon() end end)
