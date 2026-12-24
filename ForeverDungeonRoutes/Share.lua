local _, DR = ...
local L = DR.L

-- Sharing routes with the group or the guild in game, in the spirit of MDT. Own routes travel as
-- their export text, cut into addon messages of at most 255 characters; for a standard route a
-- short hint is enough, every player with the addon has it. Nothing is taken over without asking.
-- The boss order can also go to the group chat as plain text, for players without the addon.
--
-- Messages (fields separated by tabs):
--   S <key> <routeId>                     use this standard route
--   R <transfer> <parts> <key> <name>     an own route follows in <parts> pieces
--   C <transfer> <index> <piece>          one piece of the export text

local PREFIX = "FDRoutes"
local PIECE = 240            -- characters of export text per message (with the header under 255)
local MAX_PARTS = 300        -- 72 000 characters, far above the largest route
local TRANSFER_TIMEOUT = 120 -- seconds without a new piece before a transfer is dropped
local SEND_INTERVAL = 0.2
local RETRY_THROTTLE = 1
local RETRY_LOCKDOWN = 2
local MOST_OFFERS = 5        -- so many wait while the dialog asks about another one
local OURS = { PARTY = true, RAID = true, INSTANCE_CHAT = true, GUILD = true } -- a whisper or a channel can come from anybody

-- Enum.SendAddonMessageResult in the Forever client (ChatConstantsDocumentation)
local RESULT = Enum and Enum.SendAddonMessageResult or {}
local SUCCESS = RESULT.Success or 0
local THROTTLE = { [RESULT.AddonMessageThrottle or 3] = true, [RESULT.ChannelThrottle or 8] = true }
local LOCKDOWN = RESULT.AddOnMessageLockdown or 11

local Share = {}
DR.Share = Share

local queue = {}
local sending = false
local resting = {} -- [prefix] = true while the game takes no message of it; it counts them for each prefix apart
local idle = false -- everything that waits belongs to a part of the addon that rests
local turns, turn = {}, 0 -- [prefix] = when its last message went out, counted in messages
local transfers = {} -- [sender .. transfer] = { sender, key, name, parts, pieces, got, time }
local offers = {}    -- offers waiting for the dialog

-- The group channel to use, or nil when not in a group.
function Share:Channel()
	if LE_PARTY_CATEGORY_INSTANCE and DR.Safe(IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) then
		return "INSTANCE_CHAT"
	end
	if DR.Safe(IsInRaid()) then return "RAID" end
	if DR.Safe(IsInGroup()) then return "PARTY" end
	return nil
end

function Share:InGuild()
	return IsInGuild ~= nil and DR.Safe(IsInGuild()) == true
end

local function inLockdown()
	return C_ChatInfo.InChatMessagingLockdown ~= nil and DR.Safe(C_ChatInfo.InChatMessagingLockdown()) == true
end

local function pump()
	if not queue[1] then
		sending = false
		return
	end
	if inLockdown() then
		C_Timer.After(RETRY_LOCKDOWN, pump)
		return
	end
	-- the parts of the addon take turns, each with its first message (since 1.8.0): the many of one do not hold up the others
	local at
	for i, item in ipairs(queue) do
		local prefix = item.prefix or PREFIX
		if not resting[prefix] and (not at or (turns[prefix] or 0) < (turns[queue[at].prefix or PREFIX] or 0)) then at = i end
	end
	idle = at == nil
	if idle then return end -- goes on with the first that has rested enough
	local item = queue[at]
	local prefix, text = item.prefix or PREFIX, item.text
	turn = turn + 1
	turns[prefix] = turn
	if type(text) == "function" then text = text() end -- made in the moment it goes out (Board.lua)
	if not text then
		table.remove(queue, at)
		pump()
		return
	end
	local result = DR.Safe(C_ChatInfo.SendAddonMessage(prefix, text, item.channel, item.target))
	if result == SUCCESS or result == true then
		table.remove(queue, at)
		if item.done then
			DR:Print(item.done)
		end
		C_Timer.After(SEND_INTERVAL, pump)
	elseif result == LOCKDOWN then
		C_Timer.After(RETRY_LOCKDOWN, pump)
	elseif THROTTLE[result] then
		resting[prefix] = true
		C_Timer.After(RETRY_THROTTLE, function()
			resting[prefix] = nil
			if idle then
				idle = false
				pump()
			end
		end)
		C_Timer.After(0.05, pump)
	elseif item.quiet then
		-- the route list talks in the background: a whisper to someone gone offline only drops its messages
		local target = item.target
		for i = #queue, 1, -1 do
			if queue[i].quiet and queue[i].target == target then table.remove(queue, i) end
		end
		C_Timer.After(SEND_INTERVAL, pump)
	else
		queue = {}
		sending = false
		DR:Print(L["Sending failed."])
	end
end

local function enqueue(channel, texts, done, prefix, target, latestKey)
	for i, text in ipairs(texts) do
		queue[#queue + 1] = { channel = channel, text = text, done = i == #texts and done or nil,
			prefix = prefix, target = target, quiet = prefix ~= nil, latestKey = latestKey }
	end
	if not sending or idle then
		sending, idle = true, false
		pump()
	end
end

-- Addon messages of another part of the addon (the route list) through the same throttled queue;
-- target is the player for "WHISPER". Failures there stay quiet.
function Share:Queue(prefix, channel, texts, target)
	enqueue(channel, texts, nil, prefix, target)
end

-- A live position is obsolete as soon as a newer one exists. Replace the one pending item instead of building a
-- backlog behind the route and room messages. Items already sent cannot arrive twice through this queue. The text can
-- also be a function that makes it when the message goes out (since 1.8.0).
function Share:Latest(prefix, channel, text, key)
	for _, item in ipairs(queue) do
		if item.prefix == prefix and item.latestKey == key then
			item.text, item.channel, item.target = text, channel, nil
			return
		end
	end
	enqueue(channel, { text }, nil, prefix, nil, key)
end

-- How many messages of a part of the addon still wait here.
function Share:Pending(prefix)
	local n = 0
	for _, item in ipairs(queue) do
		if item.prefix == prefix then n = n + 1 end
	end
	return n
end

function Share:CancelLatest(prefix, key)
	for i = #queue, 1, -1 do
		local item = queue[i]
		if item.prefix == prefix and item.latestKey == key then table.remove(queue, i) end
	end
end

-- Sends a route to the group, or to the guild with channel "GUILD". Returns true when sending started.
function Share:SendRoute(key, route, channel)
	if not key or not route then return false end
	local sent = L["Route sent to your group."]
	if channel == "GUILD" then
		if not self:InGuild() then
			DR:Print(L["You are not in a guild."])
			return false
		end
		sent = L["Route sent to your guild."]
	else
		channel = self:Channel()
		if not channel then
			DR:Print(L["You are not in a group."])
			return false
		end
	end
	if C_ChatInfo.AreOutgoingAddonChatMessagesRestricted and DR.Safe(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted()) then
		DR:Print(L["Sending failed."])
		return false
	end
	if inLockdown() then
		DR:Print(L["Sending has to wait until the fight is over."])
	end
	if DR:IsBuiltIn(route) then
		enqueue(channel, { table.concat({ "S", key, route.id }, "\t") }, sent)
		return true
	end
	local text = DR:ExportRoute(key, route)
	local parts = math.ceil(#text / PIECE)
	local transfer = string.format("%04x", math.random(0, 65535))
	local name = DR:GetRouteName(route):gsub("[\t|]", " "):sub(1, 60)
	local texts = { table.concat({ "R", transfer, tostring(parts), key, name }, "\t") }
	for i = 1, parts do
		texts[#texts + 1] = table.concat({ "C", transfer, tostring(i), text:sub((i - 1) * PIECE + 1, i * PIECE) }, "\t")
	end
	DR:Print(L["Sending the route (%d parts)."], parts)
	enqueue(channel, texts, sent)
	return true
end

-- The stops of a route as chat lines of at most 255 characters: "Dungeon: 1 Boss, R Rare, + Optional".
function Share:OrderLines(key, route)
	local labels = DR:GetStopLabels(route)
	local head = DR:GetKeyName(key) .. ": "
	local lines, line = {}, head
	for i, stop in ipairs(route.stops) do
		local piece = labels[i] .. " " .. DR:GetStopName(stop):gsub("|", "")
		if line ~= head and #line + 2 + #piece > 250 then
			lines[#lines + 1] = line
			line = piece
		else
			line = line .. (line ~= head and ", " or "") .. piece
		end
	end
	lines[#lines + 1] = line
	return lines
end

-- Posts the boss order in the group chat; outside a group only the player sees it.
function Share:PostOrder(key, route)
	if not key or not route then return false end
	return self:PostLines(self:OrderLines(key, route))
end

-- Lines into the chat of the group (also the tactics of a boss guide, GuidePage.lua).
function Share:PostLines(lines)
	local channel = self:Channel()
	if not channel then
		DR:Print(L["Not in a group, only you see this:"])
		for _, line in ipairs(lines) do
			DR:Print(line)
		end
		return false
	end
	if inLockdown() then
		DR:Print(L["Not possible during a boss fight."])
		return false
	end
	for _, line in ipairs(lines) do
		C_ChatInfo.SendChatMessage(line, channel)
	end
	return true
end

function Share:IsSending()
	return sending
end

-- Receiving -------------------------------------------------------------------------------------

local function senderName(sender)
	if Ambiguate then
		return Ambiguate(sender, "none")
	end
	return (sender:gsub("%-.*$", ""))
end

local function isMe(sender)
	local me = DR.Safe(UnitName("player"))
	return type(me) == "string" and type(sender) == "string" and senderName(sender) == me
end
Share.SenderName, Share.IsMe = senderName, isMe

local function showNextOffer()
	if DR.Dialog.IsShown() then return end
	local offer = table.remove(offers, 1)
	if not offer then return end
	DR.Dialog.Confirm(offer.title, offer.text, offer.accept, offer.acceptText)
end

-- The same question twice is one, about the newest route.
local function offer(o)
	for i = #offers, 1, -1 do
		if offers[i].text == o.text then table.remove(offers, i) end
	end
	if DR.Dialog.GetText() == o.text then
		DR.Dialog.Confirm(o.title, o.text, o.accept, o.acceptText)
		return
	end
	table.insert(offers, o)
	if #offers > MOST_OFFERS then table.remove(offers, 1) end
	showNextOffer()
end

local function openOn(key, route)
	DR.Window:Open(key, DR:GetRouteStartFloor(route))
end

local function receivedStandard(sender, key, routeId)
	local route = DR:GetRoute(key, routeId)
	if not route or not DR:IsBuiltIn(route) then return end
	offer({
		title = L["Route received"],
		text = L["%s recommends the standard route \"%s\" for %s. Use it?"]:format(senderName(sender),
			DR:GetRouteName(route), DR:GetKeyName(key)),
		acceptText = L["Use"],
		accept = function()
			DR:SetActiveRoute(key, routeId)
			openOn(key, route)
		end,
	})
end

-- An own route of the same dungeon with the same content as this one, read from text: taking it over again would only make
-- a twin. The text itself may look different (The Barrow Deeps from before 1.7.4, on one level).
local function sameRoute(key, text, imported)
	local again = DR:ExportRoute(key, imported)
	for _, route in ipairs(DR:GetRoutes(key)) do
		local own = not DR:IsBuiltIn(route) and DR:ExportRoute(key, route)
		if own and (own == text or own == again) then
			return route
		end
	end
	return nil
end
Share.SameRoute = sameRoute

local function receivedRoute(sender, t)
	local text = table.concat(t.pieces)
	local key, route = DR:ImportRoute(text)
	if not key or key ~= t.key then
		DR:Print(L["%s sent a route that could not be read."], senderName(sender))
		return
	end
	offer({
		title = L["Route received"],
		text = L["%s sends you the route \"%s\" for %s. Take it over?"]:format(senderName(sender),
			DR:GetRouteName(route), DR:GetKeyName(key)),
		acceptText = L["Take over"],
		accept = function()
			local existing = sameRoute(key, text, route)
			if existing then
				DR:SetActiveRoute(key, existing.id)
				DR:Print(L["You already have this route; it is now active."])
				openOn(key, existing)
				return
			end
			DR:AddImportedRoute(key, route)
			DR:Print(L["Route from %s taken over: %s"], senderName(sender), DR:GetRouteName(route))
			openOn(key, route)
		end,
	})
end

local function dropOld(now)
	for id, t in pairs(transfers) do
		if now - t.time > TRANSFER_TIMEOUT then
			transfers[id] = nil
		end
	end
end

function Share:OnMessage(prefix, text, channel, sender)
	prefix, text, sender = DR.Safe(prefix), DR.Safe(text), DR.Safe(sender)
	if prefix ~= PREFIX or type(text) ~= "string" or type(sender) ~= "string" or isMe(sender) then
		return
	end
	if not OURS[DR.Safe(channel) or ""] then return end
	local f = {}
	for field in (text .. "\t"):gmatch("([^\t]*)\t") do
		f[#f + 1] = field
	end
	local now = time()
	dropOld(now)
	if f[1] == "S" and DR:GetDungeon(f[2]) then
		receivedStandard(sender, f[2], f[3])
	elseif f[1] == "R" then
		local parts = tonumber(f[3])
		if not parts or parts < 1 or parts > MAX_PARTS or not DR:GetDungeon(f[4]) then return end
		-- one transfer per sender at a time; a new one replaces an unfinished one
		for id, t in pairs(transfers) do
			if t.sender == sender then transfers[id] = nil end
		end
		transfers[sender .. f[2]] = { sender = sender, key = f[4], parts = parts, pieces = {}, got = 0, time = now }
	elseif f[1] == "C" then
		local t = transfers[sender .. (f[2] or "")]
		local index = tonumber(f[3])
		if not t or not index or index < 1 or index > t.parts or index ~= math.floor(index) or t.pieces[index] then return end
		t.pieces[index] = f[4] or ""
		t.got = t.got + 1
		t.time = now
		if t.got == t.parts then
			transfers[sender .. f[2]] = nil
			receivedRoute(sender, t)
		end
	end
end

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
	Share:OnMessage(prefix, text, channel, sender)
end)
DR.Dialog.onHidden = function()
	C_Timer.After(0, showNextOffer)
end
