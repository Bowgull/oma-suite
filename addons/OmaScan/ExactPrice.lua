-- ExactPrice (2026-12-15). ImprovedForever keeps one price per item number, and every "Cerulean Ring of ..." has the same
-- number: 48 rings from 25s to 3g became one "usual price" of 59s 41c, so a ring of Strength (1g 89s) was offered at 59s.
-- The auction house itself sends each kind ("of Strength") apart. Here every kind gets its own prices, kept from each
-- scan and each live look, and ImprovedForever's pages are given those for "of the ..." gear: Sell (list, name, chart,
-- price), Buy (an opened item's chart and usual price), Auctions (name, undercut or not) and its keep / sell sorting.
-- A kind with no price known shows none, never another kind's. Everything else is priced as before.
-- Cheap Upgrades' SuffixData says which kind a link is. Nothing in either add-on's files is changed.
local _, ns = ...
local IF = ImprovedForever
local A = IF and IF.Auction
local ST, OW, BY = IF and IF.AuctionSellTab, IF and IF.AuctionOwned, IF and IF.AuctionBuy
if not (A and ST and A.Search and A.Suggest and A.MarketPrice and A.History and A.Latest and A.UnitNet and A.MyPrice and A.SetMyPrice and ST.FocusedItem and ST.Show and ST.Hide) then return end

local DAYS, FORGET = 14, 21     -- days kept a kind; a kind not seen this long goes
local CUT = 1 - (A.Cut and A.Cut() or 0.05)

---------------------------------------------------------------------------
-- Which kind: "11985:14312" (item, and the name the auction house gives the kind)
---------------------------------------------------------------------------
local function cheap() local CU = rawget(_G, "CheapUpgrades") return CU and CU.SuffixData and CU.SuffixData.items and CU end
local function hasKinds(id) local CU = cheap() return CU and CU.SuffixData.items[id] ~= nil or false end

local names = {}   -- link -> key, or false: not "of the ..." gear; "11985:?": gear of a kind not known
local function keyOf(link)
  if type(link) ~= "string" then return nil end
  local body = link:match("item:([%-%d:]+)")
  if not body then return nil end
  if names[body] ~= nil then return names[body] or nil end
  local f = {}
  for v in (body .. ":"):gmatch("([^:]*):") do f[#f + 1] = v end
  local id, CU, key = tonumber(f[1]), cheap(), false
  if not id then return nil end
  local n = CU and CU.SuffixData.items[id]
  if n then
    key = id .. ":?"
    for i = 14, 13 + (tonumber(f[13]) or 0) do
      local b = tonumber(f[i])
      for suffix, list in pairs(CU.SuffixData.lists[n] or {}) do if b and list == b then key = id .. ":" .. suffix end end
    end
  end
  if CU then names[body] = key end
  return key or nil
end
local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local function nameOf(link) return type(link) == "string" and link:match("%[(.-)%]") or nil end

---------------------------------------------------------------------------
-- The price book: OmaScanDB.kinds[auction house]["11985:14312"] = "20802:18999;20801:17500" (day:lowest, newest first)
---------------------------------------------------------------------------
local function book()
  local CU = cheap()
  if not CU then return nil end
  OmaScanDB = type(OmaScanDB) == "table" and OmaScanDB or {}
  local db = OmaScanDB
  db.kinds = db.kinds or {}
  local ok, house = pcall(function() return CU.History.RealmKey() end)
  house = ok and house or "?"
  db.kinds[house] = db.kinds[house] or {}
  return db.kinds[house], house
end

local ownLow = {}   -- a kind whose lowest on the last scan may be his own: { day, price }; never a price to go by

-- newest: today's price is this one now; else today keeps the lower one (more rows of the same look)
local function record(key, price, newest, day)
  local b = book()
  price = math.floor(tonumber(price) or 0)
  if not b or price <= 0 or key:find("?", 1, true) then return end
  day = day or A.Today()
  local out, n, done = {}, 0, false
  for d, p in (b[key] or ""):gmatch("(%d+):(%d+)") do
    d, p = tonumber(d), tonumber(p)
    if d == day then p = newest and price or math.min(p, price) done = true
    elseif d < day and not done then out[#out + 1] = day .. ":" .. price n = n + 1 done = true end
    if n < DAYS and d > day - DAYS then out[#out + 1] = d .. ":" .. p n = n + 1 end
  end
  if not done then out[#out + 1] = day .. ":" .. price end
  b[key] = table.concat(out, ";")
end

-- A row of a scan (OmaScan.lua hands over each) or of his own search. fresh: the kinds this look already has; the first
-- one replaces what was known, so a cheap one that has sold is gone from the book at once.
function ns.kind(row, fresh)
  local k = row.itemKey
  if not k or (k.itemSuffix or 0) == 0 then return end
  local key = k.itemID .. ":" .. k.itemSuffix
  if row.containsOwnerItem then ownLow[key] = { A.Today(), row.minPrice } else
    ownLow[key] = nil
    record(key, row.minPrice, not (fresh and fresh[key]))
    if fresh then fresh[key] = true end
  end
end
-- what he searches or browses himself counts too
local look = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do look:RegisterEvent(e) end
look:SetScript("OnEvent", function(_, e, rows)
  if A.Scanning and A.Scanning() then return end
  if e == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then rows = C_AuctionHouse.GetBrowseResults() end
  local fresh = {}
  for _, r in ipairs(type(rows) == "table" and rows or {}) do if (r.minPrice or 0) > 0 and (r.totalQuantity or 1) > 0 then pcall(ns.kind, r, fresh) end end
end)

-- The first time: what Cheap Upgrades already keeps a kind. Then: kinds long gone out of the book.
local function start()
  local b, house = book()
  if not b then return end
  if next(b) == nil then
    local CU = cheap()
    local old = CU.db and CU.db.history and CU.db.history[house]
    for key, s in pairs(type(old) == "table" and old or {}) do
      if type(key) == "string" and key:find(":", 1, true) and type(s) == "string" then
        for d, p in s:gmatch("(%d+):(%d+)") do record(key, p, false, tonumber(d)) end
      end
    end
  end
  for key, s in pairs(b) do
    local d = tonumber(tostring(s):match("^(%d+):"))
    if not d or d < A.Today() - FORGET then b[key] = nil end
  end
end
local started
local function ready() if not started and cheap() and cheap().db then started = true start() end return started end

-- As ImprovedForever's own days: { { day, lowest, market, qty } }, oldest first
local function days(key, back)
  local out = {}
  local b = ready() and book()
  local from = A.Today() - (back or A.Settings().chartDays or DAYS)
  for d, p in (b and b[key] or ""):gmatch("(%d+):(%d+)") do
    d, p = tonumber(d), tonumber(p)
    if d > from then table.insert(out, 1, { day = d, lowest = p, market = p, qty = 1 }) end
  end
  return out
end
local function usual(key, back)
  local v = {}
  for _, d in ipairs(days(key, back)) do v[#v + 1] = d.lowest end
  if #v == 0 then return nil end
  table.sort(v)
  local mid = (#v + 1) / 2
  return math.floor((v[math.floor(mid)] + v[math.ceil(mid)]) / 2 + 0.5), #v
end
local function latest(key) local d = days(key) d = d[#d] if d then return d.day, d.lowest end end

---------------------------------------------------------------------------
-- Which kind a page is asking about: ImprovedForever only says the item number
---------------------------------------------------------------------------
local selling, judging, opened = false, nil, nil
local function asked(itemID)
  if type(itemID) ~= "number" then return nil end
  if judging then return judging.id == itemID and judging.key or nil end
  if selling then
    local link = ST.FocusedItem()
    return idOf(link) == itemID and keyOf(link) or nil
  end
  if opened and opened.id == itemID and BY and BY.DetailItemID and BY.DetailItemID() == itemID then return opened.key end
end

local show, hide = ST.Show, ST.Hide
ST.Show = function(...) selling = true return show(...) end
ST.Hide = function(...) selling = false return hide(...) end

local history, market, unitNet, last = A.History, A.MarketPrice, A.UnitNet, A.Latest
function A.History(itemID, back) local key = asked(itemID) if key then return days(key, back) end return history(itemID, back) end
function A.MarketPrice(itemID, back) local key = asked(itemID) if key then return usual(key, back) end return market(itemID, back) end
function A.Latest(itemID)
  local key = asked(itemID)
  if not key then return last(itemID) end
  local day, low = latest(key)
  if day then return day, low, low, 1 end
end

-- The Sell list's sums ask by item number for a whole group: the middle of the kinds he carries, so its total is right
local bags = {}
local function carried(itemID)
  if bags.at ~= GetTime() then bags = { at = GetTime(), sum = {}, n = {} }
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
      for slot = 1, C_Container and C_Container.GetContainerNumSlots(bag) or 0 do
        local i = C_Container.GetContainerItemInfo(bag, slot)
        if i and hasKinds(i.itemID) then
          local p = usual(keyOf(i.hyperlink) or "")
          if p then bags.sum[i.itemID] = (bags.sum[i.itemID] or 0) + p bags.n[i.itemID] = (bags.n[i.itemID] or 0) + 1 end
        end
      end
    end
  end
  return bags.n[itemID] and bags.sum[itemID] / bags.n[itemID] or nil
end
function A.UnitNet(itemID)
  if judging and judging.id == itemID then local p = usual(judging.key) return p and p * CUT or nil end
  if selling and hasKinds(itemID) then local p = carried(itemID) return p and p * CUT or nil end
  local keep = opened
  opened = nil
  local ok, net = pcall(unitNet, itemID)
  opened = keep
  return ok and net or nil
end

-- Keep, sell or vendor: by the kind in that slot
local IV = IF.ItemValue
if IV and IV.Judge and C_Container then
  local judge = IV.Judge
  function IV.Judge(bag, slot, opts)
    local i = C_Container.GetContainerItemInfo(bag, slot)
    local key = i and keyOf(i.hyperlink)
    -- (a kind with no price: the auction page says so; what may be thrown away is still held to the old price)
    if not key or not (usual(key) or (opts and opts.auction)) then return judge(bag, slot, opts) end
    local was = judging
    judging = { id = i.itemID, key = key }
    local ok, e = pcall(judge, bag, slot, opts)
    judging = was
    if not ok then return judge(bag, slot, opts) end
    return e
  end
end

-- A price set by hand stays with its kind
local mine, setMine = A.MyPrice, A.SetMyPrice
function A.MyPrice(itemID) return mine(asked(itemID) or itemID) end
function A.SetMyPrice(itemID, price) return setMine(asked(itemID) or itemID, price) end

---------------------------------------------------------------------------
-- The live look: selling, only the same kind's auctions; and what it finds goes in the book
---------------------------------------------------------------------------
if BY and BY.SearchItem then
  local look = BY.SearchItem
  BY.SearchItem = function(...) opened = { asking = true } return look(...) end
end
local search = A.Search
function A.Search(itemID, commodity, itemLevel, fn, itemKey, ...)
  if opened and opened.asking then
    local suffix = itemKey and itemKey.itemSuffix or 0
    opened = suffix ~= 0 and { id = itemID, key = itemID .. ":" .. suffix } or hasKinds(itemID) and { id = itemID, key = itemID .. ":?" } or nil
  end
  if commodity or not hasKinds(itemID) then return search(itemID, commodity, itemLevel, fn, itemKey, ...) end
  local want = not itemKey and asked(itemID)
  return search(itemID, commodity, itemLevel, function(listings)
    if listings then
      local low, same = {}, {}
      for _, l in ipairs(listings) do
        local key = keyOf(l.link)
        if key and (l.own or 0) < (l.count or 1) and (not low[key] or l.unit < low[key]) then low[key] = l.unit end
        if key == want and not want:find("?", 1, true) then same[#same + 1] = l end
      end
      for key, p in pairs(low) do record(key, p, true) end
      if want then listings = same end
    end
    return fn(listings)
  end, itemKey, ...)
end

-- None of his kind up now, or no answer: its last price, before the middle of the days
local suggest = A.Suggest
function A.Suggest(itemID, listings, vendor)
  local price, presets, warn, key = suggest(itemID, listings, vendor)
  local kind = asked(itemID)
  if not kind then return price, presets, warn, key end
  if not key then return price, presets, "No price known for this exact kind. Set your own.", key end
  local live
  for _, l in ipairs(listings or {}) do if (l.own or 0) < (l.count or 1) then live = true end end
  local day, low = latest(kind)
  if not live and low then
    local p = { key = "last", label = day == A.Today() and "Lowest today" or "Lowest last seen", price = A.Round(math.max(low, A.Floor and A.Floor(vendor) or 0)) }
    table.insert(presets, key == "mine" and 2 or 1, p)
    if key == "market" then price, key = p.price, p.key end
  end
  return price, presets, warn, key
end

---------------------------------------------------------------------------
-- The pages, after ImprovedForever draws them: the full name, and that kind's price
---------------------------------------------------------------------------
local function walk(frame, found, depth)
  for _, c in ipairs({ frame:GetChildren() }) do
    found(c)
    if depth < 4 then walk(c, found, depth + 1) end
  end
end

local sellRows, sellTop
local function drawSell()
  if not ST.frame then return end
  if not sellRows or #sellRows == 0 then
    sellRows = {}
    walk(ST.frame, function(c)
      if c.icon and c.name and c.value and c.headerInfo then sellRows[#sellRows + 1] = c
      elseif c.name and c.info and c.price then sellTop = c end
    end, 1)
  end
  for _, r in ipairs(sellRows) do
    local e = r:IsShown() and r.line and r.line.entry
    local key = e and keyOf(e.link)
    if key then
      e.name = nameOf(e.link) or e.name
      r.name:SetText(e.name)
      if e.section ~= "vendor" then
        local p = usual(key)
        r.value:SetText(p and ("≈ " .. A.Money(math.floor(p * CUT) * (e.count or 1))) or "|cff9d917a?|r")
      end
    end
  end
  local link = ST.FocusedItem()
  if sellTop and keyOf(link) and nameOf(link) then sellTop.name:SetText(nameOf(link)) end
end
local renderSell = ST.Render
if renderSell then ST.Render = function(...) renderSell(...) pcall(drawSell) end end

-- The Auctions page. Which auction a row is comes from the page itself (the row clicked, the page asked what is picked,
-- nothing drawn meanwhile), never guessed: this is where he cancels.
local SOLD = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1
local function unitOf(a) local p = a.buyoutAmount or a.bidAmount return p and p / math.max(1, a.quantity or 1) or nil end
local ownRows
local function drawOwned()
  if not OW.frame or not BY then return end
  if not ownRows or #ownRows == 0 then
    ownRows = {}
    walk(OW.frame, function(c) if c.icon and c.name and c.state and c.time and c.price then ownRows[#ownRows + 1] = c end end, 1)
  end
  local auctions, mineAt = C_AuctionHouse.GetOwnedAuctions() or {}, {}
  for _, a in ipairs(auctions) do
    local key, u = keyOf(a.itemLink), unitOf(a)
    if key and u and a.status ~= SOLD then mineAt[key] = mineAt[key] or {} mineAt[key][math.floor(u + 0.5)] = true end
  end
  local function lower(key, unit)   -- someone else asks less for the same kind, seen today
    local day, low = latest(key)
    if day ~= A.Today() then low = nil end
    local o = ownLow[key]
    if o and o[1] == A.Today() and not (mineAt[key] and mineAt[key][o[2]]) and (not low or o[2] < low) then low = o[2] end
    return low and unit and low < unit - 0.5 and low or nil
  end
  -- how many are undercut
  local n, any = 0, false
  for _, a in ipairs(auctions) do
    if a.status ~= SOLD then
      local key, u = keyOf(a.itemLink), unitOf(a)
      if key then any = true if lower(key, u) then n = n + 1 end
      elseif u then
        local day, low = last(a.itemKey.itemID)
        if not hasKinds(a.itemKey.itemID) and day == A.Today() and low and low < u - 0.5 then n = n + 1 end
      end
    end
  end
  if any then
    for _, t in ipairs({ OW.frame:GetRegions() }) do
      local text = t.GetText and t:GetText()
      if text and text:find(" up  ·  ", 1, true) then
        text = text:gsub("  ·  |cffff7a5c%d+ undercut|r$", "")
        t:SetText(text .. (n > 0 and ("  ·  |cffff7a5c" .. n .. " undercut|r") or ""))
      end
    end
  end
  -- the rows
  if not any or OW.HoldProgress and OW.HoldProgress() then return end
  local on
  for _, r in ipairs(ownRows) do if r:IsShown() and r.index and r.focus:IsShown() then on = r end end
  if not on then return end
  local links, draw = {}, BY.Render
  BY.Render = function() end
  local ok = pcall(function()
    for _, r in ipairs(ownRows) do if r:IsShown() and r.index then r:GetScript("OnClick")(r) links[r] = OW.FocusedItem() end end
  end)
  pcall(function() on:GetScript("OnClick")(on) end)
  BY.Render = draw
  if not ok then return end
  for r, link in pairs(links) do
    local key = keyOf(link)
    if key then
      if nameOf(link) then r.name:SetText(nameOf(link)) end
      local a
      for _, x in ipairs(auctions) do
        if x.itemLink == link and x.status ~= SOLD and A.Money(x.buyoutAmount or x.bidAmount or 0) == r.price:GetText() then a = x end
      end
      if a then
        local unit = unitOf(a)
        local low, u = lower(key, unit), usual(key)
        if low then r.state:SetText("|cffff7a5cUndercut: " .. A.Money(low) .. " each|r")
        elseif u and u > 0 and unit then
          local pct = math.floor((unit / u - 1) * 100 + 0.5)
          r.state:SetText((pct <= -5 and "|cff5fd35f" or pct >= 5 and "|cffff7a5c" or "|cff9d917a") .. (pct > 0 and "+" or "") .. pct .. "%|r")
        else r.state:SetText("") end
      end
    elseif type(link) == "number" and hasKinds(link) then r.state:SetText("") end
  end
end
if OW and OW.Render and OW.FocusedItem then
  local render = OW.Render
  OW.Render = function(...) render(...) pcall(drawOwned) end
end
ns.exact = { key = keyOf, usual = usual, latest = latest, record = record, drawOwned = drawOwned, drawSell = drawSell }
