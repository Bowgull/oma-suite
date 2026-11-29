-- Offline check (arg 1: the chat's scale, default 1) of the chat placement (sheet 60): fake frames, a 1920 x 1080 screen, UI scale 1, chat scale 1.
-- The edit box sits inside ChatFrame1 with fixed insets, as in the game; after placing, its border must land on
-- x 51..457 and 18 px off the bottom. Run: luajit addons/OmaChat/tests/place.lua
local events, timers = {}, {}
local function frame(o) o = o or {}; o.es = o.es or 1
  function o:GetEffectiveScale() return self.es end
  function o:RegisterEvent(e) events[e] = self end
  function o:SetScript(_, fn) self.onEvent = fn end
  function o:SetFrameStrata() end; function o:SetFrameLevel() end; function o:SetIgnoreParentScale() end; function o:SetScale() end
  function o:ClearAllPoints() end; function o:SetPoint(p, r, rp, x, y) if self.place then self:place(x, y) end end
  function o:SetSize() end; function o:CreateTexture() return frame() end; function o:Show() end; function o:Hide() end
  function o:SetColorTexture() end
  return setmetatable(o, { __index = function() return function() end end }) end
UIParent = frame()
local px = 1080 / 768                                   -- screen pixels per unit at UI scale 1
-- ChatFrame1 in units; the edit box hangs 26 units below it, 4 in from each side (any insets work)
local ES = tonumber(arg and arg[1]) or 1           -- the chat's own scale (Chat settings can change it)
local cf = frame({ l = 50, b = 140, w = 340, es = ES })
function cf:GetLeft() return self.l end; function cf:GetBottom() return self.b end
function cf:GetWidth() return self.w end; function cf:SetWidth(w) self.w = w end
function cf:place(x, y) self.l, self.b = x, y end
local eb = frame({ es = ES })
function eb:GetLeft() return cf.l - 4 end; function eb:GetBottom() return cf.b - 26 end; function eb:GetWidth() return cf.w + 8 end
ChatFrame1, ChatFrame1EditBox = cf, eb
function GetPhysicalScreenSize() return 1920, 1080 end
function CreateFrame() return frame() end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
hooksecurefunc = function() end; EventRegistry = { RegisterCallback = function() end }
local any; any = setmetatable({}, { __index = function() return any end, __call = function() return nil end })
setmetatable(_G, { __index = function(_, k) if k:match('^[A-Z_]+$') then return nil end return any end })
local ok, err = pcall(dofile, "addons/OmaChat/OmaChat.lua")
if not ok then print("load: " .. tostring(err)) end
local f = events["EDIT_MODE_LAYOUTS_UPDATED"]; assert(f and f.onEvent, "listens for Edit Mode")
f.onEvent(f, "PLAYER_ENTERING_WORLD"); for _, t in ipairs(timers) do t() end
local L, R, B = eb:GetLeft() * ES * px, (eb:GetLeft() + eb:GetWidth()) * ES * px, eb:GetBottom() * ES * px
local function near(a, b) return math.abs(a - b) < 0.01 end
print(string.format("edit box: x %.2f..%.2f, bottom %.2f px", L, R, B))
assert(near(L, 51) and near(R, 457) and near(B, 18), "placed on the sheet's numbers")
print("ok")
