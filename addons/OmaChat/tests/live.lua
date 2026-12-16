-- Offline test of OmaChat's live lines and the auction house switch: luajit tests/live.lua (from addons/OmaChat).
-- A small pretend WoW: time moves by hand, frames only remember their scripts. It prints every line the strip would carry.
local now, frames, texts = 0, {}, {}
local function frame(name, shown)
  local f = { scripts = {}, events = {}, kids = {}, shown = shown ~= false, alpha = 1, name = name }
  local m = {}
  function m:SetScript(k, fn) f.scripts[k] = fn end
  function m:RegisterEvent(e) f.events[e] = true end
  function m:UnregisterEvent(e) f.events[e] = nil end
  function m:Show() f.shown = true end
  function m:Hide() f.shown = false end
  function m:IsShown() return f.shown end
  function m:IsVisible() return f.shown end
  function m:HasFocus() return false end
  function m:SetAlpha(a) f.alpha = a end
  function m:GetAlpha() return f.alpha end
  function m:GetEffectiveScale() return 1 end
  function m:GetChildren() return (table.unpack or unpack)(f.kids) end
  function m:IsObjectType(t) return f.kind == t end
  function m:GetText() return f.text end
  function m:SetText(t) f.text = t end
  function m:Click() f.scripts.OnClick(f) end
  function m:CreateTexture() return frame() end
  setmetatable(f, { __index = function(_, k) return m[k] or (type(k) == "string" and k:match("^%u") and function() end or nil) end })
  frames[#frames + 1] = f
  if name then _G[name] = f end
  return f
end
CreateFrame = function(kind, name) local f = frame(name); f.kind = kind; return f end
UIParent, ChatFontNormal = frame(), {}
GetTime = function() return now end
GetPhysicalScreenSize = function() return 1920, 1080 end
InCombatLockdown = function() return false end
SetOverrideBindingClick, ClearOverrideBindings, EnumerateFrames = function() end, function() end, function() end
C_Timer = { After = function() end }; SlashCmdList = {}; date = os.date
bit = bit or { bxor = function(a, b) return 0 end, band = function(a, b) return b == 0x8000 and 0 or a end, lshift = function(a) return a end }
-- him
local me = { level = 31, xp = 6200, money = 310500, rest = false, zone = "Desolace", sub = "Shadowprey Village", points = 1 }
UnitName = function() return "Bunji" end; UnitClass = function() return "Paladin", "PALADIN" end; UnitLevel = function() return me.level end
UnitXP = function() return me.xp end; UnitXPMax = function() return 10000 end; GetMoney = function() return me.money end
IsResting = function() return me.rest end; GetRealZoneText = function() return me.zone end; GetSubZoneText = function() return me.sub end
local hand = { id = 6953, sub = 8, dps = 25.588 }
GetInventoryItemID = function(_, slot) return slot == 16 and hand and hand.id or nil end; GetInventoryItemLink = function(_, slot) return slot == 16 and hand and "link" or nil end
C_Item = { GetItemStats = function() return { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = hand.dps } end, GetItemInfoInstant = function(id) return id, "Weapon", "", "", 1, 2, hand.sub end }
local bags = {}
C_Container = { GetContainerNumSlots = function(b) return b == 0 and 16 or 18 end, GetContainerItemInfo = function(b, s) return bags[b * 100 + s] end }
GetProfessions = function() return 1, 2, nil, 4 end
GetProfessionInfo = function(i) return ({ "Herbalism", "Skinning", nil, "Fishing" })[i], nil, ({ 174, 199, 0, 20 })[i] end
C_ClassTalents = { GetActiveConfigID = function() return 1 end }
C_Traits = { GetConfigInfo = function() return { treeIDs = { 7 } } end, GetTreeCurrencyInfo = function() return { { quantity = me.points } } end,
  GetTreeNodes = function() return { 1, 2 } end, GetNodeInfo = function(_, n) return { activeRank = n == 1 and 5 or 0, entryIDs = { n } } end,
  GetEntryInfo = function(_, e) return { definitionID = e } end, GetDefinitionInfo = function(d) return { spellID = d } end }
C_Spell = { GetSpellName = function(i) return ({ "Divine Strength", "Reverence" })[i] end }

for b = 0, 4 do for s = 1, 16 do bags[b * 100 + s] = { itemID = 100000 + b * 100 + s, stackCount = 20 } end end   -- full bags: the longest list

-- what the strip would carry: table.insert/# on its own list is private, so catch each line as it is stamped
local sent, realConcat = {}, nil
local ok, err = loadfile("OmaChat.lua"); assert(ok, err)
local realDate = date; date = function(f) return realDate(f) end
ok()
local function fire(e) for _, f in ipairs(frames) do if f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f, e) end end end
-- read the strip's newest line the way Couch Mode does: from the coloured pixels
local strip = OmashuStrip
local px = {}
do
  local n = 0
  local mk = function() n = n + 1; local i, t = n, frame(); rawset(t, "SetColorTexture", function(_, r, g, b) px[i] = { math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5) } end); rawset(t, "Hide", function() px[i] = nil end); return t end
  rawset(strip, "CreateTexture", mk)
end
local seen, fitMin = {}, 99
local function look()
  local by = {}
  for i = 4, #px do for k = 1, 3 do by[#by + 1] = px[i][k] end end
  local n, at = by[2] or 0, 3
  if n > 0 then fitMin = math.min(fitMin, n) end
  for _ = 1, n do
    local id, len = by[at] * 256 + by[at + 1], by[at + 2] * 256 + by[at + 3]; at = at + 5
    local c = {}; for i = 0, len - 1 do c[#c + 1] = string.char(by[at + i]) end; at = at + len
    if not seen[id] then seen[id] = true; sent[#sent + 1] = (table.concat(c):gsub("^.-  ", "", 1)) end
  end
  return by[1] or 0
end
local function run(sec) for _ = 1, sec * 20 do now = now + .05; for i = 1, #frames do local f = frames[i]; if f.scripts.OnUpdate and f.shown then f.scripts.OnUpdate(f, .05) end end; look() end end
local function take() local t = sent; sent = {}; return t end
local function has(t, s) for _, l in ipairs(t) do if l:find(s, 1, true) then return l end end end

now = 1000; fire("PLAYER_ENTERING_WORLD"); run(30)
local a = take()
assert(has(a, "{omashu-me} Bunji|PALADIN|31|6200|10000|310500|1|0|Desolace|Shadowprey Village"), "who he is")
assert(has(a, "{omashu-skills} 1 1/1 Fishing=20;Herbalism=174;Skinning=199")); assert(has(a, "{omashu-talents} 1 1/1 Divine Strength=5"))
local slots, lists = 0, 0
for _, l in ipairs(a) do local i, n, rest = l:match("^{omashu%-bags} 1 (%d+)/(%d+) (.+)$"); if i then lists = tonumber(n); for _ in rest:gmatch("[^,]+") do slots = slots + 1 end end; assert(#l <= 160, "short lines: " .. #l) end
assert(slots == 80, "every slot of five full bags, got " .. slots)
assert(has(a, "{omashu-weapon} PALADIN|6953|8|25.59"), "what he holds")
run(20); assert(#take() == 0, "nothing changed, nothing sent")
hand = { id = 9999, sub = 5, dps = 30 }; fire("PLAYER_EQUIPMENT_CHANGED"); run(5); a = take(); assert(#a == 1 and has(a, "{omashu-weapon} PALADIN|9999|5|30.00"), "a swap, at once")
fire("PLAYER_EQUIPMENT_CHANGED"); run(5); assert(#take() == 0, "a ring changed: nothing sent")
hand = nil; fire("PLAYER_EQUIPMENT_CHANGED"); run(5); assert(has(take(), "{omashu-weapon} PALADIN|0|-1|0.00"), "empty hand")
me.money = 320000; fire("PLAYER_MONEY"); run(5); a = take(); assert(#a == 1 and a[1]:find("|320000|", 1, true), "gold only")
bags[1] = nil; fire("BAG_UPDATE_DELAYED"); run(20); a = take(); assert(has(a, "{omashu-bags} 2 1/")); assert(not has(a, "0.1.100001.20"))
bags = {}; fire("BAG_UPDATE_DELAYED"); run(6); assert(has(take(), "{omashu-bags} 3 0/0"), "empty bags")
me.rest, me.zone, me.sub = true, "Orgrimmar", "Valley of Strength"; fire("ZONE_CHANGED_NEW_AREA"); run(5); assert(has(take(), "|1|1|Orgrimmar|Valley of Strength"))
me.level, me.points = 32, 2; fire("PLAYER_LEVEL_UP"); run(8); assert(has(take(), "|PALADIN|32|")); run(200); assert(has(take(), "{omashu-me} Bunji"), "all of it again every 3 minutes")

-- the round his list takes him on: at once when it changes, quiet before there ever was one
take(); OmaTrip = "0/0"; OmaChatTrip(); run(3); assert(not has(take(), "omashu-trip"), "no round yet, nothing said")
OmaTrip = "1/2 w auction house undercity>paladin trainer undercity"; OmaChatTrip(); run(3); assert(has(take(), "{omashu-trip} 1/2 w auction house undercity>paladin trainer undercity"))
OmaTrip = "0/0"; OmaChatTrip(); run(3); assert(has(take(), "{omashu-trip} 0/0"))

-- the gold line: each change at once; a stretch of looting still waiting is replaced by its newer self
take(); for i = 1, 3 do OmaChatGold("1797100000|" .. i * 10 .. "|500|loot", i > 1) end; OmaChatGold("1797100009|-5|495|repair"); run(4); a = take()
assert(#a == 2 and has(a, "{omashu-gold} PALADIN 1797100000|30|500|loot") and has(a, "{omashu-gold} PALADIN 1797100009|-5|495|repair"), "gold lines: " .. #a)

-- what one costs, as Improved Forever just wrote it down: the belt's and the Gold page's items only, newest price, in short lines, after the rest
ImprovedForever = { Auction = { Record = function() end } }; hooksecurefunc = function(t, k, fn) local old = t[k]; t[k] = function(...) old(...); fn(...) end end; time = function() return 1797240000 end
fire("PLAYER_ENTERING_WORLD"); run(30); take(); local A = ImprovedForever.Auction
A.Record(1710, 397, 420, 50); A.Record(1710, 390, 420, 50); A.Record(117, 12, 14, 900); A.Record(2589, 12, 14, 900); A.Record(929, 99, 101, 40); run(4); a = take()
assert(#a == 1 and has(a, "{omashu-prices} 29954000 ") and has(a, "1710.390") and has(a, "929.99") and has(a, "2589.12") and not has(a, "117.12"), "prices: " .. tostring(a[1]))
for i = 1, 300000 do A.Record(i, i, i, 1) end; run(60); a = take(); local got = 0
for _, l in ipairs(a) do assert(#l <= 170); if l:find("omashu-prices", 1, true) then for _ in l:gmatch("%d+%.%d+") do got = got + 1 end end end; assert(got == 235, "a whole scan: " .. got); run(5); assert(not has(take(), "omashu-prices"), "once each")

-- the auction house: aux in front, the phone's switch presses aux's own buttons
AuctionHouseFrame, aux_frame = frame(), frame(); AuctionHouseFrame.alpha, AuctionHouseFrame.SearchBar = 0, false; aux_frame.kids, AuctionHouseFrame.kids = { frame() }, { frame() }
local toGame, toAux = aux_frame.kids[1], AuctionHouseFrame.kids[1]
toGame.kind, toGame.text, toAux.kind, toAux.text = "Button", "|cff00aaffBlizzard UI|r", "Button", "auxForever"
toGame:SetScript("OnClick", function() aux_frame:Hide(); AuctionHouseFrame:SetAlpha(1) end)
toAux:SetScript("OnClick", function() aux_frame:Show(); AuctionHouseFrame:SetAlpha(0) end)
local function flags() run(1); return look() end
assert(flags() == 0); fire("AUCTION_HOUSE_SHOW"); assert(flags() == 2, "aux in front")
OmashuAhSwap:Click(); assert(not aux_frame:IsShown()); assert(flags() == 10, "the game's window")
OmashuAhSwap:Click(); assert(aux_frame:IsShown()); assert(flags() == 2)
fire("AUCTION_HOUSE_CLOSED"); assert(flags() == 0)
print("OmaChat live: ok (" .. lists .. " bag lines for five full bags, at least " .. fitMin .. " line on the strip)")
