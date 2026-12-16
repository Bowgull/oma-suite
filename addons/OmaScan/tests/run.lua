-- Offline test: OmaScan against the real ImprovedForever Auction.lua and Cheap Upgrades Scanner.lua + SuffixData.lua
-- (copies beside this file when run; not kept in this public repo). The auction house is pretend: pages of 500, a throttle.
local now, timers, frames = 0, {}, {}
strsplit = function(s, t) local o = {} for p in (t .. s):gmatch("(.-)" .. s) do o[#o + 1] = p end return table.unpack(o) end
function time() return math.floor(now) + 1797360000 end
function GetTime() return now end
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = now + s, fn = fn } end }
function CreateFrame() local f = { ev = {}, shown = true }
  function f:RegisterEvent(e) self.ev[e] = true end function f:SetScript(k, fn) self[k] = fn end
  function f:Show() self.shown = true end function f:Hide() self.shown = false end function f:IsShown() return self.shown end
  frames[#frames + 1] = f return f end
function GetNormalizedRealmName() return "R" end function GetRealmName() return "R" end function UnitName() return "Bunji" end
Enum = { AuctionHouseSortOrder = { Price = 0, Buyout = 1 } }
AuctionHouseFrame = CreateFrame()
local fired = {}
local function fire(e, ...) fired[#fired + 1] = e for _, f in ipairs(frames) do if f.ev[e] and f.OnEvent then f.OnEvent(f, e, ...) end end end
local M = { replicate = 0, queries = 0, more = 0, list = {}, got = 0, readyAt = 0, mute = false }
local function send(first) M.readyAt = now + 0.6; M.sentWhileBusy = M.sentWhileBusy or M.bad
  if M.mute then return end
  C_Timer.After(0.5, function() local page = {}
    if first then M.got = 0 end
    for i = M.got + 1, math.min(#M.list, M.got + 500) do page[#page + 1] = M.list[i] end
    M.got = M.got + #page
    if first then fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") else fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", page) end end) end
C_AuctionHouse = { ReplicateItems = function() M.replicate = M.replicate + 1 end, PostItem = function() end,
  GetNumReplicateItems = function() return 0 end, GetReplicateItemInfo = function() end, GetReplicateItemLink = function() end,
  IsThrottledMessageSystemReady = function() return now >= M.readyAt end,
  SendBrowseQuery = function() if now < M.readyAt then M.bad = true end M.queries = M.queries + 1 send(true) end,
  RequestMoreBrowseResults = function() if now < M.readyAt then M.bad = true end M.more = M.more + 1 send(false) end,
  HasFullBrowseResults = function() return M.got >= #M.list end,
  GetBrowseResults = function() local o = {} for i = 1, M.got do o[i] = M.list[i] end return o end }
local prints = {}
local viewQueries, filters = 0, 0
ImprovedForever = { db = { auction = { scan = false } }, Print = function(t) prints[#prints + 1] = t end, OnLogin = function() end,
  ItemValue = { UseAuction = function() end, Changed = function() end } }
assert(loadfile("Auction.lua"))("ImprovedForever_Auction", {})
local IF, A = ImprovedForever, ImprovedForever.Auction
IF.AuctionBuy = { results = {}, Query = function() viewQueries = viewQueries + 1 end, FilterResults = function() filters = filters + 1 end }
local ingests, statuses = {}, {}
local CU = { L = setmetatable({}, { __index = function(_, k) return k end }), db = { useOtherScans = true, scanSource = "auto" }, ahOpen = true,
  Scoring = { EQUIP = { INVTYPE_HEAD = true } }, Engine = { GetItemInfoInstant = function(id) return id, nil, nil, id >= 5000 and "INVTYPE_HEAD" or "" end } }
CU.After = C_Timer.After
function CU:SafeCall(fn, ...) return fn(...) end
CU.Count, CU.CountEvent, CU.WorkStart, CU.WorkDone = function() end, function() end, function() end, function() end
function CU:SetStatus(t) statuses[#statuses + 1] = t end function CU:Print(t) prints[#prints + 1] = t end
function CU:SavedScan() return nil end
function CU:IngestScan(list, m) ingests[#ingests + 1] = { n = #list, total = m.total, source = m.source, list = list } end
assert(loadfile("SuffixData.lua"))("CheapUpgrades", CU); assert(loadfile("Scanner.lua"))("CheapUpgrades", CU); CheapUpgrades = CU
AUX_COMPANION_DATA = { markets = { ["pvp-horde"] = { items = { [100] = { 50, 50, 90, 5, 14 } } } } }
assert(loadfile("OmaScan.lua"))("OmaScan", {})
local function run(to) while now < to do now = now + 0.1
  for _, f in ipairs(frames) do if f.shown and f.OnUpdate then f.OnUpdate(f, 0.1) end end
  for i = #timers, 1, -1 do local t = timers[i] if t and t.at <= now + 1e-9 then table.remove(timers, i) t.fn() end end end end
local pass, fail = 0, 0
local function check(n, ok) if ok then pass = pass + 1 else fail = fail + 1 end print((ok and "PASS " or "FAIL ") .. n) end
-- 12,000 plain rows, plus real "of the ..." variants from Cheap Upgrades' own table
for i = 1, 12000 do M.list[i] = { itemKey = { itemID = 99 + i, itemSuffix = 0, itemLevel = 1 }, minPrice = 50 + i % 900, totalQuantity = 3 } end
local variants, variantID = 0, nil
for id, n in pairs(CU.SuffixData.items) do if id > 20000 and not variantID then variantID = id
  for suffix in pairs(CU.SuffixData.lists[n]) do variants = variants + 1
    M.list[#M.list + 1] = { itemKey = { itemID = id, itemSuffix = suffix, itemLevel = 30 }, minPrice = 10000 + variants, totalQuantity = 1 } end end end
M.list[1].minPrice = 50
-- Cheap Upgrades after a /reload: its list from the saved scan, with what it saw since (the real Core.lua does it this way)
local upgradesSeen, realIngest
do
  local day = math.floor(time() / 86400)
  CU.History = CU.History or {}
  local db = { ["11985:14305"] = day .. ":9999", ["11985:14312"] = (day - 1) .. ":5" }
  CU.History.DB = function() return db end
  CU.SavedScan = function() return { time = time(), items = {} } end
  CU.LoadSaved = function(self) if self.loadedSaved then return end self.loadedSaved = true
    self.candidates = { { hkey = "11985:14305", price = 2500 }, { hkey = "11985:14312", price = 18999 }, { hkey = "1", price = 7 } } self:Evaluate() end
  CU.Evaluate = function(self) upgradesSeen = {} for i, c in ipairs(self.candidates or {}) do upgradesSeen[i] = c.price end end
end
fire("PLAYER_LOGIN"); fire("AUCTION_HOUSE_SHOW"); run(2)
CU:LoadSaved()
check("Cheap Upgrades after a /reload: the newest price, not the scan's old one", upgradesSeen[1] == 9999, upgradesSeen[1])
CU.SavedScan = nil
check("and an older day's price never replaces the scan's", upgradesSeen[2] == 18999 and upgradesSeen[3] == 7)
check("nothing scans by itself when the auction house opens", M.queries == 0 and M.replicate == 0)
local t0 = now
check("Scan starts", A.Scan() == true); check("a second press says already scanning", A.Scan() == false)
run(t0 + 1.2); check("the bar counts items", A.Scanning() and A.ScanText():find("items") ~= nil)
IF.AuctionBuy.FilterResults(); check("the window draws no huge list meanwhile", filters == 0)
run(t0 + 60)
check("finished", not A.Scanning()); check("never asked for every auction", M.replicate == 0); check("never asked while the server said wait", not M.bad)
check("one search, the rest in pages", M.queries == 1 and M.more == math.ceil(#M.list / 500) - 1)
local _, low, market, qty = A.Latest(100)
check("ImprovedForever has the price, usual price and count", low == 50 and market == 90 and qty == 3)
local n = A.Stats(); check("ImprovedForever priced every item (" .. n .. ")", n == 12001)
check("Cheap Upgrades read it once, all of it", #ingests == 1 and ingests[1].total == #M.list)
check("source says ImprovedForever", ingests[1] and ingests[1].source == "ImprovedForever")
local v = 0 for _, g in ipairs(ingests[1] and ingests[1].list or {}) do if g.l:find("^item:" .. variantID .. ":") then v = v + 1 end end
check("Cheap Upgrades got each 'of the' variant (" .. v .. "/" .. variants .. ")", v == variants and v > 0)
check("his own list comes back", viewQueries >= 1)
local q = M.queries; CU.Scanner:Start(); run(now + 60)
check("Cheap Upgrades' Scan AH runs the same light scan", M.queries == q + 1 and #ingests == 2 and M.replicate == 0)
CU.Scanner:Start(true); run(now + 2); IF.AuctionBuy.Query(); check("he searches: the scan stops", not A.Scanning())
run(now + 5); check("a stopped scan gives Cheap Upgrades nothing", #ingests == 2)
A.Scan(); run(now + 2); A.StopScan(); check("Stop scan stops", not A.Scanning() and #ingests == 2)
run(now + 2); M.mute = true; A.Scan(); run(now + 70); check("no answer: gives up, old prices stay", not A.Scanning() and #ingests == 2 and select(2, A.Latest(100)) == 50)
M.mute = false; run(now + 2); A.Scan(); run(now + 2); fire("AUCTION_HOUSE_CLOSED"); check("auction house closed: stops", not A.Scanning())
check("closed: won't start", A.Scan() == false); check("never a full scan in the whole test", M.replicate == 0)
-- his live price goes before the scan (2026-12-15: the Sell page said "No answer from the auction house")
run(now + 20); M.list[12001] = M.list[12001]
C_AuctionHouse.MakeItemKey = function(id) return { itemID = id } end
C_AuctionHouse.GetNumItemSearchResults = function() return 1 end
C_AuctionHouse.GetItemSearchResultInfo = function() return { buyoutAmount = 700, quantity = 1, itemKey = { itemID = 777 } } end
local sells = 0
C_AuctionHouse.SendSellSearchQuery = function() sells = sells + 1 M.readyAt = now + 0.6 C_Timer.After(0.5, function() fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 777 }) end) end
fire("AUCTION_HOUSE_SHOW"); A.Scan(); run(now + 3.1)
local got, ready = nil, nil
A.Search(777, false, 30, function(l) got = l or false end)
for _ = 1, 60 do local was = now >= M.readyAt run(now + 0.1) if not was and now >= M.readyAt then fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end end
check("price check in the middle of a scan: answered", got and got[1] and got[1].unit == 700 and sells == 1)
local before = M.more
for _ = 1, 600 do run(now + 0.1) end
check("and the scan still finishes after it", M.more > before and not A.Scanning())
check("the scan that starts by itself waits 15 minutes", A.Scan(true) == false)
check("a press still scans right away", A.Scan() == true); A.StopScan(true)
now = now + 901; check("after 15 minutes it starts by itself again", A.Scan(true) == true); A.StopScan(true)
print(pass .. " passed, " .. fail .. " failed; light scan took " .. "pages " .. (math.ceil(#M.list / 500)))
