-- OmaGold: a quiet record of this character's gold. Every change becomes one line in the save file:
--   time|change|gold after|kind|name|item id|count|item class|extra          (copper; time is seconds since 1970)
-- Kinds: start, stop (a play session), away (changed while this was not watching), loot, quest, vendor, buy, buyback,
-- repair, train, flight, sale, refund, mail, sent, postage, cod, ahbuy, ahfee, ah, trade, npc, other.
-- Two kinds move goods, not gold, so their change is 0 (2026-12-14): posted (put up at the auction house; extra is the
-- price each) and expired (back out of the mail unsold; extra is "cancelled" when he took it down himself).
-- sale's extra is "deposit returned,auction house cut". sent's extra is the gold sent, without the postage.
-- How a change gets its kind: the game only says "your gold changed", so actions leave hints (with the amount when it is
-- known), and the change is matched to a hint just after it happens. It only listens: no window, no chat, no buttons.

local SETTLE, LOOT_RUN = 0.6, 600   -- wait this long for a late hint; loot within ten minutes is one line
local db, hints, pending, open, started = nil, {}, {}, {}, false
local lootAt, lootFrom                -- the newest loot line, and when it began

local function locked(v) return issecretvalue ~= nil and v ~= nil and issecretvalue(v) or false end
local function clean(v)
  if v == nil or locked(v) then return "" end
  return (tostring(v):gsub("[|\r\n]", " "))
end
local function unit(u) local n = UnitName(u); return not locked(n) and n or nil end

-- each line also goes to the phone as it happens (OmaChat carries it); the save stays the full record
local function tell(line, again) if type(OmaChatGold) == "function" then pcall(OmaChatGold, line, again) end end

local function write(t, delta, after, kind, d)
  d = d or {}
  local line = table.concat({ t, delta, after, kind, clean(d.n), clean(d.id), clean(d.c), clean(d.k), clean(d.x) }, "|")
  line = line:gsub("|+$", "")
  table.insert(db.log, line); tell(line)
end

-- sign: 1 gold in, -1 gold out, nil either. amount: the exact change, when known. loose: may match without the amount.
local function hint(kind, sign, amount, d, ttl, loose)
  if amount == 0 then amount = nil end
  table.insert(hints, { at = GetTime(), kind = kind, sign = sign, amount = amount, d = d, ttl = ttl or 3, loose = loose ~= false })
end

local function take(p)
  local now = GetTime()
  for i = #hints, 1, -1 do if now - hints[i].at > 20 then table.remove(hints, i) end end
  for pass = 1, 2 do
    for i, h in ipairs(hints) do
      local near = math.abs(h.at - p.at)
      local fits
      if pass == 1 then fits = h.amount == p.delta and near <= h.ttl
      else fits = h.loose and near <= math.min(h.ttl, 3) and (not h.sign or h.sign * p.delta > 0) end
      if fits then table.remove(hints, i); return h.kind, h.d end
    end
  end
  local w, out = p.open, p.delta < 0
  if w.merchant then return out and (w.repair and "repair" or "buy") or "vendor" end
  if w.trainer and out then return "train" end
  if w.mail then return out and "postage" or "mail" end
  if w.ah then return "ah" end
  if w.npc then return "npc", { n = w.npc } end
  return "other"
end

local function settle(p)
  if p.done then return end
  p.done = true
  local kind, d = take(p)
  if kind == "loot" then
    if lootAt == #db.log and lootFrom and p.t - lootFrom.t <= LOOT_RUN then
      lootFrom.sum = lootFrom.sum + p.delta
      db.log[lootAt] = table.concat({ lootFrom.t, lootFrom.sum, p.after, "loot" }, "|")
      tell(db.log[lootAt], true)
      return
    end
    write(p.t, p.delta, p.after, kind)
    lootAt, lootFrom = #db.log, { t = p.t, sum = p.delta }
    return
  end
  write(p.t, p.delta, p.after, kind, d)
end
local function settleFirst() local p = table.remove(pending, 1); if p then settle(p) end end

local function changed()
  if not started then return end
  local after = GetMoney()
  local delta = after - db.last
  -- A logout wipes the game's answers first, so the purse reads 0 (seen 2026-12-12). That is not him losing everything.
  -- If he really spent his last copper, the next change still adds up, because it counts from db.last.
  if delta == 0 or after == 0 then return end
  db.last = after
  local w = { merchant = open.merchant, trainer = open.trainer, mail = open.mail, ah = open.ah, npc = open.npc }
  w.repair = w.merchant and InRepairMode and InRepairMode() or false
  table.insert(pending, { at = GetTime(), t = time(), delta = delta, after = after, open = w })
  C_Timer.After(SETTLE, settleFirst)
end

local function start()
  if started then return end
  OmaGoldDB = type(OmaGoldDB) == "table" and OmaGoldDB or {}
  db = OmaGoldDB
  db.v, db.log = 1, type(db.log) == "table" and db.log or {}
  db.name, db.realm = unit("player"), GetRealmName and GetRealmName() or nil
  local money = GetMoney()
  if money == 0 and type(db.last) == "number" then money = db.last end   -- not readable yet: the next change catches up
  if type(db.last) == "number" and db.last ~= money then write(time(), money - db.last, money, "away") end
  db.last, started = money, true
  write(time(), 0, money, "start")
end

local function stop()
  if not started then return end
  changed()
  while #pending > 0 do settleFirst() end
  write(time(), 0, db.last, "stop")
  started = false
end

-- ---------- hints from what the player does ----------
local function hook(tbl, name, fn)
  local safe = function(...) if started then pcall(fn, ...) end end
  if type(tbl) == "table" then if type(tbl[name]) == "function" then pcall(hooksecurefunc, tbl, name, safe) end
  elseif type(_G[name]) == "function" then pcall(hooksecurefunc, name, safe) end
end
local function idOf(link) return link and tonumber(tostring(link):match("item:(%d+)")) end
local function item(id, count)
  if not id then return { c = count } end
  local info, instant = C_Item and C_Item.GetItemInfo or GetItemInfo, C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  return { n = info and (info(id)) or nil, id = id, c = count, k = instant and select(6, instant(id)) or nil }
end

-- shops
hook(nil, "RepairAllItems", function(guildPays) if not guildPays then hint("repair", -1) end end)
hook(nil, "BuyMerchantItem", function(i, n) hint("buy", -1, nil, item(idOf(GetMerchantItemLink(i)), n)) end)
hook(nil, "BuybackItem", function() hint("buyback", -1) end)
hook(C_Container, "UseContainerItem", function(bag, slot)
  if not open.merchant then return end
  local it = C_Container.GetContainerItemInfo(bag, slot)
  if not it or not it.itemID then return end
  local price = select(11, (C_Item and C_Item.GetItemInfo or GetItemInfo)(it.itemID))
  hint("vendor", 1, price and price * (it.stackCount or 1), item(it.itemID, it.stackCount))
end)
hook(nil, "BuyTrainerService", function(i)
  local cost = GetTrainerServiceCost and GetTrainerServiceCost(i)
  hint("train", -1, cost and -cost, { n = GetTrainerServiceInfo and (GetTrainerServiceInfo(i)) })
end)
hook(nil, "TakeTaxiNode", function(i)
  local cost = TaxiNodeCost and TaxiNodeCost(i)
  hint("flight", -1, cost and -cost, { n = TaxiNodeName and TaxiNodeName(i) })
end)

-- mail
local function mailMoney(i)
  local _, _, sender, subject, money, _, _, _, _, _, _, canReply = GetInboxHeaderInfo(i)
  if locked(money) or not money or money <= 0 then return end
  local kind, name, _, _, _, deposit, cut, _, _, _, count = GetInboxInvoiceInfo(i)
  if kind == "seller" then hint("sale", 1, money, { n = name, c = count, x = (deposit or 0) .. "," .. (cut or 0) }, 15)
  elseif canReply then hint("mail", 1, money, { n = sender }, 15)
  else hint("refund", 1, money, { n = subject }, 15) end
end
-- goods that come back unsold: known by the mail's subject, in the game's own words for this language
local back = {}
local function starts(subject, words)
  local head = type(words) == "string" and words:match("^(.-)%%s")
  return head and head ~= "" and subject:sub(1, #head) == head or false
end
local function mailBack(i)
  local _, _, _, subject = GetInboxHeaderInfo(i)
  if locked(subject) or type(subject) ~= "string" or not GetInboxItem then return end
  local off = starts(subject, AUCTION_REMOVED_MAIL_SUBJECT)
  if not off and not starts(subject, AUCTION_EXPIRED_MAIL_SUBJECT) then return end
  local name, id, _, count = GetInboxItem(i, 1)
  if locked(id) or not id then return end
  local d = item(id, count); d.n, d.x = d.n or name, off and "cancelled" or nil
  table.insert(back, { at = GetTime(), d = d })
end
hook(nil, "TakeInboxMoney", mailMoney)
hook(nil, "AutoLootMailItem", function(i) mailMoney(i); mailBack(i) end)
hook(nil, "TakeInboxItem", function(i)
  local _, _, sender, _, _, cod = GetInboxHeaderInfo(i)
  if cod and cod > 0 then hint("cod", -1, -cod, { n = sender }, 15) end
  mailBack(i)
end)
hook(nil, "SendMail", function(to)
  local gold, post = GetSendMailMoney and GetSendMailMoney() or 0, GetSendMailPrice and GetSendMailPrice() or 0
  if gold > 0 then hint("sent", -1, -(gold + post), { n = to, x = gold }, 15) else hint("postage", -1, -post) end
end)

-- the auction house
hook(C_AuctionHouse, "PlaceBid", function(id, amount)
  local ok, info = pcall(C_AuctionHouse.GetAuctionInfoByID, id)
  local key = ok and type(info) == "table" and info.itemKey
  hint("ahbuy", -1, amount and -amount, item(key and key.itemID, ok and type(info) == "table" and info.quantity or nil), 15, false)
end)
hook(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, n) hint("ahbuy", -1, nil, item(id, n)) end)
-- what he puts up is only written once the game says the auction is there: a post can still fail
local up
local function posted(where, n, each)
  local ok, id = pcall(C_Item.GetItemID, where)
  local d = item(ok and id or nil, n)
  hint("ahfee", -1, nil, d)
  up = ok and id and each and { at = GetTime(), d = { n = d.n, id = id, c = n, k = d.k, x = each } } or nil
end
for _, name in ipairs({ "PostItem", "ConfirmPostItem" }) do
  hook(C_AuctionHouse, name, function(where, _, n, bid, buyout) posted(where, n, buyout or bid) end)
end
for _, name in ipairs({ "PostCommodity", "ConfirmPostCommodity" }) do
  hook(C_AuctionHouse, name, function(where, _, n, each) posted(where, n, each) end)
end
hook(C_AuctionHouse, "CancelAuction", function() hint("ahfee", -1) end)

-- ---------- events ----------
local partner
local ON = {
  AUCTION_HOUSE_AUCTION_CREATED = function()
    if started and up and GetTime() - up.at < 20 then write(time(), 0, db.last, "posted", up.d) end
    up = nil
  end,
  MAIL_SUCCESS = function()
    local b = table.remove(back, 1)
    if started and b and GetTime() - b.at < 20 then write(time(), 0, db.last, "expired", b.d) end
  end,
  MAIL_FAILED = function() table.remove(back, 1) end,
  PLAYER_ENTERING_WORLD = start, PLAYER_LOGOUT = stop, PLAYER_MONEY = changed,
  CHAT_MSG_MONEY = function() hint("loot", 1, nil, nil, 1.5) end,
  QUEST_TURNED_IN = function(id, _, money)
    local ok, title = pcall(C_QuestLog.GetTitleForQuestID, id)
    if money and money ~= 0 then hint("quest", money > 0 and 1 or -1, money, { n = ok and title, id = id }) end
  end,
  MERCHANT_SHOW = function() open.merchant = true end, MERCHANT_CLOSED = function() open.merchant = nil end,
  TRAINER_SHOW = function() open.trainer = true end, TRAINER_CLOSED = function() open.trainer = nil end,
  MAIL_SHOW = function() open.mail = true end, MAIL_CLOSED = function() open.mail = nil end,
  AUCTION_HOUSE_SHOW = function() open.ah = true end, AUCTION_HOUSE_CLOSED = function() open.ah = nil end,
  GOSSIP_SHOW = function() open.npc = unit("npc") end, GOSSIP_CLOSED = function() open.npc = nil end,
  TRADE_SHOW = function() partner = unit("npc") end,
  TRADE_ACCEPT_UPDATE = function(mine, theirs)
    if mine ~= 1 or theirs ~= 1 then return end
    local net = (tonumber(GetTargetTradeMoney()) or 0) - (tonumber(GetPlayerTradeMoney()) or 0)
    if net ~= 0 then hint("trade", net > 0 and 1 or -1, net, { n = partner }, 5, false) end
  end,
}
local f = CreateFrame("Frame")
for e in pairs(ON) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function(_, e, ...)
  if e == "PLAYER_ENTERING_WORLD" or e == "PLAYER_LOGOUT" or e == "PLAYER_MONEY" then return ON[e]() end
  pcall(ON[e], ...)
end)
