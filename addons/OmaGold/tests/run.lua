-- Offline test of OmaGold: luajit tests/run.lua (from addons/OmaGold). A small pretend WoW whose clock moves by hand.
local now, gold, timers, onEvent = 0, 100000, {}, nil
local function reset() timers, OmaGoldDB, gold, now = {}, nil, 100000, 100 end
GetTime = function() return now end; time = function() return 1797100000 + math.floor(now) end
GetMoney = function() return gold end; UnitName = function(u) return u == "player" and "Bunji" or "Innkeeper Sikewa" end
GetRealmName = function() return "Test" end; InRepairMode = function() return false end
C_Timer = { After = function(s, fn) timers[#timers + 1] = { now + s, fn } end }
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(_, _, fn) onEvent = fn end } end
hooksecurefunc = function(t, k, fn)
  if type(t) == "string" then t, k, fn = _G, t, k end
  local old = t[k]; t[k] = function(...) old(...); fn(...) end
end
local nop = function() end
RepairAllItems, BuyMerchantItem, BuybackItem, BuyTrainerService, TakeTaxiNode = nop, nop, nop, nop, nop
TakeInboxMoney, AutoLootMailItem, TakeInboxItem, SendMail = nop, nop, nop, nop
GetMerchantItemLink = function() return "|cff|Hitem:159::|h[Refreshing Spring Water]|h|r" end
GetTrainerServiceCost = function() return 1800 end; GetTrainerServiceInfo = function() return "Holy Light" end
TaxiNodeCost = function() return 730 end; TaxiNodeName = function() return "Thunder Bluff" end
GetSendMailMoney = function() return 20000 end; GetSendMailPrice = function() return 30 end
local mail = {}
AUCTION_EXPIRED_MAIL_SUBJECT, AUCTION_REMOVED_MAIL_SUBJECT = "Auction expired: %s", "Auction cancelled: %s"
GetInboxItem = function(i) local m = mail[i]; if m.goods then return "Thick Leather", m.goods, 1, m.n end end
GetInboxHeaderInfo = function(i) local m = mail[i]; return nil, nil, m.from, m.subject, m.money, m.cod or 0, 1, nil, nil, nil, nil, m.reply end
GetInboxInvoiceInfo = function(i) local m = mail[i]; if m.item then return "seller", m.item, "x", 1, 1, 45, 80, nil, nil, nil, 5 end end
GetTargetTradeMoney, GetPlayerTradeMoney = function() return 500 end, function() return 0 end
C_Item = { GetItemInfo = function(id) return "Item " .. id, nil, nil, nil, nil, nil, nil, nil, nil, nil, 25 end,
  GetItemInfoInstant = function() return 1, 2, 3, 4, 5, 7 end, GetItemID = function() return 3369 end }
C_Container = { UseContainerItem = nop, GetContainerItemInfo = function() return { itemID = 4234, stackCount = 4 } end }
C_AuctionHouse = { PlaceBid = nop, ConfirmCommoditiesPurchase = nop, PostItem = nop, PostCommodity = nop, ConfirmPostCommodity = nop, CancelAuction = nop,
  GetAuctionInfoByID = function() return { itemKey = { itemID = 7909 }, quantity = 1 } end }
C_QuestLog = { GetTitleForQuestID = function() return "Centaur Bounty" end }
assert(loadfile("OmaGold.lua"))()

local function ev(e, ...) onEvent(nil, e, ...) end
local function wait(s)
  now = now + s
  local due, keep = {}, {}
  for _, t in ipairs(timers) do table.insert(t[1] <= now and due or keep, t) end
  timers = keep; for _, t in ipairs(due) do t[2]() end
end
local function pay(d) gold = gold + d; ev("PLAYER_MONEY") end
local function last() return (OmaGoldDB.log[#OmaGoldDB.log]:gsub("^%d+|", "")) end
local n = 0
local function test(name, fn)
  ev("PLAYER_LOGOUT"); reset(); ev("PLAYER_ENTERING_WORLD"); wait(1)
  local ok, err = pcall(fn); if not ok then error(name .. ": " .. tostring(err), 0) end
  for _, w in ipairs({ "MERCHANT", "TRAINER", "MAIL", "AUCTION_HOUSE", "GOSSIP" }) do ev(w .. "_CLOSED") end
  n = n + 1; print("ok  " .. name)
end
local function is(want) local got = last(); assert(got == want, "got " .. got .. ", wanted " .. want) end

test("a session starts and stops", function() is("0|100000|start"); ev("PLAYER_LOGOUT"); is("0|100000|stop") end)
test("loot adds up into one line, then a new one after ten minutes", function()
  for _ = 1, 3 do ev("CHAT_MSG_MONEY"); pay(100); wait(2) end
  is("300|100300|loot"); assert(#OmaGoldDB.log == 2)
  wait(700); pay(50); ev("CHAT_MSG_MONEY"); wait(1); is("50|100350|loot"); assert(#OmaGoldDB.log == 3) end)
test("something else between loot starts a new line", function()
  ev("CHAT_MSG_MONEY"); pay(100); wait(1); pay(-7); wait(1); is("-7|100093|other")
  ev("CHAT_MSG_MONEY"); pay(100); wait(1); is("100|100193|loot"); assert(#OmaGoldDB.log == 4) end)
test("a quest, even when its message comes after the gold", function() pay(3500); ev("QUEST_TURNED_IN", 5501, 900, 3500); wait(1); is("3500|103500|quest|Centaur Bounty|5501") end)
test("repair, then sell, then buy at one shop", function()
  ev("MERCHANT_SHOW"); RepairAllItems(); pay(-890); wait(1); is("-890|99110|repair")
  C_Container.UseContainerItem(0, 1); pay(100); wait(1); is("100|99210|vendor|Item 4234|4234|4|7")
  BuyMerchantItem(1, 5); pay(-125); wait(1); is("-125|99085|buy|Item 159|159|5|7")
  pay(40); wait(1); is("40|99125|vendor") end)
test("a guild repair is not the player's", function() RepairAllItems(true); pay(-5); wait(1); is("-5|99995|other") end)
test("using an item away from a shop leaves no hint", function() C_Container.UseContainerItem(0, 1); pay(100); wait(1); is("100|100100|other") end)
test("training and a flight", function()
  ev("TRAINER_SHOW"); BuyTrainerService(2); pay(-1800); wait(1); is("-1800|98200|train|Holy Light")
  TakeTaxiNode(3); pay(-730); wait(1); is("-730|97470|flight|Thunder Bluff") end)
test("emptying a mailbox: sales, a refund and a friend, gold arriving late", function()
  mail = { { money = 1420, item = "Grave Moss" }, { money = 900, subject = "Outbid on Aquamarine" }, { money = 5000, from = "Pal", reply = true } }
  ev("MAIL_SHOW"); for i = 1, 3 do TakeInboxMoney(i) end
  wait(5); pay(900); wait(1); is("900|100900|refund|Outbid on Aquamarine"); pay(1420); wait(1); is("1420|102320|sale|Grave Moss||5||45,80")
  pay(5000); wait(1); is("5000|107320|mail|Pal") end)
test("gold sent to an alt keeps the postage apart", function() ev("MAIL_SHOW"); SendMail("Alt"); pay(-20030); wait(1); is("-20030|79970|sent|Alt||||20000") end)
test("paying for a parcel", function() mail = { { from = "Pal", cod = 700, money = 0 } }; ev("MAIL_SHOW"); TakeInboxItem(1); pay(-700); wait(1); is("-700|99300|cod|Pal") end)
test("the auction house: a buy, a deposit, and an unknown", function()
  ev("AUCTION_HOUSE_SHOW"); C_AuctionHouse.PlaceBid(9, 1033); wait(4); pay(-1033); wait(1); is("-1033|98967|ahbuy|Item 7909|7909|1|7")
  C_AuctionHouse.PostCommodity({}, 2, 20, 1400); pay(-60); wait(1); is("-60|98907|ahfee|Item 3369|3369|20|7")
  pay(-11); wait(1); is("-11|98896|ah") end)
test("a buy that failed does not claim the next cost", function() C_AuctionHouse.PlaceBid(9, 1033); pay(-40); wait(1); is("-40|99960|other") end)
test("a trade", function() ev("TRADE_SHOW"); ev("TRADE_ACCEPT_UPDATE", 1, 0); ev("TRADE_ACCEPT_UPDATE", 1, 1); pay(500); wait(1); is("500|100500|trade|Innkeeper Sikewa") end)
test("paying someone you talk to", function() ev("GOSSIP_SHOW"); pay(-10000); wait(1); is("-10000|90000|npc|Innkeeper Sikewa") end)
test("logging out at once still writes the last change", function() pay(77); ev("PLAYER_LOGOUT"); is("0|100077|stop"); assert(OmaGoldDB.log[2]:find("|77|100077|other", 1, true)) end)
test("a crash: what was missed is one line, and history stays", function()
  pay(10); wait(1); ev("PLAYER_LOGOUT"); gold = gold + 999; ev("PLAYER_ENTERING_WORLD")
  assert(OmaGoldDB.log[4]:find("|999|101009|away", 1, true)); is("0|101009|start") end)
test("every line adds up to the gold after it", function()
  for i = 1, 40 do pay(i % 3 == 0 and -i or i * 2); wait(i % 2) end; wait(1)
  local bal = 100000; for _, l in ipairs(OmaGoldDB.log) do local d, a = l:match("^%d+|(-?%d+)|(%d+)"); bal = bal + d; assert(bal == tonumber(a), l) end end)
test("a name cannot break a line", function() ev("TRADE_SHOW"); mail = { { money = 5, subject = "a|b\nc" } }; TakeInboxMoney(1); pay(5); wait(1); is("5|100005|refund|a b c") end)
test("a second loading screen does not start again", function() ev("PLAYER_ENTERING_WORLD"); assert(#OmaGoldDB.log == 1) end)
test("a real logout wipes the purse first: that is not a loss", function()
  pay(50); wait(1); local had = gold; gold = 0; ev("PLAYER_MONEY"); wait(1); ev("PLAYER_LOGOUT"); is("0|" .. had .. "|stop")
  for _, l in ipairs(OmaGoldDB.log) do assert(not l:match("^%d+|%-"), l) end
  ev("PLAYER_ENTERING_WORLD"); is("0|" .. had .. "|start"); gold = had; pay(7); wait(1); is("7|" .. (had + 7) .. "|other") end)
test("each line goes to the phone as it happens, looting as one line that grows", function()
  local said = {}; OmaChatGold = function(l, again) said[#said + 1] = (again and "+" or "") .. l:gsub("^%d+|", "") end
  ev("CHAT_MSG_MONEY"); pay(100); wait(1); ev("CHAT_MSG_MONEY"); pay(50); wait(1); RepairAllItems(); pay(-9); wait(1); OmaChatGold = nil
  assert(table.concat(said, " ") == "100|100100|loot +150|100150|loot -9|100141|repair", table.concat(said, " ")) end)
test("without OmaChat nothing breaks", function() pay(5); wait(1); is("5|100005|other") end)
test("posted only counts once the game says the auction is there", function()
  ev("AUCTION_HOUSE_SHOW"); C_AuctionHouse.PostCommodity({}, 2, 20, 598); pay(-60); wait(1); is("-60|99940|ahfee|Item 3369|3369|20|7")
  ev("AUCTION_HOUSE_AUCTION_CREATED", 5); is("0|99940|posted|Item 3369|3369|20|7|598")
  ev("AUCTION_HOUSE_AUCTION_CREATED", 6); assert(#OmaGoldDB.log == 3)
  C_AuctionHouse.PostCommodity({}, 2, 5, 700); wait(30); ev("AUCTION_HOUSE_AUCTION_CREATED", 7); assert(#OmaGoldDB.log == 3) end)
test("a post that asks first is written once", function()
  C_AuctionHouse.PostCommodity({}, 2, 20, 9000); C_AuctionHouse.ConfirmPostCommodity({}, 2, 20, 9000); ev("AUCTION_HOUSE_AUCTION_CREATED", 5)
  assert(#OmaGoldDB.log == 2); is("0|100000|posted|Item 3369|3369|20|7|9000") end)
test("goods back from the auction house, unsold or taken down", function()
  mail = { { subject = "Auction expired: Thick Leather (20)", goods = 4304, n = 20 }, { subject = "Auction cancelled: Thick Leather", goods = 4304, n = 4 }, { subject = "Hello", goods = 4304, n = 1 } }
  TakeInboxItem(1); assert(#OmaGoldDB.log == 1); ev("MAIL_SUCCESS"); is("0|100000|expired|Item 4304|4304|20|7")
  AutoLootMailItem(2); ev("MAIL_SUCCESS"); is("0|100000|expired|Item 4304|4304|4|7|cancelled")
  TakeInboxItem(3); ev("MAIL_SUCCESS"); assert(#OmaGoldDB.log == 3)
  TakeInboxItem(1); ev("MAIL_FAILED"); ev("MAIL_SUCCESS"); assert(#OmaGoldDB.log == 3) end)
print(n .. " passed")
