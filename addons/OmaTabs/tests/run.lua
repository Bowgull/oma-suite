-- Offline: the real Cheap Upgrades tab and search code (cu_a.lua, cu_b.lua: slices of its UI.lua) against WoW Forever's
-- real AuctionHouseFrame SetDisplayMode (bliz.lua). Those copies sit beside this file when run and are not kept here.
local function read(p) local f = assert(io.open(p)) local s = f:read("*a") f:close() return s end
local function world(withTabs)
  local env = setmetatable({}, { __index = _G }); env._G = env
  local function obj(parent) local o = { shown = true, s = {}, hooks = {} }
    function o:IsShown() return self.shown and (not parent or parent.shown ~= false) end
    function o:Show() if not self.shown then self.shown = true if self.s.OnShow then self.s.OnShow(self) end end end
    function o:Hide() if self.shown then self.shown = false if self.s.OnHide then self.s.OnHide(self) end end end
    function o:SetScript(k, f) self.s[k] = f end function o:GetScript(k) return self.s[k] end function o:HookScript() end
    function o:SetText(t) self.text = t end function o:GetFrameLevel() return 1 end
    function o:CreateTexture() return obj() end
    for _, n in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetFrameLevel", "EnableMouse", "SetHitRectInsets", "SetColorTexture" }) do o[n] = function() end end
    return o end
  env.CreateFrame = function(_, _, parent) return obj(parent) end
  env.hooksecurefunc = function(t, k, f) local old = t[k] t[k] = function(...) local r = old(...) f(...) return r end end
  for _, n in ipairs({ "PanelTemplates_DeselectTab", "PanelTemplates_SelectTab", "PanelTemplates_TabResize", "PanelTemplates_SetTab" }) do env[n] = function() end end
  env.AuctionHouseFrameDisplayMode = { Buy = { "Categories", "Browse" }, ItemBuy = { "ItemBuyFrame" }, ItemSell = { "ItemSellFrame" },
    CommoditiesBuy = { "CBuy" }, CommoditiesSell = { "CSell" }, WoWTokenBuy = { "TBuy" }, WoWTokenSell = { "TSell" }, Auctions = { "Own" } }
  env.AuctionHouseFrameMixin, env.AuctionHouseFrameDialogs, env.AuctionHouseFramePopups = {}, {}, {}
  assert(load(read("bliz.lua"), "bliz", "t", env))()
  local ah = obj(); for k, v in pairs(env.AuctionHouseFrameMixin) do ah[k] = v end
  env.AuctionHouseFrame = ah; ah.Tabs = { obj(), obj(), obj() }; ah.tabsForDisplayMode = {}
  for _, m in pairs(env.AuctionHouseFrameDisplayMode) do for _, f in ipairs(m) do ah[f] = obj(ah); ah[f].shown = false; ah[f].GetItem = function() end end end
  ah.GetCategoriesList = function() return { IsWoWTokenCategorySelected = function() return false end } end
  ah.SetTitle = function(_, t) ah.title = t end ah.UpdateTitle = function() end ah.UpdateMoneyFrame = function() end ah.TriggerEvent = function() end
  local w = { searches = {}, says = {}, ah = ah, env = env }
  ah.SearchBar = { SearchBox = obj() }
  ah.SearchBar.StartSearch = function() w.searches[#w.searches + 1] = ah.SearchBar.SearchBox.text ah:SetDisplayMode(env.AuctionHouseFrameDisplayMode.Buy) end
  -- his purchase: the item's own page is open, its Buyout buys that item
  w.open = function(item) ah:SetDisplayMode(env.AuctionHouseFrameDisplayMode.ItemBuy) w.page = item end
  w.buyout = function() return ah.ItemBuyFrame:IsShown() and w.page or nil end
  if withTabs then assert(load(read("OmaTabs.lua"), "OmaTabs", "t", env))() end
  local CU = { L = setmetatable({}, { __index = function(_, k) return k end }), Scanner = { KeyFromLink = function() return 1 end },
    After = function(_, f) f() end, GamepadOn = function() return true end }
  function CU:Print(t) w.says[#w.says + 1] = t end function CU:CreateUI() end function CU:AltsOn() return true end function CU:UpgradesTabOn() return true end
  function CU:LoadSaved() end function CU:Evaluate() end function CU:ShowTab() end function CU:SetAltMode() end
  env.CU = CU; env.L = CU.L
  local pre = "local host, ahHost, ahTabs, Mount = nil, nil, nil, function() end local currentTab local frame = CreateFrame('Frame') frame:Hide()\n"
  assert(load(pre .. read("cu_a.lua") .. "\n" .. read("cu_b.lua") .. "\nCU.pick = SearchAH", "cu", "t", env))()
  w.CU = CU; ah:SetDisplayMode(env.AuctionHouseFrameDisplayMode.Buy); CU:AttachAHButton()
  return w
end
local pass, fail = 0, 0
local function check(n, ok) if ok then pass = pass + 1 else fail = fail + 1 end print((ok and "PASS " or "FAIL ") .. n) end
print("-- as it is tonight, no OmaTabs")
local w = world(false); w.CU:SelectAHTab("upgrades"); w.CU.pick("Cerulean Ring of Strength", "x"); w.open("ring")
w.CU:SelectAHTab("upgrades"); check("BUG: Buyout under the Upgrades list still buys the ring", w.buyout() == "ring")
w.CU.pick("Hard Gold Cuirass", "x")
check("BUG: the cuirass is never searched", #w.searches == 1); check("BUG: the ring's Buyout is what he gets", w.buyout() == "ring")
check("BUG: only a chat line says so", (w.says[1] or ""):find("Click Buy") ~= nil)
print("-- with OmaTabs")
w = world(true); check("Cheap Upgrades found the library", w.CU:SelectAHTab("upgrades") and w.CU.ahTabs.lib ~= nil)
check("its list is showing", w.CU.ahTabs.holders.upgrades:IsShown()); w.CU.pick("Cerulean Ring of Strength", "x")
check("the ring is searched, list away", w.searches[1] == '"Cerulean Ring of Strength"' and not w.CU.ahTabs.holders.upgrades:IsShown())
w.open("ring"); check("Buyout buys the ring there", w.buyout() == "ring")
w.CU:SelectAHTab("upgrades"); check("back on Upgrades: no Buyout underneath", w.buyout() == nil)
w.CU.pick("Hard Gold Cuirass", "x")
check("the cuirass is searched", w.searches[2] == '"Hard Gold Cuirass"'); check("the ring's page is gone", w.buyout() == nil)
check("on WoW's Buy page", w.ah.Browse:IsShown()); check("no 'Click Buy' chat line", #w.says == 0)
for i = 1, 20 do w.open("item" .. i); w.CU:SelectAHTab("upgrades"); w.CU.pick("next" .. i, "x"); if w.buyout() or w.searches[#w.searches] ~= '"next' .. i .. '"' then check("round " .. i, false) end end
check("20 buys in a row, always the new item", #w.searches == 22)
w.CU:SelectAHTab("alts"); check("Alts tab opens, Upgrades closes", w.CU.ahTabs.holders.alts:IsShown() and not w.CU.ahTabs.holders.upgrades:IsShown())
w.ah:SetDisplayMode(w.env.AuctionHouseFrameDisplayMode.Auctions); check("WoW's Auctions tab closes ours", not w.CU.ahTabs.holders.alts:IsShown() and w.ah.Own:IsShown())
print(pass .. " passed, " .. fail .. " failed")
-- Auctionator's real library loaded after ours must not break what is in use
local ok, err = pcall(function() local w2 = world(true); local e = w2.env; w2.CU:SelectAHTab("upgrades"); assert(load(read("lib.lua"), "lib", "t", e))(); w2.CU:SelectAHTab("alts"); assert(w2.CU.ahTabs.holders.alts:IsShown()) end)
print(ok and "PASS Auctionator's copy loading later" or "FAIL Auctionator's copy loading later: " .. tostring(err))
