-- Offline: ExactPrice against ImprovedForever's real Auction.lua and Cheap Upgrades' real SuffixData.lua + History.lua
-- (copies beside this file when run; not kept in this public repo). Ring prices: his scan of 2026-12-15.
local now, timers, frames = 0, {}, {}
strsplit = function(s, t) local o = {} for p in (t .. s):gmatch("(.-)" .. s) do o[#o + 1] = p end return table.unpack(o) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
local T0 = 1797363147
function time() return T0 + now end function GetTime() return now end
C_Timer = { After = function(s, fn) timers[#timers + 1] = fn end }
function CreateFrame() local f = { ev = {} } function f:RegisterEvent(e) self.ev[e] = true end function f:SetScript(k, fn) self[k] = fn end
  function f:Show() end function f:Hide() end function f:IsShown() return true end frames[#frames + 1] = f return f end
local function fire(e, ...) for _, f in ipairs(frames) do if f.ev[e] and f.OnEvent then f.OnEvent(f, e, ...) end end end
function GetNormalizedRealmName() return "R" end function GetRealmName() return "R" end function UnitName() return "Bunji" end function UnitFactionGroup() return "Horde" end
Enum = { AuctionHouseSortOrder = { Price = 0, Buyout = 1 }, AuctionStatus = { Active = 0, Sold = 1 } } C_Item = { GetItemMaxStackSizeByID = function() return 1 end }
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0
local up, owned, bag = {}, {}, {}
C_Container = { GetContainerNumSlots = function() return #bag end, GetContainerItemInfo = function(_, s) return bag[s] end }
C_AuctionHouse = { ReplicateItems = function() end, PostItem = function() end, IsThrottledMessageSystemReady = function() return true end,
  MakeItemKey = function(id) return { itemID = id } end, SendSellSearchQuery = function() end, SendSearchQuery = function() end,
  SendBrowseQuery = function() end, RequestMoreBrowseResults = function() end, HasFullBrowseResults = function() return true end, GetBrowseResults = function() return {} end,
  GetOwnedAuctions = function() return owned end,
  GetNumItemSearchResults = function() return #up end, GetItemSearchResultInfo = function(_, i) return up[i] end, SupportsCopperValues = function() return true end }
local judged
ImprovedForever = { db = { auction = { scan = false, pricing = "undercut", undercut = "1" } }, Print = function() end, OnLogin = function() end,
  ItemValue = { UseAuction = function(d) judged = d end, Changed = function() end } }
local IF = ImprovedForever
assert(loadfile("Auction.lua"))("x", {})
local A = IF.Auction
IF.ItemValue.Judge = function(b, s, opts) local p = judged.price(bag[s].itemID) return { ah = p, verdict = not p and "unknown" or p > 5000 and "auction" or "vendor" } end
local CU = { L = setmetatable({}, { __index = function(_, k) return k end }), db = {}, loginDone = true }
CU.WorkStart, CU.WorkDone, CU.After = function() return 0 end, function() end, function(_, fn) fn() end
assert(loadfile("SuffixData.lua"))("CheapUpgrades", CU); assert(loadfile("History.lua"))("CheapUpgrades", CU); CheapUpgrades = CU
local DAY = math.floor(T0 / 86400)
local STR, BOAR, SEVEN, FIVE = 12732, 12725, 12719, 12724   -- bonus lists
local function suffix(b) for s, l in pairs(CU.SuffixData.lists[CU.SuffixData.items[11985]]) do if l == b then return s end end end
CU.db.history = { [CU.History.RealmKey()] = { ["11985:" .. suffix(STR)] = DAY .. ":18999", ["11985:" .. suffix(BOAR)] = DAY .. ":2500", ["11985:" .. suffix(SEVEN)] = DAY .. ":9999", ["2447"] = DAY .. ":10" } }
A.Realm().items[11985] = { [DAY - 1] = "2543:6818:45", [DAY] = "2500:3243:36", [DAY - 2] = "2844:5941:48" }
A.Realm().items[2447] = { [DAY] = "10:12:900" }
local NAME = { [STR] = "Cerulean Ring of Strength", [BOAR] = "Cerulean Ring of Cheap", [SEVEN] = "Cerulean Ring of Seven", [FIVE] = "Cerulean Ring of Five", [99999] = "Cerulean Ring of Nobody" }
local function link(b) return "|cnIQ2:|Hitem:11985::::::::31:1486:::1:" .. b .. "::::::|h[" .. NAME[b] .. "]|h|r" end
local HERB = "|cnIQ1:|Hitem:2447::::::::31:1486::::::::::|h[Peacebloom]|h|r"
local pass, fail = 0, 0
local function check(n, ok, got) if ok then pass = pass + 1 else fail = fail + 1 end print((ok and "PASS " or "FAIL ") .. n .. (ok and "" or "   got " .. tostring(got))) end
check("BUG as it was: any ring's usual price is 59s 41c", A.MarketPrice(11985) == 5941)

-- the pages, as ImprovedForever draws them
A.Money = function(c) return tostring(c) end
local function text(v) return { v = v, SetText = function(t, x) t.v = x end, GetText = function(t) return t.v end } end
local function frame(o) o.kids = o.kids or {} o.regions = o.regions or {} o.GetChildren = function() return table.unpack(o.kids) end o.GetRegions = function() return table.unpack(o.regions) end
  o.IsShown = function() return not o.hidden end o.GetScript = function(_, k) return o[k] end return o end
local focus
local ST = { FocusedItem = function() return focus end, Show = function() end, Hide = function() end } IF.AuctionSellTab = ST
local function listRow(l, section) return frame({ icon = {}, name = text(), value = text(), headerInfo = text(), line = { entry = { link = l, name = "Cerulean Ring", section = section, count = 1 } } }) end
local R1, R2, R3 = listRow(link(STR), "keep"), listRow(link(99999), "keep"), listRow(HERB, "profit")
local head = frame({ name = text(), info = text(), price = text() })
ST.frame = frame({ kids = { frame({ kids = { R1, R2, R3 } }), head } })
ST.Render = function() for _, r in ipairs({ R1, R2, R3 }) do r.name:SetText(r.line.entry.name) r.value:SetText("OLD") end head.name:SetText("Cerulean Ring") end
local D, usualShown, drawn
local BY = { Render = function() drawn = (drawn or 0) + 1 end, DetailItemID = function() return D and D.id end }
IF.AuctionBuy = BY
function BY.SearchItem() A.Search(D.id, false, nil, function(l) D.listings = l end, D.key) end
-- his own auctions, in an order of the page's own
local OW, sel, pageList, f1 = {}, 1, {}, nil
local rowsO = {}
for i = 1, 4 do rowsO[i] = frame({ icon = {}, name = text(), state = text(), time = text(), price = text(), focus = {} })
  rowsO[i].focus.IsShown = function() return rowsO[i].index == sel end
  rowsO[i].OnClick = function(self) sel = self.index BY.Render() end end
local summary = text("")
OW.frame = frame({ kids = { frame({ kids = rowsO }) }, regions = { summary } })
OW.FocusedItem = function() return pageList[sel] and pageList[sel].itemLink end OW.HoldProgress = function() return nil end
OW.Render = function() local n = 0
  for i, r in ipairs(rowsO) do local a = pageList[i] r.hidden = not a r.index = a and i
    if a then r.name:SetText("Cerulean Ring") r.price:SetText(tostring(a.buyoutAmount)) local d, low = A.Latest(a.itemKey.itemID)
      if a.status ~= 1 and low and low < a.buyoutAmount then n = n + 1 r.state:SetText("OLD Undercut: " .. low) else r.state:SetText("OLD") end end end
  summary:SetText(#pageList .. " up  ·  0 sold  ·  worth 1" .. (n > 0 and ("  ·  |cffff7a5c" .. n .. " undercut|r") or "")) end
IF.AuctionOwned = OW

local ns = {}
assert(loadfile("OmaScan.lua"))("OmaScan", ns)
assert(loadfile("ExactPrice.lua"))("OmaScan", ns)
check("loads", ns.exact ~= nil and ns.kind ~= nil)
if not ns.exact then print("stopped") return end
local K = "11985:" .. suffix(STR)
check("a link knows its kind", ns.exact.key(link(STR)) == K, ns.exact.key(link(STR)))

local function row(b, price, own) return { buyoutAmount = price, quantity = 1, containsOwnerItem = own, auctionID = price, itemLink = link(b), itemKey = { itemID = 11985, itemLevel = 30, itemSuffix = suffix(b) } } end
local function answer() fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 11985 }) end
local function sell(b) focus = link(b) ST.Show() local got A.Search(11985, false, 30, function(l) got = l end) answer() return got, A.Suggest(11985, got, 900) end
-- Sell page
focus = link(STR) ST.Show() ST.Render()
check("Sell list: full name", R1.name.v == "Cerulean Ring of Strength", R1.name.v)
check("Sell list: 1g 80s 49c after the cut", R1.value.v == "≈ 18049", R1.value.v)
check("Sell list: a kind nobody has seen: ?", (R2.value.v or ""):find("?", 1, true) ~= nil, R2.value.v)
check("Sell list: herbs untouched", R3.value.v == "OLD" and R3.name.v == "Cerulean Ring")
check("Sell: name on top", head.name.v == "Cerulean Ring of Strength")
check("Sell chart: only that kind's days", #A.History(11985) == 1 and A.History(11985)[1].lowest == 18999)
ST.Hide()
up = {} local l, price, presets, warn, key = sell(STR)
check("Sell, none up: today's lowest 1g 89s 99c", price == 18999 and key == "last", price)
price = A.Suggest(11985, nil, 900) check("Sell, no answer: 1g 89s 99c, never 59s", price == 18999, price)
up = { row(BOAR, 2500), row(SEVEN, 9999), row(STR, 19500), row(STR, 21000) }
l, price, presets, warn, key = sell(STR)
check("Sell: only Strength auctions", #l == 2 and l[1].unit == 19500)
check("Sell: 1c under the cheapest Strength", price == 19499 and key == "undercut", price)
l, price = sell(BOAR) check("Sell: the cheap one stays cheap", price == 2499, price)
l, price, presets, warn, key = sell(99999) check("Sell: unknown kind says so, no other kind's price", key == nil and (warn or ""):find("exact kind") ~= nil, warn)
up = { row(STR, 19500, true), row(STR, 21000) } l, price = sell(STR) check("Sell: his own is lowest: matched", price == 19500, price)
check("his own price never goes in the book", select(2, ns.exact.latest(K)) == 21000, select(2, ns.exact.latest(K)))
sell(STR) A.SetMyPrice(11985, 17500)
check("a price set by hand stays with its kind", select(2, sell(STR)) == 17500 and select(2, sell(BOAR)) ~= 17500)
bag = { { itemID = 11985, hyperlink = link(STR) }, { itemID = 11985, hyperlink = link(BOAR) }, { itemID = 2447, hyperlink = HERB } } now = now + 1
check("Sell sums: what he carries, kind by kind", math.abs(A.UnitNet(11985) * 2 - (21000 + 2500) * 0.95) < 2, A.UnitNet(11985))
ST.Hide()
-- keep / sell / vendor
check("sorting: Strength is worth the auction house", IF.ItemValue.Judge(0, 1, { auction = true }).verdict == "auction")
check("sorting: the cheap one isn't", IF.ItemValue.Judge(0, 2, { auction = true }).verdict == "vendor")
check("sorting: herbs as before", math.abs(IF.ItemValue.Judge(0, 3, { auction = true }).ah - 11.4) < 0.01)
bag[1].hyperlink = link(99999)
check("sorting: unknown kind on the Sell page: unknown", IF.ItemValue.Judge(0, 1, { auction = true }).verdict == "unknown")
check("junk check: unknown kind keeps the old guard", IF.ItemValue.Judge(0, 1).ah ~= nil)
-- Buy page
up = { row(STR, 16000), row(STR, 21000) }
D = { id = 11985, key = { itemID = 11985, itemSuffix = suffix(STR) } } BY.SearchItem() answer()
check("Buy: usual price is Strength's", A.MarketPrice(11985) == 16000, A.MarketPrice(11985))
check("Buy: every auction of the opened kind still there", #D.listings == 2)
D = { id = 11985, key = { itemID = 11985, itemSuffix = suffix(SEVEN) } } up = {} BY.SearchItem() answer()
check("Buy: another kind opened: its own price", A.MarketPrice(11985) == 9999, A.MarketPrice(11985))
D = { id = 2447, key = { itemID = 2447 } } up = {} BY.SearchItem() fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2447 })
check("Buy: herbs as before", A.MarketPrice(2447) == 12) D = nil
-- his Auctions page: three rings with one name, two at the same price
local function mineA(b, price, id, st) return { auctionID = id, status = st or 0, buyoutAmount = price, quantity = 1, itemLink = link(b), itemKey = { itemID = 11985, itemSuffix = suffix(b) } } end
local a1, a2, a3 = mineA(STR, 5941, 1), mineA(BOAR, 5941, 2), mineA(SEVEN, 5941, 3)
owned, pageList, sel = { a1, a2, a3 }, { a3, a1, a2 }, 2
drawn = 0 OW.Render()
check("Auctions: each row its own full name", rowsO[1].name.v == NAME[SEVEN] and rowsO[2].name.v == NAME[STR] and rowsO[3].name.v == NAME[BOAR], rowsO[2].name.v)
check("Auctions: Strength at 59s is not undercut, it's far under its price", rowsO[2].state.v:find("-63%", 1, true) ~= nil, rowsO[2].state.v)
check("Auctions: the cheap one is undercut by its own kind", rowsO[3].state.v:find("Undercut: 2500", 1, true) ~= nil, rowsO[3].state.v)
check("Auctions: counts 1 undercut, not 3", summary.v:find("1 undercut", 1, true) ~= nil and not summary.v:find("3 undercut", 1, true), summary.v)
check("Auctions: his pick didn't move, nothing drawn on the way", sel == 2 and drawn == 0)
OW.HoldProgress = function() return 0.4 end sel = 3 OW.Render()
check("Auctions: while he holds to cancel, the page is left alone", sel == 3 and rowsO[1].name.v == "Cerulean Ring")
OW.HoldProgress = function() return nil end
-- 2026-12-15: his Boar rings went up at 25s because the 2:31 scan's price stood in for the real one, 99s 99c by then
do
  local B = "11985:" .. suffix(BOAR)
  local function seen(price, fresh, own) ns.kind({ itemKey = { itemID = 11985, itemSuffix = suffix(BOAR) }, minPrice = price, totalQuantity = 1, containsOwnerItem = own }, fresh) end
  seen(2500, {}) check("a scan finds a Boar ring at 25s", select(2, ns.exact.latest(B)) == 2500)
  local browse = C_AuctionHouse.GetBrowseResults
  C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = 11985, itemSuffix = suffix(BOAR) }, minPrice = 9999, totalQuantity = 1 } } end
  fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") C_AuctionHouse.GetBrowseResults = browse
  check("it sells; his own search sees 99s 99c: that is the price now", select(2, ns.exact.latest(B)) == 9999, select(2, ns.exact.latest(B)))
  up = {} local _, p = sell(BOAR) check("no Boar ring up, Sell offers 99s 99c, never the old 25s", p == 9999, p) ST.Hide()
  seen(2500, {}) seen(9999, {}) check("a later scan replaces an earlier one too", select(2, ns.exact.latest(B)) == 9999)
  local f = {} seen(9000, f) seen(9500, f) check("two rows in one scan: the cheaper one", select(2, ns.exact.latest(B)) == 9000)
  seen(1, {}, true) check("his own listing is never the price", select(2, ns.exact.latest(B)) == 9000)
  A.Record(2447, 5, 9, 10) A.Record(2447, 11, 12, 10) check("herbs too: the cheap ones sold, the newest look counts", select(2, A.Latest(2447)) == 11, select(2, A.Latest(2447)))
end
-- scans over days
ns.kind({ itemKey = { itemID = 11985, itemSuffix = suffix(STR) }, minPrice = 15000, totalQuantity = 1 })
check("scan: today's lowest", select(2, ns.exact.latest(K)) == 15000)
for i = 1, 30 do now = now + 86400 ns.kind({ itemKey = { itemID = 11985, itemSuffix = suffix(STR) }, minPrice = 20000 + i, totalQuantity = 1 }) end
local store = OmaScanDB.kinds[CU.History.RealmKey()]
local _, n = store[K]:gsub(":", "") check("the book keeps 14 days, no more", n == 14, n)
check("usual price: the middle of those days", ns.exact.usual(K) == 20024, ns.exact.usual(K))
focus = link(BOAR) ST.Show() check("a month old price isn't used", A.MarketPrice(11985) == nil, A.MarketPrice(11985)) ST.Hide()
local ok = true
for _ = 1, 3 do for id, n in pairs(CU.SuffixData.items) do for s in pairs(CU.SuffixData.lists[n]) do ns.kind({ itemKey = { itemID = id, itemSuffix = s }, minPrice = 5000, totalQuantity = 1 }) end break end end
CheapUpgrades = nil focus = link(STR) check("Cheap Upgrades off: no error", pcall(function() ST.Show() ST.Render() A.Suggest(11985, nil, 900) A.UnitNet(11985) OW.Render() ST.Hide() end))
print(pass .. " passed, " .. fail .. " failed")
