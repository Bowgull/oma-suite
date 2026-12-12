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
  return 16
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
  if type(text) ~= "string" then return false end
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
--   {omashu-bags} <list> <i>/<n> bag.slot.id.count,...      {omashu-skills} and {omashu-talents} <list> <i>/<n> Name=rank;...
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
local ORDER = { "talents", "me", "skills", "bags" }
local WHEN = {
  PLAYER_ENTERING_WORLD = ORDER, PLAYER_LEVEL_UP = ORDER, TRAIT_CONFIG_UPDATED = { "talents" }, SKILL_LINES_CHANGED = { "skills" },
  BAG_UPDATE_DELAYED = { "bags" }, PLAYER_MONEY = { "me" }, PLAYER_XP_UPDATE = { "me" }, PLAYER_UPDATE_RESTING = { "me" },
  ZONE_CHANGED = { "me" }, ZONE_CHANGED_INDOORS = { "me" }, ZONE_CHANGED_NEW_AREA = { "me" },
}
local lv = CreateFrame("Frame")
for e in pairs(WHEN) do pcall(lv.RegisterEvent, lv, e) end
lv:SetScript("OnEvent", function(_, e)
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
  if #live.queue > 0 and #queue == 0 and now - trickleAt >= 0.5 then trickleAt = now; push(stamp() .. table.remove(live.queue, 1).text) end
end)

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

-- ---------- /omachat ramp: a 15 s colour test for a thinner strip (2026-11-11) ----------
-- Three 1-pixel rows at the bottom-left edge, each 256 pixels long: row 1 red 0..255, row 2 green, row 3 blue, one
-- level per pixel. A screen capture then shows whether every level arrives exactly (needed for 8 bits per channel).
local ramp
SLASH_OMACHAT1 = "/omachat"
SlashCmdList.OMACHAT = function(m)
  if (m or ""):lower() == "bugtest" then return bugTest() end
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
