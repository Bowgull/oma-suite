-- OmaScan (2026-12-15). Bowgull's flow: open the auction house, press Scan in ImprovedForever, then use Cheap Upgrades.
-- Why: ImprovedForever and Cheap Upgrades scan with C_AuctionHouse.ReplicateItems, which makes WoW load every single
-- auction (453,299 on 2026-12-15). WoW's own loader thread ("Async Pending") crashed in all 7 access-violation reports
-- from 2026-11-28 to 2026-12-15 (omashu/reports, "Auction house crashes deep dive"). This asks the question the auction
-- house's own search asks, with an empty search: one row per item (or "of the ..." variant) with its lowest price and
-- how many are up, 500 at a time. ReplicateItems is never called from either Scan button.
-- Nothing in either add-on's files is changed: turn OmaScan off and both scan as before.
local _, ns = ...
local IF = ImprovedForever
local A = IF and IF.Auction
local AH = C_AuctionHouse
if not (A and A.Scan and A.Record and A.Realm and AH and AH.SendBrowseQuery and AH.RequestMoreBrowseResults and AH.HasFullBrowseResults) then return end

local NO_ANSWER = 15     -- seconds without a page: asked once more, then the scan gives up and the old prices stay
local RECORD = 500       -- items written into ImprovedForever's price book a frame
local scan = { state = "idle" }   -- idle, asking (waits its turn to ask), waiting (for a page), saving
local f = CreateFrame("Frame")

local function ready() return not AH.IsThrottledMessageSystemReady or AH.IsThrottledMessageSystemReady() end
-- He picks something to sell or opens an item: its live price goes first, the scan waits its turn
local look, lookAt
local function looking() return look and GetTime() - lookAt < 10 end
if A.Search then
  local search, cancel = A.Search, A.CancelSearch
  function A.Search(itemID, commodity, itemLevel, fn, ...)
    local mine = {}
    look, lookAt = mine, GetTime()
    return search(itemID, commodity, itemLevel, function(...) if look == mine then look = nil end return fn(...) end, ...)
  end
  if cancel then function A.CancelSearch(...) look = nil return cancel(...) end end
end
-- The newest look is the price (2026-12-15: his two Boar rings went up at 25s, a price from 40 minutes before; by then the
-- cheapest was 99s 99c). ImprovedForever keeps the day's lowest, so something sold hours ago stayed "the lowest" until
-- midnight. Every scan and look now replaces today's.
local record = A.Record
function A.Record(itemID, ...)
  local days = A.Realm().items[itemID]
  if days then days[A.Today()] = nil end
  return record(itemID, ...)
end
local function window() return IF.AuctionBuy end
local function cheap()
  local CU = rawget(_G, "CheapUpgrades")
  return CU and CU.Scanner and CU
end
local function say(text) IF.Print(text) end
local function cuStatus(text) local CU = cheap(); if CU and CU.SetStatus then pcall(CU.SetStatus, CU, text) end end

local function finish(text)
  scan = { state = "idle" }
  f:Hide()
  if text then say(text); cuStatus(text) end
  local B = window()
  if B and B.Query and A.IsOpen() then B.Query() end   -- his own list back in the window
end

-- one page of rows, each item key once
local function take(rows)
  for _, r in ipairs(type(rows) == "table" and rows or {}) do
    local k = r.itemKey
    if k and k.itemID and (r.minPrice or 0) > 0 and (r.totalQuantity or 0) > 0 then
      local key = k.itemID .. ":" .. (k.itemSuffix or 0) .. ":" .. (k.itemLevel or 0) .. ":" .. (k.battlePetSpeciesID or 0)
      if not scan.seen[key] then
        scan.seen[key] = true
        scan.rows[#scan.rows + 1] = r
        if ns.kind then pcall(ns.kind, r, scan.fresh) end   -- "of the ..." gear: each kind its own price (ExactPrice.lua)
        local it = scan.items[k.itemID]
        if not it then it = { low = r.minPrice, n = 0 }; scan.items[k.itemID] = it; scan.ids[#scan.ids + 1] = k.itemID end
        if r.minPrice < it.low then it.low = r.minPrice end
        it.n = it.n + r.totalQuantity
      end
    end
  end
end

-- The light scan knows the lowest price, not what the cheapest quarter asks (ImprovedForever's "market"). That comes from
-- today's own full scan if there was one, else the hourly price file's usual price, else the lowest price.
local function usual(id, low)
  local days = A.Realm().items[id]
  local today = days and days[A.Today()]
  local market = today and tonumber((select(2, strsplit(":", today))))
  if not market then
    local D = rawget(_G, "AUX_COMPANION_DATA")
    local house = D and D.markets and D.markets["pvp-horde"]
    local row = house and house.items and house.items[id]
    market = row and row[3]
  end
  return math.max(low, market and market > 0 and market or low)
end

local function ask()
  scan.state, scan.at = "waiting", GetTime()
  if scan.first then AH.RequestMoreBrowseResults()
  else AH.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} }) end
end

local function page(rows)
  if scan.state ~= "waiting" then return end
  scan.first, scan.again = true, nil
  take(rows)
  if AH.HasFullBrowseResults() then
    if #scan.rows == 0 then return finish("scan: the auction house sent nothing. Your last prices are kept.") end
    scan.state, scan.i = "saving", 0
  else
    scan.state, scan.at = "asking", GetTime()
  end
end

local function done()
  local rows, items = scan.rows, #scan.ids
  A.Realm().scannedAt = time()
  if IF.ItemValue and IF.ItemValue.Changed then pcall(IF.ItemValue.Changed) end
  finish("auction scan done: " .. items .. " items priced.")
  local CU = cheap()
  if CU and CU.Scanner.ReadQuickScan and CU.db then
    local ok, why = pcall(CU.Scanner.ReadQuickScan, CU.Scanner, rows, "ImprovedForever")
    if not ok then say("Cheap Upgrades couldn't read the scan: " .. tostring(why)) end
  end
end

f:Hide()
f:SetScript("OnUpdate", function()
  if scan.state == "asking" then
    local B = window()
    local busy = not scan.first and B and (B.searching or B.queryWaiting) and GetTime() - scan.at < 5   -- his search first
    if looking() then scan.at = GetTime()
    elseif ready() and not busy then ask()
    elseif GetTime() - scan.at > 2 * NO_ANSWER then finish("scan: the auction house didn't answer. Your last prices are kept.") end
  elseif scan.state == "waiting" and GetTime() - scan.at > NO_ANSWER then
    if scan.again then return finish("scan: the auction house didn't answer. Your last prices are kept.") end
    scan.again = true
    scan.state, scan.at = "asking", GetTime()
  elseif scan.state == "saving" then
    local stop = math.min(#scan.ids, scan.i + RECORD)
    for i = scan.i + 1, stop do
      local id = scan.ids[i]
      local it = scan.items[id]
      A.Record(id, it.low, usual(id, it.low), it.n)
    end
    scan.i = stop
    if stop >= #scan.ids then done() end
  end
end)

for _, e in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_CLOSED" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, e, rows)
  if scan.state == "idle" then return end
  if e == "AUCTION_HOUSE_CLOSED" then return finish("scan stopped: the auction house closed. Your last prices are kept.") end
  if e == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
    if not scan.first then page(AH.GetBrowseResults()) end   -- later ones only refresh a price already listed
  elseif scan.first then page(rows) end
end)

-- ImprovedForever's Scan button, its bar and its words
function A.ScanWait() return 0 end
function A.Scanning() return scan.state ~= "idle", scan.rows and #scan.rows or 0, nil end
function A.ScanText() return scan.state == "idle" and "" or ("Scanning: " .. (scan.rows and #scan.rows or 0) .. " items") end
function A.CanScan()
  if not A.IsOpen() then return false, "open the auction house first" end
  if scan.state ~= "idle" then return false, "already scanning" end
  return true
end
local AGAIN = 15 * 60   -- the scan that starts by itself at the auctioneer: not again this soon (a press always scans)
function A.Scan(quiet)
  if quiet and time() - (A.Realm().scannedAt or 0) < AGAIN then return false end
  local ok, why = A.CanScan()
  if not ok then if not quiet then say("scan: " .. why) end return false end
  scan = { state = "asking", at = GetTime(), rows = {}, seen = {}, items = {}, ids = {}, fresh = {} }
  f:Show()
  if not quiet then say("scanning the auction house...") end
  cuStatus("Scanning with ImprovedForever...")
  return true
end
function A.StopScan(quiet)
  if scan.state == "idle" then return false end
  finish(not quiet and "auction scan stopped." or nil)
  return true
end

-- The rest of both add-ons is there once everything has loaded
local hooked
local function hook()
  if hooked then return end
  hooked = true
  local B = window()
  if B and B.Query then   -- he searches or picks a category: his search wins, the scan stops
    local query = B.Query
    B.Query = function(...)
      if scan.state ~= "idle" and scan.state ~= "saving" then scan = { state = "idle" }; f:Hide(); say("auction scan stopped: you searched.") end
      return query(...)
    end
    local filter = B.FilterResults
    if filter then   -- while scanning, the window doesn't draw thousands of rows again for every page
      B.FilterResults = function(...)
        if scan.state ~= "idle" then B.results = {}; return end
        return filter(...)
      end
    end
  end
  local CU = cheap()
  if CU then   -- its Scan AH button and /cu scan: the same light scan
    -- After a login or /reload its list comes back with the last scan's prices, though it has seen newer ones since (they
    -- are in its own price history). Those go in before it works out the upgrades.
    if CU.LoadSaved and CU.IngestScan and CU.Evaluate and CU.History then
      local load, ingest, evaluate = CU.LoadSaved, CU.IngestScan, CU.Evaluate
      local saved, had
      CU.LoadSaved = function(...) if not CU.loadedSaved then saved, had = true, CU.candidates end return load(...) end
      CU.IngestScan = function(...) saved = nil return ingest(...) end
      CU.Evaluate = function(self, ...)
        if saved and CU.candidates and CU.candidates ~= had then
          saved = nil
          pcall(function()
            local day = math.floor((CU:SavedScan().time or 0) / 86400)
            local seen = CU.History:DB()
            for _, c in ipairs(CU.candidates) do
              local d, p = tostring(seen[c.hkey] or ""):match("(%d+):(%d+)$")
              if d and tonumber(d) >= day and tonumber(p) > 0 then c.price = tonumber(p) end
            end
          end)
        end
        return evaluate(self, ...)
      end
    end
    CU.Scanner.Start = function() if not A.Scan() then local _, why = A.CanScan(); if why then CU:Print(why) end end end
  end
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:SetScript("OnEvent", hook)
