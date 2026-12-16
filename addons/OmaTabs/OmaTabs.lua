-- OmaTabs (2026-12-15). Cheap Upgrades has two ways to show its tabs in the auction house. With the LibAHTab library
-- (Auctionator brings it) WoW's own page is closed first, and picking an item always searches for it. Without it, its
-- list lies over WoW's page: after a purchase that page is still the item just bought, the next pick is not searched
-- (only a chat line says so) and Buyout buys the old item again. Bowgull lost gold to that the day after Auctionator
-- went off. This offers the same library name with the two calls Cheap Upgrades makes. Own code; nothing in Cheap
-- Upgrades is changed. If Auctionator is on, its newer LibAHTab is used instead.
-- Known cost (Cheap Upgrades' author, 2026-12-03): setting WoW's display mode from an add-on can block using bag items
-- while the auction house is open, until /reload.
local MAJOR, MINOR = "LibAHTab-1-0", 1
if not LibStub then   -- the small shared registry most add-ons bring; made here only when nobody did
  LibStub = setmetatable({ libs = {}, minors = {} }, { __call = function(self, ...) return self:GetLibrary(...) end })
  function LibStub:NewLibrary(major, minor)
    minor = tonumber(minor) or tonumber(tostring(minor):match("%d+"))
    local old = self.minors[major]
    if old and old >= minor then return nil end
    self.minors[major], self.libs[major] = minor, self.libs[major] or {}
    return self.libs[major], old
  end
  function LibStub:GetLibrary(major, silent)
    if not self.libs[major] and not silent then error("no library " .. tostring(major), 2) end
    return self.libs[major], self.minors[major]
  end
  function LibStub:IterateLibraries() return pairs(self.libs) end
end
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local GAP = 3
local state   -- made with the first tab

local function putAway()
  for _, tab in ipairs(state.Tabs) do
    tab.frameRef:Hide()
    PanelTemplates_DeselectTab(tab)
  end
end

function lib:DoesIDExist(id) return state ~= nil and state.usedIDs[id] ~= nil end
function lib:GetButton(id) return state and state.usedIDs[id] end

function lib:CreateTab(id, content, text, header)
  if lib:DoesIDExist(id) then error("The tab id already exists") end
  local ah = AuctionHouseFrame
  if not state then
    state = { Tabs = {}, usedIDs = {} }
    lib.internalState = state   -- Auctionator's copy checks this name before replacing a library in use
    local root = CreateFrame("Frame", nil, ah)
    root:SetSize(10, 10)
    root:SetPoint("TOPLEFT", ah.Tabs[#ah.Tabs], "TOPRIGHT")
    state.rootFrame = root
    -- one of WoW's own pages comes up: ours go away
    hooksecurefunc(ah, "SetDisplayMode", function(_, mode) if mode and #mode > 0 then putAway() end end)
  end
  local before = state.Tabs[#state.Tabs]
  local tab = CreateFrame("Button", "OmaTabs_" .. id, state.rootFrame, "AuctionHouseFrameDisplayModeTabTemplate")
  tab:SetText(text)
  PanelTemplates_TabResize(tab, 20, nil, 70)
  if before then tab:SetPoint("TOPLEFT", before, "TOPRIGHT", GAP, 0) else tab:SetPoint("TOPLEFT", state.rootFrame, "TOPLEFT", GAP, 0) end
  PanelTemplates_DeselectTab(tab)
  tab.frameRef, tab.tabHeader = content, header or text
  content:Hide()
  tab:SetScript("OnClick", function() lib:SetSelected(id) end)
  state.Tabs[#state.Tabs + 1], state.usedIDs[id] = tab, tab
end

function lib:SetSelected(id)
  local tab = lib:GetButton(id)
  if not tab then error("Tab doesn't exist") end
  local ah = AuctionHouseFrame
  ah:SetDisplayMode({})   -- an empty page: WoW hides the item it had open, Buyout with it
  ah.displayMode = nil
  putAway()
  for _, t in ipairs(ah.Tabs) do PanelTemplates_DeselectTab(t) end
  PanelTemplates_SelectTab(tab)
  ah:SetTitle(tab.tabHeader)
  tab.frameRef:Show()
end
