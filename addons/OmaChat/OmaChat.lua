-- OmaChat: chat for the phone remote: new chat goes out as a thin line of coloured pixels along the very bottom-left
-- edge of the screen, and Couch Mode reads it back letter for letter. WoW's own chat log can't be used: WoW writes
-- it only when the game closes (tested 2026-11-09); research 2026-11-11 (reports/WoW live chat out of game.md)
-- found no better live route.
--
-- The strip (version 2, 2026-11-11): ONE row of 1x1 screen pixels on the bottom edge. Pixel 1 magenta, pixel 2 cyan,
-- pixel 3 = (2, 79, 77) ("v2"), then 3 bytes per pixel in red, green, blue (every level 0-255 arrives exactly: the
-- /omachat ramp test, 768 of 768). The bytes:
--   flags (1: chat box open, 2: the auction house is open, 4: its search box has the keyboard, 8: the game's own auction
--   window is the one showing, not ImprovedForever's, 16: some other text box in the game has the keyboard: mail, trade
--   money, bank search...) | how many lines (1) |
--   each line: number (2) + length (2) + speaker's class (1: 0 unknown, else WoW's class ID) + UTF-8 |
--   check (2: CRC-16/CCITT of every byte before it)
-- It always shows the NEWEST lines that fit (300 bytes, about 105 pixels), so a line stays on the strip for several
-- looks and Couch Mode loses nothing if it misses a moment; it keeps the lines whose number it hasn't had yet.
-- Version 1 (2x2 blocks, 6 bits each) was about 15 times the area; Couch Mode still reads both.
-- Lines are in WoWChatLog.txt's own format (that's what Aang reads).
local ROOM, GAP = 300, 0.15   -- bytes of lines on the strip, seconds between redraws

local strip = CreateFrame("Frame", "OmashuStrip", UIParent)
strip:SetFrameStrata("TOOLTIP"); strip:SetFrameLevel(10000)
strip:SetIgnoreParentScale(true); strip:SetScale(1)
local blocks, recent, nextId, drawnAt, dirty, lastFlags = {}, {}, 0, 0, true, nil

local function u16(t, n) t[#t + 1] = math.floor(n / 256) % 256; t[#t + 1] = n % 256 end
local function crc16(bytes)   -- CRC-16/CCITT-FALSE: catches torn or half-drawn frames the old sum let through
  local c = 0xFFFF
  for _, b in ipairs(bytes) do
    c = bit.bxor(c, bit.lshift(b, 8))
    for _ = 1, 8 do
      if bit.band(c, 0x8000) ~= 0 then c = bit.band(bit.bxor(bit.lshift(c, 1), 0x1021), 0xFFFF) else c = bit.band(bit.lshift(c, 1), 0xFFFF) end
    end
  end
  return c
end
local function draw(bytes)
  u16(bytes, crc16(bytes))
  local cols = { { 255, 0, 255 }, { 0, 255, 255 }, { 2, 79, 77 } }
  for i = 1, #bytes, 3 do cols[#cols + 1] = { bytes[i], bytes[i + 1] or 0, bytes[i + 2] or 0 } end
  local _, ph = GetPhysicalScreenSize()
  local px = 768 / ph / strip:GetEffectiveScale()   -- one screen pixel in this frame's units
  strip:ClearAllPoints(); strip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
  strip:SetSize(#cols * px, px)
  for i, c in ipairs(cols) do
    local t = blocks[i]
    if not t then
      t = strip:CreateTexture(nil, "OVERLAY"); blocks[i] = t
      if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    end
    t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", (i - 1) * px, 0)
    t:SetSize(px, px); t:SetColorTexture(c[1] / 255, c[2] / 255, c[3] / 255, 1); t:Show()
  end
  for i = #cols + 1, #blocks do blocks[i]:Hide() end
end

local function boxOpen() return ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() and 1 or 0 end

-- Auction search from the phone (sheet omashu/remote/14). aux keeps its search box private, so it's found on screen:
-- the EditBox carrying aux's own enter/complete/char handlers (aux's search bar is the only one with all three).
-- While it's on screen, Ctrl+Shift+F11 (a binding only while the auction house is open) puts the keyboard in it,
-- empty, so Couch Mode can type the search and press Enter (aux's own search). Couch Mode types only after the strip
-- says the box has the keyboard (flag 4), so letters never reach the game's key bindings.
local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded") or function() return false end
local auxBox, lookedAt = nil, 0
local function findAuxBox()
  if auxBox then return auxBox end
  if GetTime() - lookedAt < 1 then return nil end   -- the scan walks every frame: at most once a second
  lookedAt = GetTime()
  if not loaded("auxForever") then return nil end   -- no aux: never walk every frame for nothing
  local f = EnumerateFrames()
  while f do
    if f.IsObjectType and f:IsObjectType("EditBox") and type(f.enter) == "function" and type(f.complete) == "function"
      and type(f.char) == "function" then auxBox = f; return f end
    f = EnumerateFrames(f)
  end
end
local ahOpen = false
-- ImprovedForever's auction house (Bowgull 2026-11-26: the one auction house now, aux off). Its own search box only
-- shows in mouse mode, so the phone types into a hidden box of ours; Enter searches every category in its Buy tab
-- (ImprovedForever.AuctionBuy: main 0 = no category filter, search, Query). "name/exact" (aux's form) is cut to the name.
local function improved() local IF = rawget(_G, "ImprovedForever"); return IF and IF.AuctionBuy end
local ourBox = CreateFrame("EditBox", "OmashuAhSearchBox", UIParent)
ourBox:SetSize(4, 4); ourBox:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0); ourBox:SetAlpha(0)
ourBox:SetAutoFocus(false); ourBox:SetFontObject(ChatFontNormal); ourBox:SetMaxLetters(60); ourBox:Hide()
ourBox:SetScript("OnEscapePressed", function(b) b:SetText(""); b:ClearFocus() end)
ourBox:SetScript("OnEnterPressed", function(b)
  local text = (b:GetText() or ""):gsub("/exact$", ""):gsub("^%s+", ""):gsub("%s+$", "")
  b:SetText(""); b:ClearFocus()
  local B = improved()
  if text == "" or not B then return end
  if B.SetTab then pcall(B.SetTab, "buy") end
  B.main, B.sub, B.subsub, B.search = 0, 1, 1, text
  pcall(B.Query)
end)
-- The game's own auction window is the one on screen: ImprovedForever's is closed (the phone's lever, 2026-11-27).
-- ImprovedForever only makes the game's window see-through while its own is up, so "shown" alone isn't enough.
-- aux (2026-12-12, in front again) does the same: it keeps the game's window "shown" but see-through under its own.
local function gameWindow()
  local w, native = rawget(_G, "ImprovedForeverAuctionBuy"), rawget(_G, "AuctionHouseFrame")
  local aux = rawget(_G, "aux_frame")
  if aux then return ahOpen and native and native:IsShown() and native:GetAlpha() > 0 and not aux:IsShown() and true or false end
  return ahOpen and native and native:IsShown() and not (w and w:IsShown()) and true or false
end
-- The game's own search box. Couch Mode types straight into it and presses Enter, so the game runs its own search
-- from a real key press; this add-on only puts the keyboard there and selects what's in it (never sets its text,
-- which would mark the game's auction code as touched by an add-on).
local function gameBox()
  local bar = AuctionHouseFrame and AuctionHouseFrame.SearchBar
  return bar and bar.SearchBox
end
local function searchBox()
  if gameWindow() then return gameBox() end
  if improved() and loaded("ImprovedForever_Auction") then return ourBox end
  return findAuxBox()
end
local focusBtn = CreateFrame("Button", "OmashuAuxSearchFocus", UIParent)
focusBtn:SetScript("OnClick", function()
  local b = ahOpen and searchBox()
  if not b then return end
  if b == gameBox() then
    if b:IsVisible() then b:SetFocus(); b:HighlightText() end   -- what's typed replaces the old search
    return
  end
  b:Show()
  if b:IsVisible() then b:SetFocus(); b:SetText(""); b:SetCursorPosition(0) end
end)
-- The phone's "Switch window" button (Bowgull 2026-11-26): ImprovedForever's controller window <-> the game's own auction
-- window underneath it (ImprovedForever only makes that one invisible), for the phone trackpad. The auction house stays open.
-- With aux it presses aux's own two buttons: "Blizzard UI" on aux's window, "auxForever" on the game's (Cheap Upgrades lives there).
local function buttonSaying(frame, word)
  for _, c in ipairs({ frame:GetChildren() }) do
    if not (c.IsForbidden and c:IsForbidden()) and c:IsObjectType("Button") and c:IsShown() then
      local t = c:GetText()
      if type(t) == "string" and t:find(word, 1, true) then return c end
    end
  end
end
local swapBtn = CreateFrame("Button", "OmashuAhSwap", UIParent)
swapBtn:SetScript("OnClick", function()
  local aux, native = rawget(_G, "aux_frame"), rawget(_G, "AuctionHouseFrame")
  if aux then
    if not (ahOpen and native) or InCombatLockdown() then return end
    local ok, b = pcall(buttonSaying, aux:IsShown() and aux or native, aux:IsShown() and "Blizzard UI" or "auxForever")
    if ok and b then b:Click() end
    return
  end
  local B, w = improved(), rawget(_G, "ImprovedForeverAuctionBuy")
  if not (ahOpen and B and w) or InCombatLockdown() then return end
  if w:IsShown() then w:Hide() elseif B.Show then B.Show() end
end)
local SWAP = "CTRL-SHIFT-F10"
local KEY = "CTRL-SHIFT-F11"
local ahEv = CreateFrame("Frame")
ahEv:RegisterEvent("AUCTION_HOUSE_SHOW"); ahEv:RegisterEvent("AUCTION_HOUSE_CLOSED")
ahEv:SetScript("OnEvent", function(_, e)
  if e ~= "PLAYER_REGEN_ENABLED" then ahOpen = (e == "AUCTION_HOUSE_SHOW") end
  if ahOpen and improved() then ourBox:Show() else ourBox:ClearFocus(); ourBox:Hide() end
  if InCombatLockdown() then ahEv:RegisterEvent("PLAYER_REGEN_ENABLED"); return end   -- set (or cleared) once combat ends
  ahEv:UnregisterEvent("PLAYER_REGEN_ENABLED")
  if ahOpen then SetOverrideBindingClick(focusBtn, true, KEY, "OmashuAuxSearchFocus") else ClearOverrideBindings(focusBtn) end
  if ahOpen then SetOverrideBindingClick(swapBtn, true, SWAP, "OmashuAhSwap") else ClearOverrideBindings(swapBtn) end
end)
local function auxFlags()
  if not ahOpen then return 0 end
  local b = searchBox()
  -- 2 = the auction house is open (the lever works in either window); typing waits for 4 anyway
  return 2 + (b and b:IsVisible() and b:HasFocus() and 4 or 0) + (gameWindow() and 8 or 0)
end

-- Any other text box with the keyboard (sheet omashu/remote/24, Bowgull 2026-11-27: "trade mail and bank"). Every
-- Blizzard box (mail To/Subject/body, the gold/silver/copper boxes, bank search) is an EditBox, and the game says which
-- one has the keyboard. The chat box (flag 1) and the auction search boxes (flag 4) have their own flags.
-- 32 more = the box takes only numbers, so the phone shows its number pad (sheet omashu/remote/87). A money box also says
-- which part it is: 64 gold, 128 silver, 192 copper (Improved Forever keeps them in .boxes, the game names them).
local function numberFlags(f)
  local p, unit = f:GetParent(), 0
  if p and not (p.IsForbidden and p:IsForbidden()) then
    if type(p.boxes) == "table" and #p.boxes == 3 then
      for i = 1, 3 do if p.boxes[i] == f then unit = i end end
    else
      for i, k in ipairs({ "Gold", "Silver", "Copper" }) do if p[k:lower()] == f or p[k .. "Box"] == f then unit = i end end
    end
  end
  return (unit > 0 or f:IsNumeric()) and 32 + unit * 64 or 0
end
local function typingFlag()
  local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  if not f or f == ourBox then return 0 end
  -- A protected box (the game's own secure UI) can hold the keyboard. Asking it anything else from add-on code is
  -- forbidden and errors every frame (232 BugSack errors on 2026-12-01, and the strip stopped drawing, so the phone
  -- could not type). IsForbidden is the one question that is always allowed. Only text boxes ever hold the keyboard, and
  -- the phone's letters arrive as real key presses, so a protected box (the trade window's gold box) still says "type".
  if f.IsForbidden and f:IsForbidden() then return 16 end
  local ok, isBox = pcall(f.IsObjectType, f, "EditBox")
  if not ok or not isBox or not f:IsVisible() then return 0 end
  if ChatEdit_GetActiveWindow and f == ChatEdit_GetActiveWindow() then return 0 end
  if ahOpen and f == searchBox() then return 0 end
  local good, n = pcall(numberFlags, f)
  return 16 + (good and n or 0)
end

-- The newest lines that fit, oldest first.
local function packet(flags)
  local pick, used = {}, 0
  for i = #recent, 1, -1 do
    local l = recent[i]
    if used + #l.text + 5 > ROOM then break end
    table.insert(pick, 1, l); used = used + #l.text + 5
  end
  local bytes = { flags, #pick }
  for _, l in ipairs(pick) do
    u16(bytes, l.id); u16(bytes, #l.text); bytes[#bytes + 1] = l.cls or 0
    for i = 1, #l.text do bytes[#bytes + 1] = l.text:byte(i) end
  end
  return bytes
end

strip:SetScript("OnUpdate", function()
  local now, flags = GetTime(), boxOpen() + auxFlags() + typingFlag()
  if flags ~= lastFlags then dirty = true end
  if dirty and now - drawnAt >= GAP then draw(packet(flags)); drawnAt = now; dirty = false; lastFlags = flags end
end)

-- Chat events, written the way WoWChatLog.txt writes them (that's what Aang reads).
local LABEL = {
  CHAT_MSG_GUILD = "Guild", CHAT_MSG_OFFICER = "Officer", CHAT_MSG_PARTY = "Party", CHAT_MSG_PARTY_LEADER = "Party Leader",
  CHAT_MSG_RAID = "Raid", CHAT_MSG_RAID_LEADER = "Raid Leader", CHAT_MSG_RAID_WARNING = "Raid Warning",
  CHAT_MSG_INSTANCE_CHAT = "Instance", CHAT_MSG_INSTANCE_CHAT_LEADER = "Instance Leader",
}
local function short(name) return (Ambiguate and name and Ambiguate(name, "short")) or name or "" end
local function body(event, text, who, _, _, _, _, _, chanNum, chanName)
  who = short(who)
  if LABEL[event] then return "[" .. LABEL[event] .. "] " .. who .. ": " .. text end
  if event == "CHAT_MSG_CHANNEL" then return "[" .. chanNum .. ". " .. chanName .. "] " .. who .. ": " .. text end
  if event == "CHAT_MSG_SAY" then return who .. " says: " .. text end
  if event == "CHAT_MSG_YELL" then return who .. " yells: " .. text end
  if event == "CHAT_MSG_WHISPER" then return who .. " whispers: " .. text end
  if event == "CHAT_MSG_WHISPER_INFORM" then return "To " .. who .. ": " .. text end
  if event == "CHAT_MSG_EMOTE" then return who .. " " .. text end
  if event == "CHAT_MSG_ACHIEVEMENT" or event == "CHAT_MSG_GUILD_ACHIEVEMENT" then return (text:gsub("%%s", who)) end
  return text   -- system, text emotes
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
  "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_SYSTEM", "CHAT_MSG_ACHIEVEMENT", "CHAT_MSG_GUILD_ACHIEVEMENT",
  "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
  "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }) do f:RegisterEvent(e) end
f:RegisterEvent("PLAYER_ENTERING_WORLD"); f:RegisterEvent("DISPLAY_SIZE_CHANGED"); f:RegisterEvent("UI_SCALE_CHANGED")
-- Locked chat (2026-11-11, research 'WoW live chat out of game'): Forever has Midnight's "secret values". In boss
-- fights, Mythic+, PvP and some instances a chat line reaches add-ons locked: it can be shown but not read, so it
-- can't go on the strip (counting or reading its letters is an error). Such lines are skipped, and the phone gets
-- one plain line saying chat is hidden here, at most every 30 s.
local function locked(v) return issecretvalue and v ~= nil and issecretvalue(v) or false end
-- The speaker's class for the phone's name colours (2026-11-11, Bowgull: "On the phone I'd like to see colours"): the
-- chat event's 12th value is the speaker's GUID; GetPlayerInfoByGUID gives back the English class name, sent as WoW's
-- class ID. 0 = unknown (system lines, NPCs, locked chat, a player WoW has no info on yet).
local CLASSID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7, MAGE = 8,
  WARLOCK = 9, MONK = 10, DRUID = 11, DEMONHUNTER = 12, EVOKER = 13 }
local function classOf(guid)
  if type(guid) ~= "string" or guid == "" or locked(guid) or not GetPlayerInfoByGUID then return 0 end
  local ok, _, eng = pcall(GetPlayerInfoByGUID, guid)
  if not ok or locked(eng) then return 0 end
  return CLASSID[eng] or 0
end
local hiddenAt = -1e9
local function onLocked()
  local now = GetTime(); if now - hiddenAt < 30 then return end
  hiddenAt = now
  recent[#recent + 1] = { id = (nextId % 65535) + 1, text = date("%m/%d %H:%M:%S") .. string.format(".%03d", math.floor((now % 1) * 1000))
    .. "  OmaChat: chat is hidden here (WoW keeps chat from add-ons in this fight or instance)" }
  nextId = (nextId % 65535) + 1
  if #recent > 40 then table.remove(recent, 1) end
  dirty = true
end
-- "No player named X is currently playing" from other add-ons' hidden messages (Mastercraft's crafter network asks
-- players nearby; Bowgull 2026-11-26: keep the network, hide the noise): hidden in game chat and on the phone. A name
-- he whispered himself in the last 30 s still shows, so he still learns his friend is offline.
local mine = {}
local function short(n) n = n:gsub("%-.*$", ""); return n:lower() end   -- "Bob-Realm" and "Bob" are the same friend
local function sent(_, kind, _, target) if kind == "WHISPER" and type(target) == "string" then mine[short(target)] = GetTime() end end
if hooksecurefunc then
  hooksecurefunc("SendChatMessage", sent)                                  -- older chat code
  if C_ChatInfo and C_ChatInfo.SendChatMessage then hooksecurefunc(C_ChatInfo, "SendChatMessage", sent) end   -- newer
end
local NOT_FOUND = (ERR_CHAT_PLAYER_NOT_FOUND_S or "No player named '%s' is currently playing."):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)")
local function noise(text)
  if locked(text) or type(text) ~= "string" then return false end   -- secret in a fight (type() still says "string"; 2026-12-14)
  local name = text:match("^" .. NOT_FOUND .. "$")
  if not name then return false end
  local at = mine[short(name)]
  return not (at and GetTime() - at < 30)
end
if ChatFrame_AddMessageEventFilter then
  ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, text) if noise(text) then return true end end)
end
f:SetScript("OnEvent", function(_, event, ...)
  if event:sub(1, 9) ~= "CHAT_MSG_" then dirty = true; return end   -- screen changed: redraw
  if event == "CHAT_MSG_SYSTEM" and noise((...)) then return end
  local text0, who0, _, _, _, _, _, _, chan0 = ...
  if locked(text0) or locked(who0) or locked(chan0) then return onLocked() end
  local ok, b = pcall(body, event, ...)
  if not ok or locked(b) or type(b) ~= "string" or b == "" then return end
  local cls = classOf(select(12, ...))
  local t = GetTime()
  -- a link's code is long and the phone only needs its kind and number: the rest goes, so the words fit
  b = b:gsub("|H(%l+):(%d+):[^|]*|h", "|H%1:%2|h"):gsub("|Htrade:[^|]*|h(.-)|h", "%1")
  local text = date("%m/%d %H:%M:%S") .. string.format(".%03d", math.floor((t % 1) * 1000)) .. "  " .. b
  if #text > ROOM - 5 then text = text:sub(1, ROOM - 5) end
  nextId = (nextId % 65535) + 1
  recent[#recent + 1] = { id = nextId, text = text, cls = cls }
  if #recent > 40 then table.remove(recent, 1) end
  dirty = true
end)

-- ---------- Guild, who's on (phone sheet 11, Bowgull 2026-11-10) ----------
-- The online guild list rides the same strip as chat lines, one member per line, trickled out (one line every half
-- second) so a burst never pushes chat off the strip:   {omashu-guild} <list> <i>/<n> Name|level|CLASS|zone
-- <list> numbers each full list; Aang swaps its list in only once it has all n lines of one. "<list> 0/0" = nobody
-- (or not in a guild). Sent when the list changes and again every 60 s; WoW is asked for a fresh roster every 30 s.
local TAG, queue, lastSig, listNo, trickleAt = "{omashu-guild} ", {}, nil, 0, 0
local function stamp() local t = GetTime(); return date("%m/%d %H:%M:%S") .. string.format(".%03d", math.floor((t % 1) * 1000)) .. "  " end
local function push(text)
  if #text > ROOM - 5 then text = text:sub(1, ROOM - 5) end
  nextId = (nextId % 65535) + 1
  recent[#recent + 1] = { id = nextId, text = text }
  if #recent > 40 then table.remove(recent, 1) end
  dirty = true
end
local function clean(s) return (tostring(s or ""):gsub("[|\r\n]", " ")) end
local function onlineList()
  local out, me = {}, UnitName("player")
  if not (IsInGuild and IsInGuild()) then return out end
  for i = 1, (GetNumGuildMembers() or 0) do
    local name, _, _, level, _, zone, _, _, online, _, class = GetGuildRosterInfo(i)
    if name and online then out[#out + 1] = { n = short(name), l = tonumber(level) or 0, c = class or "", z = zone or "" } end
  end
  table.sort(out, function(a, b)
    if (a.n == me) ~= (b.n == me) then return b.n == me end      -- you at the bottom
    if a.l ~= b.l then return a.l > b.l end                      -- highest level first
    return a.n < b.n
  end)
  return out
end
local function sendList()
  local list, parts = onlineList(), {}
  for _, m in ipairs(list) do parts[#parts + 1] = m.n .. "|" .. m.l .. "|" .. m.c .. "|" .. clean(m.z) end
  local sig = table.concat(parts, ";")
  if sig == lastSig then return end
  lastSig = sig; listNo = (listNo % 9999) + 1; queue = {}
  if #list == 0 then queue[1] = TAG .. listNo .. " 0/0" end
  for i, p in ipairs(parts) do queue[#queue + 1] = TAG .. listNo .. " " .. i .. "/" .. #parts .. " " .. p end
end
local g = CreateFrame("Frame")
g:RegisterEvent("PLAYER_ENTERING_WORLD"); g:RegisterEvent("GUILD_ROSTER_UPDATE"); g:RegisterEvent("PLAYER_GUILD_UPDATE")
g:SetScript("OnEvent", function(_, e) if e == "PLAYER_ENTERING_WORLD" then lastSig = nil end; pcall(sendList) end)
local asked = 0
g:SetScript("OnUpdate", function()
  local now = GetTime()
  -- every 60 s the whole list goes again even if unchanged: a reader that missed part of it (Couch Mode restarting,
  -- a reload) still gets a complete list within a minute (2026-11-10: lines 1-4 of 7 were missed after a reload)
  if now - (g.full or 0) > 60 and #queue == 0 then g.full = now; lastSig = nil; pcall(sendList) end
  if now - asked > 30 then asked = now; if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end end
  if #queue > 0 and now - trickleAt >= 0.5 then trickleAt = now; push(stamp() .. table.remove(queue, 1)) end
end)

-- ---------- Live for the phone: level, gold, where he is, bags, skills, talents (2026-12-12, mockups 82 to 85) ----------
-- The same strip, one short line every half second, after the guild list, so chat is never pushed off:
--   {omashu-me} Name|CLASS|level|xp|xpMax|copper|points to spend|0 or 1 (a city or an inn)|zone|subzone
--   {omashu-weapon} CLASS|item|subclass|damage a second      what is in his main hand (0|-1|0 = nothing), 2026-12-13
--   {omashu-trip} <stop>/<stops> w or h <stop>><next>      the round OmaRoute is walking for the phone (0/0 = none), 2026-12-13
--   {omashu-bags} <list> <i>/<n> bag.slot.id.count,...      {omashu-skills} and {omashu-talents} <list> <i>/<n> Name=rank;...
--   {omashu-prices} <minute> id.copper,...      what one costs at the auction house, as he just saw it there, 2026-12-14
-- <list> numbers each full list, as for the guild; "<list> 0/0" = empty. A thing is read 3 s after it last changed and
-- sent only when it is different; everything goes again every 3 minutes, for a reader that missed a part.
local PART = 130                                     -- bytes of one line's items: chat lines still fit beside it
local live = { queue = {}, sig = {}, no = {}, due = {}, all = 0, at = 0 }
local function sendParts(what, items, sep)
  local sig = table.concat(items, sep)
  if sig == live.sig[what] then return end
  live.sig[what] = sig; live.no[what] = ((live.no[what] or 0) % 9999) + 1
  for i = #live.queue, 1, -1 do if live.queue[i].what == what then table.remove(live.queue, i) end end   -- an older list still waiting is out of date
  local parts = {}
  for _, it in ipairs(items) do
    local p = parts[#parts]
    if p and #p + #sep + #it <= PART then parts[#parts] = p .. sep .. it else parts[#parts + 1] = it end
  end
  local head = "{omashu-" .. what .. "} " .. live.no[what] .. " "
  if #parts == 0 then live.queue[#live.queue + 1] = { what = what, text = head .. "0/0" } end
  for i, p in ipairs(parts) do live.queue[#live.queue + 1] = { what = what, text = head .. i .. "/" .. #parts .. " " .. p } end
end
-- {omashu-gold} <CLASS> <one line as OmaGold wrote it>: the phone's gold line grows while he plays (2026-12-12). again = the
-- same stretch of looting, now with more in it: only the newest waits.
function OmaChatGold(line, again)
  local q, text = live.queue, "{omashu-gold} " .. (select(2, UnitClass("player")) or "?") .. " " .. tostring(line):sub(1, 200)
  if again then for i = #q, 1, -1 do if q[i].what == "gold" then if q[i].loot == line:match("^%d+") then q[i].text = text; return end break end end end
  q[#q + 1] = { what = "gold", text = text, loot = line:find("|loot", 1, true) and line:match("^%d+") or nil }
end
local function spellNamed(id) return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and (GetSpellInfo(id))) end
-- his talents and the points he can still spend, read as OmaBook reads them
local function readTalents()
  local ranks, unspent = {}, 0
  local cfg = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
  local info = cfg and C_Traits.GetConfigInfo(cfg)
  if not info then return nil, 0 end
  for _, tree in ipairs(info.treeIDs or {}) do
    for _, c in ipairs(C_Traits.GetTreeCurrencyInfo and C_Traits.GetTreeCurrencyInfo(cfg, tree, false) or {}) do unspent = unspent + (c.quantity or 0) end
    for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
      local n = C_Traits.GetNodeInfo(cfg, node)
      local rank = n and (n.activeRank or n.ranksPurchased or 0) or 0
      if rank > 0 then
        local entry = n.activeEntry and n.activeEntry.entryID or (n.entryIDs and n.entryIDs[1])
        local e = entry and C_Traits.GetEntryInfo(cfg, entry)
        local def = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
        local sid = def and (def.spellID or def.overriddenSpellID)
        local name = sid and spellNamed(sid)
        if name then ranks[name] = rank end
      end
    end
  end
  return ranks, unspent
end
local function ranked(t)
  local out = {}
  for n, r in pairs(t) do
    if type(r) == "number" and r > 0 and r < 1000 and #n >= 2 and #n <= 60 then out[#out + 1] = clean(n):gsub("[=;]", " ") .. "=" .. r end
  end
  table.sort(out); return out
end
local READ = {}
function READ.me()
  local name, class, level = UnitName("player"), select(2, UnitClass("player")), UnitLevel("player")
  local xp, xpMax, money = UnitXP("player"), UnitXPMax("player"), GetMoney()
  if locked(name) or locked(level) or locked(xp) or locked(xpMax) or locked(money) or not (name and class and level) then return end
  local line = table.concat({ clean(name), class, level, xp or 0, xpMax or 0, money or 0, math.min(99, live.unspent or 0), IsResting() and 1 or 0,
    clean(GetRealZoneText()):sub(1, 60), clean(GetSubZoneText()):sub(1, 60) }, "|")
  if line == live.sig.me then return end
  live.sig.me = line
  for i = #live.queue, 1, -1 do if live.queue[i].what == "me" then table.remove(live.queue, i) end end
  table.insert(live.queue, 1, { what = "me", text = "{omashu-me} " .. line })   -- first: the header reads it
end
-- the weapon in his hand, so a swap shows at once (OmaBook saves it only at logout); read as OmaBook reads it
function READ.weapon()
  local class, id = select(2, UnitClass("player")), GetInventoryItemID and GetInventoryItemID("player", 16)
  if locked(id) or not class then return end
  local link = id and GetInventoryItemLink and GetInventoryItemLink("player", 16)
  if locked(link) then return end
  local stats = link and ((C_Item and C_Item.GetItemStats and C_Item.GetItemStats(link)) or (GetItemStats and GetItemStats(link))) or {}
  local sub, dps = id and C_Item and C_Item.GetItemInfoInstant and select(7, C_Item.GetItemInfoInstant(id)), stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT
  local line = ("%s|%d|%d|%.2f"):format(class, id or 0, type(sub) == "number" and sub or -1, type(dps) == "number" and dps or 0)
  if line == live.sig.weapon then return end
  live.sig.weapon = line
  for i = #live.queue, 1, -1 do if live.queue[i].what == "weapon" then table.remove(live.queue, i) end end
  live.queue[#live.queue + 1] = { what = "weapon", text = "{omashu-weapon} " .. line }
end
-- the round his list is taking him on (OmaRoute's OmaTrip); nothing is said until there has been one
function READ.trip()
  local line = _G.OmaTrip
  if type(line) ~= "string" or line == live.sig.trip or line == "0/0" and not live.trip then return end
  live.sig.trip, live.trip = line, true
  for i = #live.queue, 1, -1 do if live.queue[i].what == "trip" then table.remove(live.queue, i) end end
  table.insert(live.queue, 1, { what = "trip", text = "{omashu-trip} " .. clean(line):sub(1, 160) })
end
function OmaChatTrip() live.due.trip = GetTime() end
function READ.bags()
  local C, out = C_Container, {}
  for bag = 0, 4 do
    for slot = 1, (C.GetContainerNumSlots(bag) or 0) do
      local i = C.GetContainerItemInfo(bag, slot)
      if i and locked(i.itemID) then return end
      if i and i.itemID then out[#out + 1] = bag .. "." .. slot .. "." .. i.itemID .. "." .. math.max(1, i.stackCount or 1) end
    end
  end
  sendParts("bags", out, ",")
end
function READ.skills()
  local t = {}
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do local name, header, _, rank = GetSkillLineInfo(i); if name and not header then t[name] = rank end end
  end
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }   -- primary 1 and 2, archaeology, fishing, cooking, first aid: any may be nil
    for k = 1, 8 do if list[k] then local name, _, rank = GetProfessionInfo(list[k]); if name then t[name] = rank end end end
  end
  if next(t) then sendParts("skills", ranked(t), ";") end   -- nothing read (still loading) is not "no skills"
end
function READ.talents()
  local ranks, unspent = readTalents()
  if not ranks then return end
  live.unspent = unspent
  sendParts("talents", ranked(ranks), ";")
  READ.me()
end
-- What one costs, for the belt on the phone (2026-12-14): a scan or a search of Improved Forever tells its own price
-- book (A.Record); we only listen, and keep the belt's items. They go out last, when nothing else waits, a few a line.
local BELT = {}
for id in ("118 724 787 858 929 954 955 1017 1082 1181 1477 1710 1712 2289 2290 2454 2455 2457 2680 2681 2682 2683 2684 " ..
  "2685 2687 2862 2863 2871 2888 3012 3220 3239 3240 3241 3383 3385 3390 3391 3662 3663 3664 3665 3666 3726 3727 " ..
  "3728 3729 3824 3827 3829 3928 4419 4424 4425 4426 4457 4592 5095 5472 5474 5477 5479 5480 5525 5526 5527 6038 " ..
  "6149 6290 6887 6888 6890 7806 7807 7808 7964 7965 8364 8949 9155 9179 9187 9206 10306 10308 10309 10310 11584 " ..
  "12209 12210 12212 12213 12214 12215 12216 12218 12224 12404 12643 12820 13443 13444 13446 13447 13452 13453 " ..
  "13454 13512 13851 13927 13928 13929 13931 13932 13933 13934 13935 16766 16971 17197 17198 17222 18045 18254 " ..
  "18262 20074 20452 20744 20745 20746 20747 20750 21023 21072 21217 21546 246948 247754 247755 249865 249866 " ..
  "249867 249868 249869 249870 249871 249872 249873 249874 249875 249876 250065 250066 250067 250068 250069 250070 " ..
  "250071 250072 250073 250074 250075 250076 250077 250078 250079 250080 250081 250328 250330 250331 250332 250333 " ..
  "250336 250337 250338 250339 250340 250341 250342 250344 250345 250346 250347 250348 250349 250350 250351 250353 " ..
  "250354 263509 263512 268912 268913 274971 274976 275069 277483 277493 " ..
  -- what the Gold page may flip (omagold.ts FLIPS, 2026-12-14)
  "2589 2592 4306 4338 2318 2319 4234 4304 2770 2771 2772 3858 2840 3576 2841 3575 3859 3860 " ..
  "2836 2838 7912 2775 2776 7911 2842 3577 6037 774 818 1210 1206 1705 1529 3864 7909 7910"):gmatch("%d+") do BELT[tonumber(id)] = true end
local seen = { price = {}, at = {}, n = 0 }
local function hearPrices()
  local A = rawget(_G, "ImprovedForever"); A = A and A.Auction
  if seen.on or not (A and type(A.Record) == "function") then return end
  seen.on = true
  hooksecurefunc(A, "Record", function(id, lowest)
    if not BELT[id] or type(lowest) ~= "number" or lowest < 1 then return end
    if not seen.price[id] then seen.n = seen.n + 1 end
    seen.price[id], seen.at[id], seen.ready = math.floor(lowest), math.floor(time() / 60), GetTime() + 1
  end)
end
local function priceLine()   -- the waiting ones of one minute, as many as fit
  local minute, out, len = nil, {}, 0
  for id, c in pairs(seen.price) do
    minute = minute or seen.at[id]
    local it = id .. "." .. c
    if seen.at[id] == minute and len + #it + 1 <= PART then out[#out + 1] = it; len = len + #it + 1; seen.price[id] = nil; seen.n = seen.n - 1 end
  end
  if minute then return "{omashu-prices} " .. minute .. " " .. table.concat(out, ",") end
end
-- Gold coming in (sheet 126, 2026-12-15): what his listings bring after the 5% cut. Read at the auction house, again the
-- moment he posts or cancels; sold and ran-out come from the game's own lines, and a sale leaves when its gold reaches his
-- bags (OmaGold). Not the mailbox: by then "it's already in my bags". The last list goes again every 3 minutes with the
-- rest. Nothing read yet this session = nothing sent, so a /reload never empties the phone's list.
--   {omashu-ah} <list> <i>/<n> <a|s>.<id>.<count>.<copper after the cut>.<minutes left>.<name>;...   a = up, s = sold
local coming = {}
local function rowName(n) return clean(tostring(n or "?")):gsub("[;|]", " "):sub(1, 60) end
function READ.ah()
  local A = C_AuctionHouse
  if coming.ahOpen and A and A.GetNumOwnedAuctions and A.GetOwnedAuctionInfo then
    local out = {}
    for i = 1, (A.GetNumOwnedAuctions() or 0) do
      local a = A.GetOwnedAuctionInfo(i)
      local id = a and a.itemKey and a.itemKey.itemID
      if a and id and not locked(id) and not locked(a.buyoutAmount) then
        local each, n = a.buyoutAmount or a.bidAmount or 0, math.max(1, a.quantity or 1)
        local ok, k = pcall(A.GetItemKeyInfo, a.itemKey)
        local stack = ok and k and k.isCommodity
        if stack == nil then stack = (C_Item and C_Item.GetItemMaxStackSizeByID and (C_Item.GetItemMaxStackSizeByID(id) or 1) or 1) > 1 end
        local total = stack and each * n or each
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (a.itemLink and a.itemLink:match("%[(.-)%]")) or ("item " .. id)
        out[#out + 1] = ("%s.%d.%d.%d.%d.%s"):format(a.status == 1 and "s" or "a", id, n, math.floor(total * 0.95), math.floor((a.timeLeftSeconds or 0) / 60), rowName(name))
      end
    end
    coming.ah = out
  end
  if coming.ah then sendParts("ah", coming.ah, ";") end
end
do
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "OWNED_AUCTIONS_UPDATED",
    "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_CANCELED" }) do pcall(f.RegisterEvent, f, e) end
  -- his own listings, asked again a moment after he posts or cancels one (2026-12-15: "I want it all real time")
  local asked = 0
  local function ask(wait)
    C_Timer.After(wait, function()
      local A = C_AuctionHouse
      if coming.ahOpen and A and A.QueryOwnedAuctions and GetTime() - asked > 1 and (not A.IsThrottledMessageSystemReady or A.IsThrottledMessageSystemReady()) then asked = GetTime(); pcall(A.QueryOwnedAuctions, {}) end
    end)
  end
  f:SetScript("OnEvent", function(_, e)
    if e == "AUCTION_HOUSE_SHOW" then
      coming.ahOpen = true
      ask(2)   -- once when it opens: the same question the Auctions tab asks
    elseif e == "AUCTION_HOUSE_AUCTION_CREATED" or e == "AUCTION_CANCELED" then ask(1.5)
    elseif e == "AUCTION_HOUSE_CLOSED" then coming.ahOpen = nil end
    local w = e == "OWNED_AUCTIONS_UPDATED" and "ah" or nil
    if w then live.due[w] = live.due[w] or GetTime() + 1 end
  end)
end
-- Buffs already on (2026-12-15: "warn with time left; a second hold uses it anyway"): seconds left on the stone or oil, the
-- elixir (matched to the spells of the elixirs in OmaRank) and Well Fed. {omashu-buff} <weapon>|<elixir>|<food>, 0 = not on.
-- Sent when one comes or goes or a minute passes. A fight can hide auras: then nothing is sent and the phone keeps the last.
local function auraLeft(match)
  if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return 0 end
  for i = 1, 40 do
    local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
    if not ok or not a then return 0 end
    if locked(a.spellId) or locked(a.name) or locked(a.expirationTime) then return nil end
    if match(a) then return a.expirationTime and a.expirationTime > 0 and math.max(1, math.floor(a.expirationTime - GetTime())) or 3600 end
  end
  return 0
end
function READ.buff()
  local okW, has, ms = pcall(GetWeaponEnchantInfo or function() end)
  if not okW or locked(has) or locked(ms) then return end
  local weapon = has and math.max(1, math.floor((ms or 0) / 1000)) or 0
  local spells = {}
  for _, id in ipairs(type(OmaRank) == "table" and type(OmaRank.elixir) == "table" and OmaRank.elixir or {}) do
    local _, sid = (C_Item and C_Item.GetItemSpell or function() end)(id)
    if sid then spells[sid] = true end
  end
  local elixir = auraLeft(function(a) return spells[a.spellId] end)
  local food = auraLeft(function(a) return a.name == "Well Fed" end)
  if elixir == nil or food == nil then return end
  local line = ("%d|%d|%d"):format(weapon, elixir, food)
  local sig = ("%d|%d|%d|%d"):format(weapon > 0 and 1 or 0, elixir > 0 and 1 or 0, food > 0 and 1 or 0, math.floor(GetTime() / 60))
  if sig == live.sig.buff then return end
  live.sig.buff = sig
  for i = #live.queue, 1, -1 do if live.queue[i].what == "buff" then table.remove(live.queue, i) end end
  live.queue[#live.queue + 1] = { what = "buff", text = "{omashu-buff} " .. line }
end
local ORDER = { "talents", "me", "trip", "weapon", "skills", "bags", "ah", "buff" }
local WHEN = {
  PLAYER_ENTERING_WORLD = ORDER, PLAYER_LEVEL_UP = ORDER, TRAIT_CONFIG_UPDATED = { "talents" }, SKILL_LINES_CHANGED = { "skills" },
  PLAYER_EQUIPMENT_CHANGED = { "weapon" }, BAG_UPDATE_DELAYED = { "bags" }, PLAYER_MONEY = { "me" }, PLAYER_XP_UPDATE = { "me" }, PLAYER_UPDATE_RESTING = { "me" },
  ZONE_CHANGED = { "me" }, ZONE_CHANGED_INDOORS = { "me" }, ZONE_CHANGED_NEW_AREA = { "me" },
  UNIT_AURA = { "buff" }, UNIT_INVENTORY_CHANGED = { "buff" },
}
local lv = CreateFrame("Frame")
for e in pairs(WHEN) do pcall(lv.RegisterEvent, lv, e) end
lv:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_ENTERING_WORLD" then hearPrices() end
  local at = GetTime() + 3
  for _, w in ipairs(WHEN[e] or {}) do live.due[w] = live.due[w] or at end   -- a busy stretch (looting) still sends every 3 s
end)
lv:SetScript("OnUpdate", function()
  local now = GetTime()
  if now - live.all > 180 and #live.queue == 0 then
    live.all = now; live.sig = {}
    for _, w in ipairs(ORDER) do live.due[w] = live.due[w] or now + 3 end
  end
  for _, w in ipairs(ORDER) do
    if live.due[w] and now >= live.due[w] then live.due[w] = nil; pcall(READ[w]); return end   -- one read a frame
  end
  if #live.queue > 0 and #queue == 0 and now - trickleAt >= 0.5 then trickleAt = now; push(stamp() .. table.remove(live.queue, 1).text)
  elseif seen.n > 0 and now >= seen.ready and #live.queue == 0 and #queue == 0 and now - trickleAt >= 0.5 then
    trickleAt = now; local l = priceLine(); if l then push(stamp() .. l) end
  end
end)

-- ---------- The phone's belt keys (sheets omashu/remote/118 and 123, Bowgull 2026-12-14 and 15) ----------
-- A hold on a belt item presses one Ctrl+Shift key once, and that press clicks one hidden secure button: one hold, one
-- press, one item. Each button is set and changed only out of a fight (the game locks them then). It uses what is in
-- his bags and he is high enough to use: the one he has most of, as on the phone's belt. The stone goes straight onto
-- the main hand and only one that fits the weapon (sharpening for blades, weightstone for maces and staves, oil for
-- any). Camp things go down at his feet. Nothing here ever moves him. The phone is told which:
--   {omashu-use} <kind>|<id>            what a press of that kind's key uses now (0 = nothing)
--   {omashu-used} <kind>|<n>|<id>|<c>   press n arrived; c = 1 in a fight
-- Keys: food F8 (as on 12-14), elixir F1, weapon F2, sleep F3, fire F4, candle F5, chair F6, all with Ctrl+Shift.
do
  local function ids(t) local o = {}; for id in t:gmatch("%d+") do o[tonumber(id)] = true end; return o end
  local FOOD = ids("724 787 1017 1082 2680 2681 2682 2683 2684 2685 2687 2888 3220 3662 3663 3664 3665 3666 3726 3727 3728 3729 " ..
    "4457 4592 5095 5472 5474 5477 5479 5480 5525 5526 5527 6038 6290 6887 6888 6890 7806 7807 7808 8364 11584 12209 " ..
    "12210 12212 12213 12214 12215 12216 12218 12224 13851 13927 13928 13929 13931 13932 13933 13934")
  local ELIXIR = ids("954 955 1181 1477 1712 2289 2290 2454 2457 3012 3383 3390 3391 4419 4424 4425 4426 8949 9155 9179 9187 " ..
    "9206 10306 10308 10309 10310 12820 13447 13452 13453 13454 13512 21546 246948 247754 247755 250328 250330 250331 " ..
    "250332 250333 250336 250337 250338 250339 250340 250341 250342 250344 250345 250346 250347 250348 250349 250350 " ..
    "250351 250353 250354")
  local SHARP, WEIGHT = ids("2862 2863 2871 7964 12404 18262"), ids("3239 3240 3241 7965 12643")
  local OIL = ids("3824 3829 20744 20745 20746 20747 20750")
  local function holding()   -- nil: no weapon; else true for a mace or staff
    local w = GetInventoryItemID and GetInventoryItemID("player", 16)
    if not w then return nil end
    local blunt = false
    if C_Item and C_Item.GetItemInfoInstant then
      local _, _, _, _, _, cls, sub = C_Item.GetItemInfoInstant(w)
      blunt = cls == 2 and (sub == 4 or sub == 5 or sub == 10)   -- one- and two-handed maces, staves
    end
    return blunt
  end
  local function stoneFits(id)
    if OIL[id] then return true end
    local blunt = holding()
    if blunt == nil then return false end
    if blunt then return WEIGHT[id] == true end
    return SHARP[id] == true
  end
  local function only(id) return function(x) return x == id end end
  -- kind, key, which items, the macro for one
  local KINDS = {
    { "food",   "F8", function(id) return FOOD[id] end,   function(id) return "/use item:" .. id end },
    { "elixir", "F1", function(id) return ELIXIR[id] end, function(id) return "/use item:" .. id end },
    { "weapon", "F2", stoneFits,                         function(id) return "/use item:" .. id .. "\n/use 16" end },
    { "sleep",  "F3", only(211527), function(id) return "/use [@player] item:" .. id end },
    { "fire",   "F4", only(279981), function(id) return "/use item:" .. id end },   -- no [@player]: the campfire refuses it (2026-12-15)
    { "candle", "F5", only(279962), function(id) return "/use [@player] item:" .. id end },
    { "chair",  "F6", only(279979), function(id) return "/use [@player] item:" .. id end },
  }
  local function tell(text) live.queue[#live.queue + 1] = { what = "use", text = text } end
  local function levelOf(id)
    local info = C_Item and C_Item.GetItemInfo or rawget(_G, "GetItemInfo")
    local need = info and select(5, info(id))
    return tonumber(need) or 0
  end
  local function bagCounts()
    local n = {}
    for bag = 0, 4 do
      for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
        local i = C_Container.GetContainerItemInfo(bag, slot)
        local id = i and i.itemID
        if id and not locked(id) then n[id] = (n[id] or 0) + (i.stackCount or 1) end
      end
    end
    return n
  end
  local keys = {}
  for _, k in ipairs(KINDS) do
    local name = "OmashuUse" .. k[1]:sub(1, 1):upper() .. k[1]:sub(2)
    local btn = CreateFrame("Button", k[1] == "food" and "OmashuUseFood" or name, UIParent, "SecureActionButtonTemplate")
    btn:RegisterForClicks("AnyDown"); btn:SetAttribute("useOnKeyDown", true); btn:SetAttribute("type", "macro")
    local key = { kind = k[1], bind = "CTRL-SHIFT-" .. k[2], fits = k[3], macro = k[4], btn = btn, item = 0, presses = 0, bound = false }
    btn:SetScript("PostClick", function()
      key.presses = key.presses + 1
      tell("{omashu-used} " .. key.kind .. "|" .. key.presses .. "|" .. key.item .. "|" .. (InCombatLockdown() and 1 or 0))
    end)
    keys[#keys + 1] = key
  end
  -- The phone's one order (OmaRank.lua, written by the phone server, 2026-12-15: "the strongest I carry"): the first one he
  -- carries and is high enough for. A stone must fit the weapon (s = blades, b = maces and staves; none = an oil, any weapon).
  local function rankPick(key, n)
    local R = type(OmaRank) == "table" and OmaRank[key.kind]
    if type(R) ~= "table" then return nil end
    local lvl, edge = UnitLevel("player"), type(OmaRank.edge) == "table" and OmaRank.edge or {}
    for _, id in ipairs(R) do
      if type(id) == "number" and (n[id] or 0) > 0 and levelOf(id) <= lvl then
        local e = edge[id]
        if key.kind ~= "weapon" or e == nil or (e == "b") == (holding() == true) and holding() ~= nil then return id end
      end
    end
  end
  -- without that file (or nothing of his in it): the one he has most of from the lists above, as before
  local function pick(key, n)
    local r = rankPick(key, n)
    if r then return r end
    local best = 0
    for id, c in pairs(n) do
      if key.fits(id) and levelOf(id) <= UnitLevel("player") and (best == 0 or c > n[best] or (c == n[best] and id > best)) then best = id end
    end
    return best
  end
  local function set()
    if InCombatLockdown() then return end
    local n = bagCounts()
    for _, key in ipairs(keys) do
      if not key.bound then key.bound = true; SetOverrideBindingClick(key.btn, true, key.bind, key.btn:GetName(), "LeftButton") end
      local id = pick(key, n)
      if id ~= key.item then key.item = id; key.btn:SetAttribute("macrotext", id > 0 and key.macro(id) or "") end
      if key.told ~= key.item then key.told = key.item; tell("{omashu-use} " .. key.kind .. "|" .. key.item) end
    end
  end
  local ev, at = CreateFrame("Frame"), 0
  for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED" }) do ev:RegisterEvent(e) end
  ev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_ENTERING_WORLD" then for _, key in ipairs(keys) do key.told = nil end end
    at = GetTime() + 1
  end)
  -- told again every 3 minutes, as the rest is, for a phone server that started later
  local again = 0
  ev:SetScript("OnUpdate", function()
    local now = GetTime()
    if now - again > 180 then again = now; for _, key in ipairs(keys) do key.told = nil end; if at == 0 then at = now + 1 end end
    if at > 0 and now >= at and not InCombatLockdown() then at = 0; pcall(set) end
  end)
end

-- ---------- Lua errors and test output for Claude, as plain text (2026-11-28) ----------
-- Typing /run into chat tainted the game's UI that day (the controller stopped until /reload), so Claude reads errors
-- and test output this way instead: lines that start with byte 1 ride the strip like chat, and Couch Mode writes them
-- to C:\Omashu\perf\wow-bugs.log and wow-test.log, never to the phone. Each line:
--   \1BUG <n> <k>/<of> <text>    or    \1TEST <n> <k>/<of> <text>
-- <n> numbers each message; a long one is cut into parts (<k> of <of>) that Couch Mode joins back. They trickle out
-- one every 0.3 s and stay short (CHUNK bytes), so a burst never pushes chat off the strip.
-- Errors: !BugGrabber's own "BugGrabber.BugGrabbed" event (EventRegistry, this client's BugGrabber, read on the
-- laptop 2026-11-28): "x<count> <message> >> <first stack lines>". The same error again within 30 s isn't resent.
-- Test output: whatever is added to the private chat tab "Oma testing", hooked with hooksecurefunc (never replaced).
-- Only our own frames: nothing of Blizzard's is written.
local CHUNK, dq, dqAt, dSerial, dSent = 140, {}, 0, 0, {}
local function plain(s)   -- colour codes and links out, one line
  s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
  return (s:gsub("[\r\n]+", " "):gsub("%z", ""):gsub("\1", ""))
end
local function sendDebug(kind, text)
  dSerial = (dSerial % 9999) + 1
  local parts, n = {}, CHUNK - #kind - 14
  for i = 1, #text, n do parts[#parts + 1] = text:sub(i, i + n - 1) end
  if #parts == 0 then parts[1] = "" end
  for k, p in ipairs(parts) do dq[#dq + 1] = "\1" .. kind .. " " .. dSerial .. " " .. k .. "/" .. #parts .. " " .. p end
  while #dq > 80 do table.remove(dq, 1) end   -- a flood keeps the newest
end
local function shortPath(s) return (s:gsub("Interface[/\\]AddOns[/\\]", ""):gsub('%[string "@?(.-)"%]', "%1")) end
local function sendBug(err)
  if type(err) ~= "table" or locked(err.message) then return end
  local id = tostring(err)
  if dSent[id] and GetTime() - dSent[id] < 30 then return end
  dSent[id] = GetTime()
  local text = "x" .. tostring(err.counter or 1) .. " " .. shortPath(plain(err.message)):sub(1, 300)
  if type(err.stack) == "string" and not locked(err.stack) then
    local lines = 0
    for l in err.stack:gmatch("[^\n]+") do
      l = shortPath(plain(l)):gsub("^%s+", "")
      if l ~= "" and not l:find("BugGrabber", 1, true) then text = text .. " >> " .. l:sub(1, 120); lines = lines + 1 end
      if lines >= 4 then break end
    end
  end
  sendDebug("BUG", text:sub(1, 700))
end
local function onBug(_, tableId)
  local BG = rawget(_G, "BugGrabber")
  if not (BG and BG.GetErrorByID) then return end
  local ok, err = pcall(BG.GetErrorByID, BG, tableId)
  if ok then pcall(sendBug, err) end
end
if EventRegistry and EventRegistry.RegisterCallback then EventRegistry:RegisterCallback("BugGrabber.BugGrabbed", onBug, dq) end

local TESTTAB, hooked = "Oma testing", {}
local function onTest(frame, text)
  if locked(text) or type(text) ~= "string" then return end
  local id = frame.GetID and frame:GetID()
  if not (id and GetChatWindowInfo and GetChatWindowInfo(id) == TESTTAB) then return end   -- the tab was renamed
  pcall(sendDebug, "TEST", plain(text):sub(1, 1000))
end
local function hookTestTab()
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local frame = _G["ChatFrame" .. i]
    if frame and not hooked[frame] and GetChatWindowInfo(i) == TESTTAB then hooked[frame] = true; hooksecurefunc(frame, "AddMessage", onTest) end
  end
end
local dbg = CreateFrame("Frame")
dbg:RegisterEvent("PLAYER_ENTERING_WORLD"); dbg:RegisterEvent("UPDATE_CHAT_WINDOWS")
dbg:SetScript("OnEvent", function(_, e)
  pcall(hookTestTab)
  if e == "PLAYER_ENTERING_WORLD" and not dbg.caught then   -- errors from before OmaChat loaded, this session
    dbg.caught = true
    local BG = rawget(_G, "BugGrabber")
    local ok, db = pcall(function() return BG and BG.GetDB and BG:GetDB() end)
    local session = BG and BG.GetSessionId and BG:GetSessionId()
    if ok and type(db) == "table" then for _, err in ipairs(db) do if err.session == session then pcall(sendBug, err) end end end
  end
end)
dbg:SetScript("OnUpdate", function()
  local now = GetTime()
  if #dq > 0 and now - dqAt >= 0.3 then dqAt = now; push(table.remove(dq, 1)) end
end)
local function bugTest()
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    if GetChatWindowInfo(i) == TESTTAB then _G["ChatFrame" .. i]:AddMessage("OmaChat: bugtest, a deliberate error follows") end
  end
  C_Timer.After(0, function() error("OmaChat bugtest: deliberate test error, ignore it") end)
end

-- ---------- Belt doctor and sound check (Bowgull 2026-12-15: "the campfire needs to work", "drive the sound fix") ----------
-- Couch Mode blocks /run and /console, so these are narrow commands of our own, and everything goes to wow-test.log:
--   /omachat sound       the game's sound switches, volumes and output devices
--   /omachat sound fix   sound and effects switched on, then the game's sound restarted (volumes are left alone)
--   /omachat auras       every buff and debuff on him: name, spell id, time left
--   /omachat why <id>    an item's spell, cooldown, "usable" and tooltip lines (red ones marked)
-- And for 3 s after any belt key, the game's red (or yellow) message is written down with the item it came from.
local function doc(t) sendDebug("TEST", "doc " .. t) end
local function whyItem(id)
  local spellName, spellID = (C_Item and C_Item.GetItemSpell or GetItemSpell)(id)
  local s, d, en = C_Container.GetItemCooldown(id)
  local use, mana = (C_Item and C_Item.IsUsableItem or IsUsableItem)(id)
  local cnt = (C_Item and C_Item.GetItemCount or GetItemCount)(id)
  doc("item " .. id .. " spell " .. tostring(spellName) .. "/" .. tostring(spellID) .. " cd " .. tostring(s) .. "+" .. tostring(d) ..
    " on " .. tostring(en) .. " usable " .. tostring(use) .. "/nomana " .. tostring(mana) .. " have " .. tostring(cnt) .. " now " .. string.format("%.1f", GetTime()))
  if spellID and C_Spell and C_Spell.GetSpellCooldown then
    local c = C_Spell.GetSpellCooldown(spellID)
    if c then doc("spell " .. spellID .. " cd " .. tostring(c.startTime) .. "+" .. tostring(c.duration)) end
  end
  if C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local tip = C_TooltipInfo.GetItemByID(id)
    for i, l in ipairs(tip and tip.lines or {}) do
      local c = l.leftColor
      local red = c and c.r and c.r > 0.9 and c.g < 0.3 and c.b < 0.3
      if l.leftText and not locked(l.leftText) then doc("tip " .. i .. (red and " RED " or " ") .. plain(l.leftText)) end
    end
  end
end
local function auraReport()
  local function v(x) if locked(x) then return "?" end; return x end   -- some fields are hidden from add-ons
  for _, f in ipairs({ "HELPFUL", "HARMFUL" }) do
    local n = 0
    for i = 1, 40 do
      local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, f)
      if ok and not a then break end
      n = n + 1
      if not ok then doc("aura " .. f:sub(1, 4) .. " " .. i .. " unreadable: " .. plain(tostring(a)):sub(1, 90))
      else
        local ok2, err = pcall(function()
          local e = v(a.expirationTime)
          local left = (type(e) == "number" and e > 0) and string.format("%.0fs", e - GetTime()) or (e == "?" and "hidden" or "no end")
          doc("aura " .. f:sub(1, 4) .. " " .. i .. " " .. tostring(v(a.name)) .. " #" .. tostring(v(a.spellId)) .. " " .. left)
        end)
        if not ok2 then doc("aura " .. f:sub(1, 4) .. " " .. i .. " error: " .. plain(tostring(err)):sub(1, 90)) end
      end
    end
    doc("aura " .. f .. " count " .. n)
  end
end
local SOUND_CVARS = { "Sound_EnableAllSound", "Sound_EnableSFX", "Sound_EnableAmbience", "Sound_EnableDialog", "Sound_EnableMusic",
  "Sound_MasterVolume", "Sound_SFXVolume", "Sound_AmbienceVolume", "Sound_DialogVolume", "Sound_EnableSoundWhenGameIsInBG",
  "Sound_OutputDriverIndex", "Sound_OutputDriverName" }
local function soundReport()
  local t = {}
  for _, c in ipairs(SOUND_CVARS) do t[#t + 1] = c:gsub("^Sound_", "") .. "=" .. tostring(GetCVar(c)) end
  doc("sound " .. table.concat(t, " "))
  local n = Sound_GameSystem_GetNumOutputDrivers and Sound_GameSystem_GetNumOutputDrivers() or -1
  local d = {}
  for i = 0, n - 1 do d[#d + 1] = i .. ":" .. tostring(Sound_GameSystem_GetOutputDriverNameByIndex(i)) end
  doc("drivers " .. n .. " " .. table.concat(d, " | "))
end
local function soundFix()
  SetCVar("Sound_EnableAllSound", "1"); SetCVar("Sound_EnableSFX", "1")
  local n = Sound_GameSystem_GetNumOutputDrivers and Sound_GameSystem_GetNumOutputDrivers() or 0
  if (tonumber(GetCVar("Sound_OutputDriverIndex")) or 0) >= n then SetCVar("Sound_OutputDriverIndex", "0") end   -- a device that's gone
  if Sound_GameSystem_RestartSoundSystem then Sound_GameSystem_RestartSoundSystem() end
  doc("sound fix: switched on and restarted")
  C_Timer.After(2, function() pcall(soundReport) end)
end
-- WoW opens its sound once. Started while the TV's sound wasn't there (TV off, other input), it only sees "NoSound
-- Driver" and stays silent for the whole session (2026-12-15). So every 30 s, out of a fight: no real device on the
-- list means the sound is restarted, which picks the TV up again once it's back. Silent and free when nothing's wrong.
do
  local t = CreateFrame("Frame"); local next = 0
  t:SetScript("OnUpdate", function()
    local now = GetTime(); if now < next then return end; next = now + 30
    if InCombatLockdown() or not (Sound_GameSystem_GetNumOutputDrivers and Sound_GameSystem_RestartSoundSystem) then return end
    local n, real = Sound_GameSystem_GetNumOutputDrivers() or 0, false
    for i = 0, n - 1 do
      local d = Sound_GameSystem_GetOutputDriverNameByIndex(i)
      if d and not locked(d) and d ~= "System Default" and not d:find("NoSound", 1, true) then real = true end
    end
    if not real and GetCVar("Sound_EnableAllSound") == "1" then Sound_GameSystem_RestartSoundSystem(); doc("sound: no device, restarted") end
  end)
end
do
  local win, kind = 0, nil
  local e = CreateFrame("Frame")
  e:RegisterEvent("UI_ERROR_MESSAGE"); e:RegisterEvent("UI_INFO_MESSAGE")
  e:SetScript("OnEvent", function(_, ev, a, b)
    if GetTime() > win then return end
    local msg = type(b) == "string" and b or a
    if locked(msg) or locked(a) then return end
    doc("belt " .. tostring(kind) .. " " .. (ev == "UI_ERROR_MESSAGE" and "error" or "info") .. ": " .. plain(tostring(msg)) .. " (" .. tostring(a) .. ")")
  end)
  for _, k in ipairs({ "Food", "Elixir", "Weapon", "Sleep", "Fire", "Candle", "Chair" }) do
    local btn = _G["OmashuUse" .. k]
    if btn then btn:HookScript("PostClick", function()
      win, kind = GetTime() + 3, k:lower()
      if k == "Fire" then C_Timer.After(0.6, function() pcall(whyItem, 279981) end) end
    end) end
  end
end

-- ---------- /omachat ramp: a 15 s colour test for a thinner strip (2026-11-11) ----------
-- Three 1-pixel rows at the bottom-left edge, each 256 pixels long: row 1 red 0..255, row 2 green, row 3 blue, one
-- level per pixel. A screen capture then shows whether every level arrives exactly (needed for 8 bits per channel).
local ramp
SLASH_OMACHAT1 = "/omachat"
SlashCmdList.OMACHAT = function(m)
  local a = (m or ""):lower()
  if a == "bugtest" then return bugTest() end
  if a == "sound" then return pcall(soundReport) end
  if a == "sound fix" then return pcall(soundFix) end
  if a == "auras" then return pcall(auraReport) end
  if a:match("^why %d+$") then return pcall(whyItem, tonumber(a:match("%d+"))) end
  if (m or ""):lower() ~= "ramp" then print("|cffb48cffOmaChat:|r /omachat ramp  shows a 15 s colour test at the bottom-left"); return end
  if not ramp then
    ramp = CreateFrame("Frame", nil, UIParent); ramp:SetFrameStrata("TOOLTIP"); ramp:SetFrameLevel(10001)
    ramp:SetIgnoreParentScale(true); ramp:SetScale(1); ramp.t = {}
  end
  local _, ph = GetPhysicalScreenSize()
  local px = 768 / ph / ramp:GetEffectiveScale()
  ramp:ClearAllPoints(); ramp:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0); ramp:SetSize(256 * px, 3 * px)
  local k = 0
  for row = 1, 3 do
    for v = 0, 255 do
      k = k + 1
      local t = ramp.t[k] or ramp:CreateTexture(nil, "OVERLAY"); ramp.t[k] = t
      if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
      t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", ramp, "BOTTOMLEFT", v * px, (3 - row) * px); t:SetSize(px, px)
      local c = v / 255
      t:SetColorTexture(row == 1 and c or 0, row == 2 and c or 0, row == 3 and c or 0, 1); t:Show()
    end
  end
  strip:Hide(); ramp:Show()
  print("|cffb48cffOmaChat:|r colour test on for 15 s (the chat strip is paused)")
  C_Timer.After(15, function() ramp:Hide(); strip:Show() end)
end

-- ---------- The chat window's place (sheet omashu/wow/60, option 1, approved 2026-11-29) ----------
-- Chat sits in the bottom-left as one column with Polestar's guide window: the same left and right edges (x 51 and
-- 457 on the 1920 x 1080 TV) and 18 px off the bottom, which keeps it clear of the pixel strip above (the strip is the
-- bottom pixel row, about 105 px wide, and always draws on top). Measured on the TV, not guessed: the edit box's
-- border is what the eye reads as the chat's edge, so that is what's placed. Numbers are TV pixels, scaled for any
-- other screen height. Edit Mode puts the chat back where it keeps it on every load, so this runs after it.
local CHAT_L, CHAT_R, CHAT_B, TV_H = 51, 457, 18, 1080
local function placeChat()
  local f, eb = ChatFrame1, ChatFrame1EditBox
  if not (f and eb and f:GetLeft() and eb:GetLeft()) then return end
  local _, ph = GetPhysicalScreenSize()
  local k = ph / TV_H                                     -- TV pixels to this screen's pixels
  local function px(v, fr) return v * fr:GetEffectiveScale() * ph / 768 end     -- frame units to screen pixels
  local function un(p, fr) return p * 768 / ph / fr:GetEffectiveScale() end     -- screen pixels to frame units
  local wantW = (CHAT_R - CHAT_L) * k
  f:SetWidth(f:GetWidth() + un(wantW - px(eb:GetWidth(), eb), f))   -- the edit box spans the chat's width
  local dx = CHAT_L * k - px(eb:GetLeft(), eb)
  local dy = CHAT_B * k - px(eb:GetBottom(), eb)
  local l, b = f:GetLeft(), f:GetBottom()
  f:ClearAllPoints()
  f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l + un(dx, f), b + un(dy, f))
end
local cp = CreateFrame("Frame")
cp:RegisterEvent("PLAYER_ENTERING_WORLD"); cp:RegisterEvent("DISPLAY_SIZE_CHANGED"); cp:RegisterEvent("UI_SCALE_CHANGED")
pcall(cp.RegisterEvent, cp, "EDIT_MODE_LAYOUTS_UPDATED")
cp:SetScript("OnEvent", function()   -- twice: the second pass settles anything the first moved
  C_Timer.After(0.5, function() pcall(placeChat) end); C_Timer.After(1.5, function() pcall(placeChat) end)
end)

