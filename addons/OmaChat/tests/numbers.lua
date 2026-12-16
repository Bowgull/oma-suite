-- Offline test of the number box flags (sheet omashu/remote/87): luajit tests/numbers.lua (from addons/OmaChat).
-- Takes numberFlags and typingFlag out of the real file and gives them pretend boxes.
local src = assert(io.open("OmaChat.lua")):read("*a")
local a, b = src:find("local function numberFlags", 1, true), src:find("-- The newest lines that fit", 1, true)
local focus
GetCurrentKeyBoardFocus = function() return focus end
local typingFlag = assert((loadstring or load)("local ourBox, ahOpen, searchBox = nil, false, function() end\n" .. src:sub(a, b - 1) .. "\nreturn typingFlag"))()
local function box(parent, o)
  o = o or {}
  local f = { GetParent = function() return parent end, IsObjectType = function(_, t) return t == "EditBox" end, IsVisible = function() return true end,
    IsNumeric = function() return o.numeric or false end, IsForbidden = function() return o.forbidden or false end }
  return f
end
local function is(name, want) local got = typingFlag(); assert(got == want, name .. ": " .. got .. ", not " .. want); print("ok " .. name) end
is("nothing has the keyboard", 0)
focus = box({}); is("a text box", 16)
focus = box({}, { numeric = true }); is("a number box", 48)
local imp = { boxes = {} }; for i = 1, 3 do imp.boxes[i] = box(imp, { numeric = true }) end
for i = 1, 3 do focus = imp.boxes[i]; is("Improved Forever part " .. i, 48 + i * 64) end
local mail = {}; mail.gold, mail.silver, mail.copper = box(mail), box(mail), box(mail)
focus = mail.silver; is("the game's silver box", 48 + 128)
local new = {}; new.GoldBox = box(new); focus = new.GoldBox; is("the newer gold box", 48 + 64)
focus = box(nil, { numeric = true }); is("a box with no parent", 48)
focus = box({ IsForbidden = function() return true end }, { numeric = true }); is("a protected parent", 48)
focus = box({}, { forbidden = true, numeric = true }); is("a protected box only says type", 16)
focus = box({}); focus.IsNumeric = function() error("secret") end; is("a box that refuses to answer", 16)
