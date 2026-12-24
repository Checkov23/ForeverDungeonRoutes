local _, DR = ...
local L = DR.L
local Guide, Replay, Page, Share, Group = DR.Guide, DR.Replay, DR.GuidePage, DR.Share, DR.Group

-- What the raid leader draws on the plan of a boss guide, and how the raid sees it (since 1.8.0). This file knows what is
-- drawn and tells the others; BoardTools.lua shows it and has the tools.
--
-- A board belongs to one film: the guide of a boss ("bandalar#0") or one of its replays. On it are strokes, arrows, circles
-- and words, each in one step of the film, and up to eight raid marks for the whole fight. The own boards are saved, so a
-- leader can prepare them at home; those of a replay go when an update brings other replays.
--
-- Whoever explains a boss to the group holds a talk: the leader or an assistant opens "Draw", and who joins sees the same film
-- at the same moment with everything drawn on it. All who may draw can draw on the board of the talk. Addon messages to the
-- group (prefix FDRBoard), fields separated by tabs; during boss fights the game holds them back until the fight is over:
--   S <talk> <board> <step> <hundredths> <p|s><speed> <sum>
--                                    the film plays or stands there, so long after the start of the step. sum: what is on the
--                                    board, to compare; empty while some of it still waits to be told
--   E <talk>                         the talk is over
--   I <talk> <board> <item> [<item> ...]
--                                    put these on the board
--   D <talk> <board> <number>[<number>...]
--                                    take these away
--   N <talk> <board> <mark> [<mark> ...]
--                                    a raid mark (1 to 8) is there now, without a place it is gone
--   C <talk> <board> <step>          take away everything of this step, without a step everything and the marks
--   K <talk> <board> <part> <parts> <number>[<number>...]
--                                    these are on the board and nothing else; the items follow
--   M <talk> <board> <marks>         and these are all the raid marks
--   P <talk> <board> <place><colour> look here
--   Q <talk> <board>                 my board looks different, please send it again
--   V <talk> <1|0>                   I look on, I no longer do
-- Of two talks the newer one counts: a talk's number begins with how many there have been (two characters), then three by chance.
-- The one further on wins, for everybody, in whatever order the messages come: after a boss fight they all come at once. Only of
-- the same player the later one counts: after /reload they count from the start. A talk belongs to whoever began it: nobody else
-- can go on with its number or end it.
-- An item is never changed once it is drawn: its number (four characters), the step (two), what it is (p stroke, a arrow,
-- c circle, t words), its colour, then its places, four characters each, and for words the text; 200 characters at most. Two
-- versions of the addon may know different films: steps have names here, no numbers (stepCode), and an item of a kind this
-- version does not know stays on the board unseen, so that both still count the same.

local Board = {}
DR.Board = Board

-- yellow, red, blue, green, white; red, blue and green mean on the plan of a guide what they mean here
Board.COLORS = { { 1, 0.86, 0.24 }, { 1, 0.3, 0.24 }, { 0.33, 0.72, 1 }, { 0.4, 0.95, 0.42 }, { 1, 1, 1 } }
Board.MOST_POINTS = 48 -- of a stroke, so that it fits into one message
Board.TEXT_LETTERS = 40

local PREFIX = "FDRBoard"
local LIMIT = 250          -- characters of a message, the game takes 255
local MOST_LETTERS = 200   -- characters of an item: a stroke with MOST_POINTS places
local MOST_ITEMS = 100     -- on one board
local MOST_UNDO = 60
local STATE_GAP = 5        -- seconds between two states while nothing happens
local TALK_FRESH = 17      -- so long after the last state a talk counts as over
local ASK_GAP, ASK_MOST = 8, 60 -- between two requests for a board, longer each time it did not help
local ANSWERS = 3          -- so often the same player gets the same board again
local LATENCY = 0.15       -- about how long a message travels

local floor, min, max = math.floor, math.min, math.max
local clamp = DR.Clamp

local own, shared = {}, {} -- [board's id] = board; shared: as somebody else drew it, for this session
local live                 -- the own talk: { session, at, told = { [id] = true }, watchers = { [player] = true }, id, step, since,
                           -- playing, speed, before = the talk it takes the place of, heard = its state went out,
                           -- ending = it is over, but not everything is told yet }
local talk                 -- somebody else's: { from, session, id, step, since, at, seen, playing, speed, sum, follow }
local talks = 0            -- how many there have been, as far as this player has heard
local over = {}            -- [session] = true: talks that ended or that another one replaced
local silent               -- the last talk where it broke off, in a boss fight mostly: { from, session, follow }; follow: the player
                           -- looked on and has left the film alone since
local outbox = {}          -- what is new and still has to be told: { kind, session, id, text, item }
local leaving = setmetatable({}, { __mode = "k" }) -- [item] = true: next in the queue of messages (Share.lua), not out yet
local again = {}           -- whole boards that still have to be told: { id, items, board = as it was when the talk ended }
local ranks = {}           -- [sender] = may draw, as the game said last
local mayDraw = false
local stateDue             -- when the own state goes out
local applying = false     -- the film moves because the talk does, not by the player's hand
local wake                 -- makes the clock below run

-- Numbers and places as text -------------------------------------------------------------------------------------------

local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+-"
local VALUE = {}
for i = 1, 64 do VALUE[DIGITS:byte(i)] = i - 1 end

local function code(v, n)
	local text = ""
	for _ = 1, n do
		local d = v % 64
		text = DIGITS:sub(d + 1, d + 1) .. text
		v = (v - d) / 64
	end
	return text
end

local function value(text, from, n)
	local v = 0
	for i = from, from + n - 1 do
		local byte = text:byte(i)
		local d = byte and VALUE[byte]
		if not d then return nil end
		v = v * 64 + d
	end
	return v
end

-- Whether a number comes after another one. They go round: there is none after which nobody could begin a newer talk.
local function newer(a, b, all)
	return a ~= b and (a - b) % all < all / 2
end

local function hash(text)
	local h = 7
	for i = 1, #text do h = (h * 31 + text:byte(i)) % 262139 end
	return h
end

-- What drawings and messages call a step of a film, two characters: for a guide out of its name, for a replay the second it
-- begins at (the next one where that is taken). So a drawing finds its step again in another version of the addon, where there
-- may be one more before it.
local function stepCode(g, i)
	if not g.codes then
		g.codes = {}
		local last = -1
		for k, step in ipairs(g.steps) do
			last = g.replay and max(floor(step[2] + 0.5), last + 1) or hash(step[1]) % 4096
			g.codes[k] = code(last, 2)
		end
	end
	return g.codes[i]
end

-- A place in yards from the middle of the arena, to a sixteenth of a yard.
local function place(x, y)
	return code(clamp(floor((x + 128) * 16 + 0.5), 0, 4095), 2) .. code(clamp(floor((y + 128) * 16 + 0.5), 0, 4095), 2)
end

local function placeOf(text, from)
	local x, y = value(text, from, 2), value(text, from + 2, 2)
	if not x or not y then return nil end
	return x / 16 - 128, y / 16 - 128
end

-- Words of a player as they may stand on the plan: no control characters or codes of the game, not too long.
local function words(text)
	text = strtrim((tostring(text or ""):gsub("[%c|]", " ")))
	local letters, bytes = 0, 0
	for letter in text:gmatch("[\1-\127\194-\244][\128-\191]*") do
		letters = letters + 1
		if letters > Board.TEXT_LETTERS then break end
		bytes = bytes + #letter
	end
	return text:sub(1, bytes)
end
Board.Words = words

local PLACES = { p = Board.MOST_POINTS, a = 2, c = 2, t = 1 }

local function write(item)
	local out = { item.id, item.step, item.kind, tostring(item.color) }
	for i = 1, min(#item.x, PLACES[item.kind]) do out[#out + 1] = place(item.x[i], item.y[i]) end
	return table.concat(out) .. (item.text and words(item.text) or "")
end

-- kind "?": something this version of the addon cannot show.
local function read(text)
	if #text > MOST_LETTERS or not value(text, 1, 6) then return nil end
	local kind, color = text:sub(7, 7), tonumber(text:sub(8, 8)) or 0
	local item = { id = text:sub(1, 4), step = text:sub(5, 6), kind = kind, color = color, x = {}, y = {}, code = text }
	local at = 9
	while #item.x < (PLACES[kind] or 0) do
		local x, y = placeOf(text, at)
		if not x then break end
		item.x[#item.x + 1], item.y[#item.y + 1] = x, y
		at = at + 4
	end
	if kind == "t" then item.text = words(text:sub(at)) end
	if not Board.COLORS[color] or #item.x < ((kind == "a" or kind == "c") and 2 or 1) or item.text == "" then item.kind = "?" end
	return item
end

local function writeMarks(marks)
	local out = {}
	for n = 1, 8 do
		if marks[n] then out[#out + 1] = n .. place(marks[n][1], marks[n][2]) end
	end
	return table.concat(out)
end

local function readMarks(text)
	local marks = {}
	for i = 1, #text, 5 do
		local n = tonumber(text:sub(i, i))
		local x, y = placeOf(text, i + 1)
		if n and n >= 1 and n <= 8 and x then marks[n] = { x, y } end
	end
	return marks
end

-- Boards ------------------------------------------------------------------------------------------------------------------

local function filmOf(replay)
	return replay and (replay.code:sub(1, 4) .. replay.fight) or "0"
end

local function idOf(g)
	return g.key .. "#" .. filmOf(g.replay)
end

local function split(id)
	return id:match("^(%l+)#(%w+)$")
end

-- The number of the replay a board belongs to, 0 for the guide; nil where this version of the addon does not have it.
local function numberOf(key, film)
	if film == "0" then return 0 end
	for i, replay in ipairs(Replay:List(key)) do
		if filmOf(replay) == film then return i end
	end
	return nil
end

local function newBoard(id)
	return { id = id, items = {}, marks = {}, undo = {} }
end

local function isEmpty(board)
	return board.items[1] == nil and next(board.marks) == nil
end

-- What a board is called in the saved data.
local function savedAs(id)
	local key, film = split(id)
	return film == "0" and key or id
end

local tidy = false

local function ownBoard(id, g)
	local board = own[id]
	if board then return board end
	if not tidy then -- the drawings on replays that an update took away
		tidy = true
		for name in pairs(DR.db.boards) do
			local key, film = split(name)
			if key and not numberOf(key, film) then DR.db.boards[name] = nil end
		end
	end
	board = newBoard(id)
	own[id] = board
	board.steps = {} -- where something can be seen: nothing else comes on it, neither from the saved data nor from the others
	for i = 1, #g.steps do board.steps[stepCode(g, i)] = true end
	local saved = DR.db.boards[savedAs(id)]
	if type(saved) == "table" then
		for _, text in ipairs(type(saved.items) == "table" and saved.items or {}) do
			local item = type(text) == "string" and read(text)
			if item and board.steps[item.step] then board.items[#board.items + 1] = item end
		end
		board.marks = readMarks(type(saved.marks) == "string" and saved.marks or "")
	end
	return board
end

local function save(board)
	if own[board.id] ~= board then return end
	if isEmpty(board) then
		DR.db.boards[savedAs(board.id)] = nil
		return
	end
	local items = {}
	for i, item in ipairs(board.items) do items[i] = item.code end
	DR.db.boards[savedAs(board.id)] = { items = items, marks = writeMarks(board.marks) }
end

-- Three characters that are the same for two boards with the same things on them, whatever came first.
local function sumOf(board)
	if not board.sum then
		local s = hash(writeMarks(board.marks))
		for _, item in ipairs(board.items) do s = (s + hash(item.code)) % 262144 end
		board.sum = code(s, 3)
	end
	return board.sum
end

local function indexOf(board, id)
	for i, item in ipairs(board.items) do
		if item.id == id then return i end
	end
	return nil
end

local function following(id)
	return talk ~= nil and talk.follow == true and (id == nil or talk.id == id)
end

-- The board on the plan: that of the talk one looks on, else what somebody drew earlier this session, as long as it is not put
-- away, else the own one. Whoever draws alone draws on the own one.
function Board:Shown()
	local g = Page:IsOpen() and Page:Guide()
	if not g then return nil end
	local id = idOf(g)
	local other = shared[id]
	if following(id) then return other end
	if other and not other.away and not isEmpty(other) and not (self:IsLive() or self.editing) then return other end
	return ownBoard(id, g)
end

-- Whoever begins to draw goes on with what is on the plan: a drawing of somebody else becomes the own one where that is empty,
-- else it is put away. Not while its talk goes on, more of it may be on its way.
function Board:Adopt()
	local g = Page:IsOpen() and Page:Guide()
	local other = g and shared[idOf(g)]
	if not other or other.away or isEmpty(other) or (talk and talk.id == other.id) then return end
	local mine = ownBoard(other.id, g)
	if isEmpty(mine) then
		for _, item in ipairs(other.items) do
			if mine.steps[item.step] then mine.items[#mine.items + 1] = item end
		end
		for n, m in pairs(other.marks) do mine.marks[n] = m end
		mine.sum = nil
		save(mine)
	end
	other.away = true
	DR:Fire("BOARD_CHANGED", self:Shown())
end

-- What the items on the board call a step of the film on the page: the one with this number, else the one it is at.
function Board:Step(i)
	return stepCode(Page:Guide(), i or select(2, Page:State()))
end

-- Whether a step of the film on the page has something drawn on it.
function Board:HasStep(i)
	local board = self:Shown()
	if not board or not board.items[1] then return false end
	local step = self:Step(i)
	for _, item in ipairs(board.items) do
		if item.step == step and item.kind ~= "?" then return true end
	end
	return false
end

-- Whose drawing is on the plan, when it is not the own one: the name, and whether that talk goes on.
function Board:Author()
	local board = self:Shown()
	if not board or not board.from or isEmpty(board) then return nil end
	return Share.SenderName(board.from), talk ~= nil and talk.id == board.id
end

-- Puts what somebody else drew away: the own board is back on the plan.
function Board:PutAway()
	local board = self:Shown()
	if board and board.from then
		board.away = true
		DR:Fire("BOARD_CHANGED", self:Shown())
		DR:Fire("BOARD_TALK")
	end
end

-- Telling the others ------------------------------------------------------------------------------------------------------------

local function goesOut(board)
	if live then return not live.ending and own[board.id] == board and live.told[board.id] == true end
	return following() and shared[board.id] == board and board.from == talk.from and Board:MayDraw()
end

-- What still waits of a step that was cleared need not go out; without a step everything and the marks.
local function unsay(board, step)
	for i = #outbox, 1, -1 do
		local e = outbox[i]
		if e.id == board.id and (e.kind == "I" and (not step or e.item.step == step) or e.kind == "N" and not step) then
			table.remove(outbox, i)
		end
	end
end

-- item: what the message is about; for "C" the step, for "N" the mark.
local function tell(kind, board, text, item)
	if not goesOut(board) then return end
	if kind == "C" then unsay(board, item) end
	for i = #outbox, 1, -1 do -- nor what is no longer true
		local e = outbox[i]
		if e.id == board.id and e.item == item then
			if kind == "N" and e.kind == "N" then
				table.remove(outbox, i)
			elseif kind == "D" and e.kind == "I" then
				table.remove(outbox, i)
				return
			end
		end
	end
	outbox[#outbox + 1] = { kind = kind, session = live and live.session or talk.session, id = board.id, text = text, item = item }
	wake()
end

-- The whole board, for those who come late or missed something.
local function tellAll(board)
	for _, job in ipairs(again) do
		if job.id == board.id then return end
	end
	again[#again + 1] = { id = board.id }
	board.toldAt = GetTime()
	wake()
end

local GLUE = { I = "\t", N = "\t", D = "" } -- what goes together in one message, and what stands between it

-- One message of a whole board; true when that was the last.
local function flushBoard(job, channel)
	local board, about = job.board or own[job.id], live.session .. "\t" .. job.id
	local there = {}
	for _, item in ipairs(board.items) do there[item] = true end
	if not job.items then
		local each = floor((LIMIT - #about - 10) / 4)
		local parts = max(1, math.ceil(#board.items / each))
		local texts = {}
		job.items = {}
		for i, item in ipairs(board.items) do job.items[i] = item end
		for part = 1, parts do
			local ids = {}
			for i = (part - 1) * each + 1, min(#board.items, part * each) do ids[#ids + 1] = board.items[i].id end
			texts[part] = table.concat({ "K", about, part, parts, table.concat(ids) }, "\t")
		end
		Share:Queue(PREFIX, channel, texts)
		return false
	end
	local text = "I\t" .. about
	while job.items[1] do
		local item = job.items[1]
		if there[item] then -- not taken away since
			if #text + 1 + #item.code > LIMIT then break end
			text = text .. "\t" .. item.code
		end
		table.remove(job.items, 1)
	end
	if #text > #about + 2 then
		Share:Queue(PREFIX, channel, { text })
		return false
	end
	Share:Queue(PREFIX, channel, { "M\t" .. about .. "\t" .. writeMarks(board.marks) })
	board.toldAt = GetTime()
	return true
end

-- One message out of what waits: what is new first, as much of it as fits. A whole board can wait, and that on the plan comes
-- before the others. What was drawn along in a talk goes out as long as that talk is not over: in a boss fight it seems to have
-- broken off, and after it everybody is to have what was drawn. Until then it waits here: first the state goes out again, else
-- nobody would know what the rest is about.
local function flush()
	local channel = Share:Channel()
	if not channel then
		outbox, again = {}, {}
		return
	end
	if Share:Pending(PREFIX) >= 2 or Board:IsHeldBack() then return end
	while outbox[1] and over[outbox[1].session] do table.remove(outbox, 1) end
	local first = table.remove(outbox, 1)
	if first then
		local text = table.concat({ first.kind, first.session, first.id, first.text }, "\t")
		local glue, items = GLUE[first.kind], { first.item }
		while glue and outbox[1] and outbox[1].kind == first.kind and outbox[1].id == first.id and outbox[1].session == first.session
			and #text + #glue + #outbox[1].text <= LIMIT do
			items[#items + 1] = outbox[1].item
			text = text .. glue .. table.remove(outbox, 1).text
		end
		if first.kind ~= "I" then
			Share:Queue(PREFIX, channel, { text })
			return
		end
		for _, item in ipairs(items) do leaving[item] = true end
		Share:Queue(PREFIX, channel, { function() -- only when it goes out the others hear of it (about.K)
			for _, item in ipairs(items) do leaving[item], item.at = nil, GetTime() end
			return text
		end })
	elseif live and again[1] then
		local at = 1
		for i, job in ipairs(again) do
			if job.id == live.id then at = i end
		end
		if flushBoard(again[at], channel) then
			table.remove(again, at)
			stateDue = stateDue or GetTime() + 0.3 -- now everybody can compare
		end
	end
end

-- Whether the player looks on, and that their board looks different: only the last word waits, however many talks begin.
local function answer(kind, text)
	local channel = Share:Channel()
	if channel then Share:Latest(PREFIX, channel, kind .. "\t" .. text, kind) end
end

-- Where the film of the own talk is.
local function look()
	local g = not live.ending and Page:IsOpen() and Page:Guide()
	if not g then return end
	local _, step, now, playing = Page:State()
	live.id, live.step, live.since = idOf(g), stepCode(g, step), now - Guide:StepStart(g, step)
	live.playing, live.speed = playing, Page:Speed()
end

local function waits(id)
	for _, list in ipairs({ outbox, again }) do
		for _, e in ipairs(list) do
			if e.id == id then return true end
		end
	end
	return Share:Pending(PREFIX) > 1 -- more than the state itself
end

-- The state as text, made in the moment it goes out: it may have waited behind other messages.
local function stateText()
	if not live or not live.id then return nil end
	look()
	live.heard = true
	if live.before then over[live.before] = true end
	return table.concat({ "S", live.session, live.id, live.step, floor(live.since * 100 + 0.5),
		(live.playing and "p" or "s") .. live.speed, waits(live.id) and "" or sumOf(own[live.id]) }, "\t")
end

local function sendState()
	stateDue = nil
	local channel = Share:Channel()
	if not live or not channel then return end
	live.at = GetTime()
	local board = not live.ending and Board:Shown() -- makes the own board where there is none yet
	look()
	if not live.id then return end
	Share:Latest(PREFIX, channel, stateText, "state")
	if board and not live.told[board.id] then
		live.told[board.id] = true
		board.answered = {}
		for _, list in ipairs({ outbox, again }) do -- what still waits of it goes out with it
			for i = #list, 1, -1 do
				if list[i].id == board.id and (list == again or list[i].session == live.session) then table.remove(list, i) end
			end
		end
		tellAll(board)
	end
end

-- What is drawn ---------------------------------------------------------------------------------------------------------------------

local function changed(board)
	board.sum, board.touched = nil, GetTime()
	save(board)
	DR:Fire("BOARD_CHANGED", board)
end

-- What brings the last change back; it returns whether there was still something to bring back.
local function remember(board, back)
	local list = board.undo
	list[#list + 1] = back
	if #list > MOST_UNDO then table.remove(list, 1) end
end

-- more: others follow at once, and only the last of them redraws and saves.
local function put(board, item, more)
	if indexOf(board, item.id) or #board.items >= MOST_ITEMS then return false end
	item.at = GetTime()
	board.items[#board.items + 1] = item
	tell("I", board, item.code, item)
	if not more then changed(board) end
	return true
end

local function drop(board, item)
	local i = indexOf(board, item.id)
	if not i then return false end
	table.remove(board.items, i)
	tell("D", board, item.id, item)
	changed(board)
	return true
end

-- Raid marks set or taken away: changes = { [1 to 8] = { x, y } or false }. All others stay, somebody else may just have set
-- them. The list is a new one each time, so the stage sees that it changed.
local function setMarks(board, changes)
	local marks = {}
	for n, m in pairs(board.marks) do marks[n] = m end
	for n = 1, 8 do
		local m = changes[n]
		if m ~= nil then
			marks[n] = m or nil
			tell("N", board, n .. (m and place(m[1], m[2]) or ""), n)
		end
	end
	board.marks = marks
	changed(board)
end

-- Takes everything of a step off a board, without a step everything and the marks.
local function empty(board, step)
	local gone, stay = {}, {}
	for _, item in ipairs(board.items) do
		local list = (not step or item.step == step) and gone or stay
		list[#list + 1] = item
	end
	local marks = step and {} or board.marks
	board.items = stay
	if not step then board.marks = {} end
	return gone, marks
end

-- Puts back what was taken away, where nobody has set something else since.
local function bringBack(board, gone, marks)
	local some, missing = false, {}
	for _, item in ipairs(gone) do some = put(board, item, true) or some end
	for n, m in pairs(marks) do
		if not board.marks[n] then missing[n] = m end
	end
	if next(missing) then setMarks(board, missing) elseif some then changed(board) end
	return some or next(missing) ~= nil
end

local family = code(math.random(0, 4095), 2) -- the first half of the numbers of what is drawn here
local count = 0

local function newNumber(board)
	repeat
		count = (count + 1) % 4096
	until not indexOf(board, family .. code(count, 2))
	return family .. code(count, 2)
end

-- Draws on the board of the page: kind p, a, c or t, places in yards; step: where the stroke was begun (Board:Step), onto: the
-- board it was begun on, where the page may have gone on to another boss since. False when it is full.
function Board:Add(kind, color, x, y, text, step, onto)
	local board = self:Shown()
	if onto and (not board or board.id ~= onto.id) then board = onto end
	if not board then return false end
	-- read back: exactly as the others get it
	local item = read(write({ id = newNumber(board), step = step or self:Step(), kind = kind, color = color, x = x, y = y, text = text }))
	if not item or item.kind == "?" then return false end
	if #board.items >= MOST_ITEMS then
		DR:Print(L["This plan is full. Clear something first."])
		return false
	end
	remember(board, function() return drop(board, item) end)
	return put(board, item)
end

function Board:Remove(item)
	local board = self:Shown()
	if not board or not indexOf(board, item.id) then return end
	remember(board, function() return put(board, item) end)
	drop(board, item)
end

-- Sets one of the eight raid marks; without a place it goes.
function Board:SetMark(n, x, y)
	local board = self:Shown()
	if not board or not (x or board.marks[n]) then return end
	local before, after = board.marks[n], x and { placeOf(place(x, y), 1) } or nil -- exactly where the others see it
	remember(board, function()
		if board.marks[n] ~= after then return false end -- somebody else has moved it since
		setMarks(board, { [n] = before or false })
		return true
	end)
	setMarks(board, { [n] = after or false })
end

-- Everything of a step away (Board:Step), without a step everything and the marks.
function Board:Clear(step)
	local board = self:Shown()
	if not board then return end
	local gone, marks = empty(board, step)
	if not gone[1] and next(marks) == nil then return end
	remember(board, function() return bringBack(board, gone, marks) end)
	tell("C", board, step or "", step)
	changed(board)
end

function Board:CanUndo()
	local board = self:Shown()
	return board ~= nil and board.undo[1] ~= nil
end

-- Brings the last change back that can still be brought back.
function Board:Undo()
	local board = self:Shown()
	while board and board.undo[1] do
		if table.remove(board.undo)() then break end
	end
	if board then DR:Fire("BOARD_CHANGED", board) end
end

-- "Look here": a ring on the plan that is gone after a moment.
function Board:Point(x, y, color)
	local board = self:Shown()
	if not board then return end
	DR:Fire("BOARD_POINT", board.id, x, y, color)
	if goesOut(board) and Share:Pending(PREFIX) < 3 and not self:IsHeldBack() then -- after a boss fight nobody looks there any more
		local session = live and live.session or talk.session
		Share:Queue(PREFIX, Share:Channel(), { table.concat({ "P", session, board.id, place(x, y) .. color }, "\t") })
	end
end

-- Who may draw ------------------------------------------------------------------------------------------------------------------------

local function mayUnit(unit)
	local leads, helps = DR.Safe(UnitIsGroupLeader(unit)), DR.Safe(UnitIsGroupAssistant(unit))
	if leads == nil and helps == nil then return nil end -- the game keeps it to itself for the moment
	return leads == true or helps == true
end

-- Alone everybody, in a raid its leader and the assistants, in a party the leader.
function Board:MayDraw()
	if not Share:Channel() then return true end
	local may = mayUnit("player")
	if may ~= nil then mayDraw = may end
	return mayDraw
end

-- Whether somebody of the group may draw: as the game says it, or said it last; nil where it never did.
local function rank(sender)
	local unit = Group.RosterUnit(sender)
	local may = unit and mayUnit(unit)
	if may ~= nil then ranks[sender] = may end
	return ranks[sender]
end

-- Whether the game tells everybody's name: only then somebody it does not name is not in the group.
local function rosterIsOpen()
	local raid = DR.Safe(IsInRaid()) == true
	local n = DR.Safe(GetNumGroupMembers())
	if type(n) ~= "number" or n < 1 then return false end
	for i = 1, raid and n or n - 1 do
		local name = DR.Safe((UnitName((raid and "raid" or "party") .. i)))
		if type(name) ~= "string" or name == UNKNOWNOBJECT then return false end
	end
	return true
end

-- During a boss fight the game holds addon messages back.
function Board:IsHeldBack()
	return C_ChatInfo.InChatMessagingLockdown ~= nil and DR.Safe(C_ChatInfo.InChatMessagingLockdown()) == true
end

-- The own talk --------------------------------------------------------------------------------------------------------------------------

function Board:IsLive()
	return live ~= nil and not live.ending
end

-- Who looks on: how many and their names.
function Board:Watchers()
	local names = {}
	for player in pairs(live and live.watchers or {}) do names[#names + 1] = Share.SenderName(player) end
	table.sort(names)
	return #names, names
end

function Board:GoLive()
	if self:IsLive() or not Share:Channel() or not Page:IsOpen() or not self:MayDraw() then return false end
	local before = talk and talk.session -- not over before the others hear of the new one: that can end in the same boss fight
	talk, silent = nil, nil
	if live then -- the last talk is not all told yet: it goes on, those who look on stay with it
		live.ending, live.told = nil, {}
	else
		talks = (talks + 1) % 4096
		live = { session = code(talks, 2) .. code(math.random(0, 262143), 3), before = before, told = {}, watchers = {}, at = 0 }
	end
	self:Adopt()
	sendState()
	wake()
	DR:Fire("BOARD_TALK")
	return true
end

local function sayGoodbye()
	Share:CancelLatest(PREFIX, "state")
	local channel = Share:Channel()
	if channel then Share:Queue(PREFIX, channel, { "E\t" .. live.session }) end
	live = nil
end

-- Ends the own talk. What is still on its way goes out first, so that everybody keeps the whole drawing. dropped: at once, because
-- somebody else goes on or the player may not draw any more. At once, too, where nobody has heard of it: it began and ended
-- in one boss fight, and another one may go on after it.
function Board:StopLive(dropped)
	if not live or (live.ending and not dropped) then return end
	if dropped or not live.heard then
		Share:CancelLatest(PREFIX, "state")
		over[live.session] = true -- what was drawn along in another talk still goes out
		again, live = {}, nil
	else
		look()
		live.ending, live.playing = true, false
		for _, job in ipairs(again) do -- what is drawn from now on is only for the player
			local board = own[job.id]
			job.board = job.board or { items = { unpack(board.items) }, marks = board.marks }
		end
		if not outbox[1] and not again[1] then sayGoodbye() end
		wake()
	end
	DR:Fire("BOARD_TALK")
end

-- Looking on -----------------------------------------------------------------------------------------------------------------------------

-- The dungeon, the route and the stop of a guide; an own route without this boss does not matter.
local function whereIs(key)
	for _, any in ipairs({ false, true }) do
		for _, dungeon in ipairs(DR.Dungeons) do
			for _, route in ipairs(any and DR:GetRoutes(dungeon.key) or { DR:GetActiveRoute(dungeon.key) }) do
				for _, boss in ipairs(Guide:OfRoute(route)) do
					if boss.key == key then return dungeon.key, route, boss.index end
				end
			end
		end
	end
	return nil
end

-- Asks for the whole board, the more seldom the more often it did not help: something this version cannot read stays missing.
local function ask(id)
	local asks = talk.asks or 0
	if GetTime() - (talk.asked or -ASK_MOST) < min(ASK_MOST, ASK_GAP * 2 ^ (asks - 1)) then return end
	talk.asked, talk.asks = GetTime(), asks + 1
	answer("Q", talk.session .. "\t" .. id)
end

-- Whether the board here is as it was when the last state went out. What is still on its way makes a difference for a moment; asked
-- for is what stays different, or at once where nothing has come since that time. Not while either has something left to tell.
local function compare(board, since)
	if talk.sum == nil or talk.sum == "" or waits(board.id) then return end
	if sumOf(board) == talk.sum then
		talk.wrong, talk.asks = 0, 0
		return
	end
	talk.wrong = talk.wrong + 1
	if talk.wrong >= 2 or (board.touched or 0) < since then ask(board.id) end
end

local function tooOld()
	if talk.told then return end
	talk.told = true
	DR:Print(L["%s is showing something your version of the addon does not have yet. Please update it."], Share.SenderName(talk.from))
end

-- The moment of a film where the talk is now, and whether the film runs from there; nil where this version of the addon does not
-- have that step. Where it is shorter here than there, the film waits at its end until the talk goes on.
local function momentIn(g)
	local t, runs = g.replay and value(talk.step, 1, 2) + talk.since or nil, talk.playing
	for i, step in ipairs(g.steps) do
		if stepCode(g, i) == talk.step then
			local long = i < #g.steps and step[3] or g.dur - step[2] -- a replay goes on for a moment after its last step
			t = step[2] + min(talk.since, long - (i < #g.steps and 0.01 or 0))
			runs = talk.playing and talk.since <= long + 0.05
		end
	end
	if not t then return nil end
	if runs then t = min(t + (GetTime() - talk.at) * talk.speed, g.dur) end
	return t, runs and t < g.dur
end

-- Brings the page to where the talk is; false where this version of the addon does not have that film or that step.
local function catchUp()
	local key, film = split(talk.id)
	local number = numberOf(key, film)
	local shownKey, _, now, playing, shownNumber = Page:State()
	applying = true
	local ok = number ~= nil and Guide:Get(key) ~= nil
	if ok and shownKey ~= key then
		local dungeon, route, index = whereIs(key)
		ok = dungeon ~= nil and Page:Open(dungeon, route, index, true)
		shownNumber = 0
	end
	if ok and shownNumber ~= number then Page:SetMode(number > 0 and "replay" or "guide", number) end
	local t, runs
	if ok then t, runs = momentIn(Page:Guide()) end
	if t then
		Page:SetSpeed(talk.speed)
		_, _, now, playing = Page:State()
		-- one that stands at its end would begin again: that is why it always goes there first
		if runs and not playing or math.abs(now - t) > (runs and 0.6 or 0.02) then Page:Seek(t) end
		if playing ~= runs then
			if runs then Page:Play() else Page:Pause() end
		end
	else -- the page stays where it is until the talk comes to something it has
		Page:SetSpeed(nil)
		if playing then Page:Pause() end
	end
	applying = false
	return t ~= nil
end

-- The talk one can look on: who, which boss (the key of its guide), whether one does.
function Board:Talk()
	if not talk then return nil end
	return Share.SenderName(talk.from), (split(talk.id)), talk.follow == true, talk.session
end

-- Looks on; false where there is nothing this version of the addon can show.
function Board:Follow()
	if not talk then return false end
	if talk.follow then return true end
	talk.follow, talk.told = true, nil
	if not catchUp() then
		talk.follow = false
		tooOld()
		return false
	end
	local board = shared[talk.id]
	board.away = nil
	for _, item in ipairs(board.items) do
		if item.kind == "?" then tooOld() end
	end
	answer("V", talk.session .. "\t1")
	compare(board, talk.seen)
	DR:Fire("BOARD_CHANGED", board)
	DR:Fire("BOARD_TALK")
	return true
end

function Board:Unfollow()
	local last = talk or silent
	if not last or not last.follow then return end
	last.follow = false
	answer("V", last.session .. "\t0")
	if last == silent then return end
	Page:SetSpeed(nil)
	DR:Fire("BOARD_TALK")
end

local function endTalk()
	if not talk then return end
	local followed = talk.follow
	talk = nil
	if followed then Page:SetSpeed(nil) end
	DR:Fire("BOARD_TALK")
end

-- What the others tell ------------------------------------------------------------------------------------------------------------------------

-- The board of a talk a message is about, as this player has it: the own one in the own talk, else the shared one. What
-- belongs to another talk is not for this player: where two begin at the same moment their drawings must not mix.
local function boardFor(session, id)
	if live then return live.session == session and live.told[id] and own[id] or nil end
	local last = talk or silent
	return last and last.session == session and shared[id] or nil
end

local function sharedBoard(id, from)
	local board = shared[id]
	if not board then
		board = newBoard(id)
		shared[id] = board
	end
	board.from = from
	return board
end

local function whole(text)
	return text and text:match("^%d+$") and tonumber(text) or nil
end

-- What somebody else took off the own board can be brought back; not what they had put there themselves.
local function rescue(board, sender, gone, marks)
	if own[board.id] ~= board then return end
	local items, places = {}, {}
	for _, item in ipairs(gone) do
		if item.by ~= sender then items[#items + 1] = item end
	end
	for n, m in pairs(marks) do
		if m.by ~= sender then places[n] = m end
	end
	if items[1] or next(places) then
		remember(board, function() return bringBack(board, items, places) end)
	end
end

local on = {}    -- [kind] = function(sender, fields): about the talk itself
local about = {} -- [kind] = function(board, sender, text, fields): about one of its boards; text is the first field for it

function on.S(sender, f)
	local session, id, step, since, how, sum = f[2] or "", f[3], f[4] or "", whole(f[5]), f[6] or "", f[7]
	local number = #session == 5 and value(session, 1, 5)
	if not number or over[session] or not split(id or "") or #step ~= 2 or not value(step, 1, 2) or not since then return end
	local last = talk or silent
	if last and (talk or last.follow) and last.session == session and last.from ~= sender then return end
	local count = value(session, 1, 2)
	if not newer((talks + 1) % 4096, count, 4096) then talks = count end -- so that the own next one is newer
	if live then
		if not newer(number, value(live.session, 1, 5), 64 ^ 5) then return end -- an older one, it gives way
		local wasOn = Board:IsLive()
		Board:StopLive(true)
		if wasOn then DR:Fire("BOARD_REPLACED", Share.SenderName(sender)) end
	elseif talk and talk.from ~= sender and not newer(number, value(talk.session, 1, 5), 64 ^ 5) then
		return
	end
	local fresh = not talk or talk.session ~= session
	if fresh then
		if talk then over[talk.session] = true end
		-- who looked on goes on looking, also after a boss fight cut the talk in two
		local follow = last ~= nil and last.follow == true and Page:IsOpen()
		talk = { from = sender, session = session, wrong = 0, follow = follow }
		silent = nil
		if follow then answer("V", session .. "\t1") end
	end
	local moved = talk.id ~= id
	talk.id, talk.step, talk.since, talk.at, talk.seen = id, step, since / 100, GetTime() - LATENCY, GetTime()
	talk.playing, talk.speed, talk.sum = how:sub(1, 1) == "p", clamp(whole(how:sub(2)) or 1, 1, 4), sum
	local board = sharedBoard(id, sender)
	if fresh or moved then board.away = nil end
	if talk.follow then
		if not catchUp() then tooOld() end
		compare(board, GetTime() - 2)
	end
	if moved then DR:Fire("BOARD_CHANGED", board) end
	DR:Fire("BOARD_TALK", fresh)
	wake()
end

function on.E(sender, f)
	local last = talk or silent
	if not last or last.session ~= f[2] or last.from ~= sender then return end
	over[last.session], silent = true, nil
	endTalk()
end

function on.V(sender, f)
	if not live or f[2] ~= live.session then return end
	live.watchers[sender] = f[3] == "1" or nil
	-- so they can compare at once; where a whole raid joins in the same moment one state is for many
	if f[3] == "1" then stateDue = min(stateDue or math.huge, max(GetTime() + 0.2, live.at + 1)) end
	DR:Fire("BOARD_TALK")
end

function about.I(board, sender, _, f)
	local some = false
	for i = 4, #f do
		local item = read(f[i])
		local at = item and board.from == sender and indexOf(board, item.id)
		if at and board.items[at].code ~= item.code then table.remove(board.items, at) end -- whose board it is knows best
		if item and not indexOf(board, item.id) and #board.items < MOST_ITEMS and (not board.steps or board.steps[item.step]) then
			item.by, item.at = sender, GetTime()
			item.born = item.at -- it is drawn before one's eyes
			board.items[#board.items + 1] = item
			some = true
			if item.kind == "?" and following(board.id) then tooOld() end
		end
	end
	if some then changed(board) end
end

function about.D(board, sender, numbers)
	local gone = {}
	for i = 1, #numbers, 4 do
		local at = indexOf(board, numbers:sub(i, i + 3))
		if at then gone[#gone + 1] = table.remove(board.items, at) end
	end
	if not gone[1] then return end
	rescue(board, sender, gone, {})
	changed(board)
end

function about.N(board, sender, _, f)
	local marks, gone = {}, {}
	for n, m in pairs(board.marks) do marks[n] = m end
	for i = 4, #f do
		local n = tonumber(f[i]:sub(1, 1))
		local x, y = placeOf(f[i], 2)
		if n and n >= 1 and n <= 8 and (x or #f[i] == 1) then
			if not x then gone[n] = marks[n] end
			marks[n] = x and { x, y, by = sender } or nil
		end
	end
	board.marks = marks
	rescue(board, sender, {}, gone)
	changed(board)
end

function about.M(board, sender, places)
	if live or board.from ~= sender then return end
	board.marks = readMarks(places)
	changed(board)
end

function about.C(board, sender, step)
	if step ~= "" and #step ~= 2 then return end
	step = step ~= "" and step or nil
	unsay(board, step) -- else it would come back for the others only
	local gone, marks = empty(board, step)
	local others = false -- whether they took away more than what they had put there themselves
	for _, list in ipairs({ gone, marks }) do
		for _, what in pairs(list) do others = others or what.by ~= sender end
	end
	if others and own[board.id] == board then
		remember(board, function() return bringBack(board, gone, marks) end)
	end
	changed(board)
end

function about.K(board, sender, _, f)
	local part, parts, numbers = whole(f[4]), whole(f[5]), f[6] or ""
	if live or board.from ~= sender or not part or not parts then return end
	if part == 1 then board.known, board.parts = {}, 0 end
	if not board.known then return end
	board.parts = board.parts + 1
	for i = 1, #numbers, 4 do board.known[numbers:sub(i, i + 3)] = true end
	if part == parts then
		if board.parts == parts then
			local waiting = {}
			for _, e in ipairs(outbox) do
				if e.kind == "I" then waiting[e.item] = true end
			end
			for i = #board.items, 1, -1 do
				local item = board.items[i]
				-- what the player or a third one draws in just this moment the sender may not have heard of yet
				local crossing = waiting[item] or leaving[item] or item.by ~= sender and GetTime() - (item.at or 0) < 3
				if not board.known[item.id] and not crossing then table.remove(board.items, i) end
			end
			changed(board)
		end
		board.known = nil
	end
end

function about.P(board, _, text)
	local x, y = placeOf(text, 1)
	local color = whole(text:sub(5, 5))
	if x and Board.COLORS[color or 0] then DR:Fire("BOARD_POINT", board.id, x, y, color) end
end

function about.Q(board, sender)
	if not Board:IsLive() or GetTime() - (board.toldAt or -ASK_MOST) < ASK_GAP then return end
	-- the same board again and again would not help: there is something on it that player's addon cannot read
	if board.answeredSum ~= sumOf(board) then board.answered, board.answeredSum = {}, sumOf(board) end
	local n = board.answered[sender] or 0
	if n >= ANSWERS then return end
	board.answered[sender] = n + 1
	tellAll(board)
end

local ANYBODY = { Q = true, V = true } -- all others only from who may draw

function Board:OnMessage(prefix, text, channel, sender)
	prefix, text, channel, sender = DR.Safe(prefix), DR.Safe(text), DR.Safe(channel), DR.Safe(sender)
	if prefix ~= PREFIX or type(text) ~= "string" or type(sender) ~= "string" or Share.IsMe(sender) then return end
	if channel == nil or channel ~= Share:Channel() then return end -- not whispered and not from the guild
	local f = {}
	for field in (text .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = field end
	local kind = f[1]
	if not on[kind] and not about[kind] then return end
	if ANYBODY[kind] then
		if not Group.RosterUnit(sender) and rosterIsOpen() then return end
	elseif not rank(sender) then
		return
	end
	if on[kind] then
		on[kind](sender, f)
	else
		if not f[3] or not (f[4] or kind == "Q") then return end
		local board = boardFor(f[2], f[3])
		if not board and kind == "K" and talk and talk.session == f[2] and talk.from == sender and split(f[3]) then
			board = sharedBoard(f[3], sender) -- one the talk had come to while the game held the messages back
		end
		if board then about[kind](board, sender, f[4] or "", f) end
	end
end

-- The clock ------------------------------------------------------------------------------------------------------------------------------------

C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local events = CreateFrame("Frame")
Board.frame = events
local waited, held = 0, false

local function onUpdate(self, elapsed)
	waited = waited + elapsed
	if waited < 0.1 then return end
	waited = 0
	local now = GetTime()
	if live and (stateDue and now >= stateDue or now - live.at >= STATE_GAP) then sendState() end
	if outbox[1] or again[1] then flush() end
	if live and live.ending and not outbox[1] and not again[1] then sayGoodbye() end
	if Board:IsLive() and held ~= Board:IsHeldBack() then -- a boss fight began or ended: the sign tells it
		held = not held
		DR:Fire("BOARD_TALK")
	end
	if talk and now - talk.seen > TALK_FRESH then -- a boss fight, or whoever talked is gone
		silent = talk
		endTalk()
	end
	if not live and not talk and not outbox[1] then self:SetScript("OnUpdate", nil) end
end

wake = function()
	events:SetScript("OnUpdate", onUpdate)
end

events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PARTY_LEADER_CHANGED")
events:SetScript("OnEvent", function(_, event, ...)
	if event == "CHAT_MSG_ADDON" then
		Board:OnMessage(...)
		return
	end
	if not Share:Channel() then
		Share:CancelLatest(PREFIX, "state")
		live, outbox, again, silent, ranks = nil, {}, {}, nil, {}
		for item in pairs(leaving) do leaving[item] = nil end
		endTalk()
	else
		-- In a boss fight the game may keep names and ranks to itself: then what was known last still counts.
		local open = rosterIsOpen()
		for player in pairs(ranks) do
			if open and not Group.RosterUnit(player) then ranks[player] = nil end
		end
		for player in pairs(live and live.watchers or {}) do
			if open and not Group.RosterUnit(player) then live.watchers[player] = nil end
		end
		if live and not Board:MayDraw() then Board:StopLive(true) end
		if talk and (rank(talk.from) == false or open and not Group.RosterUnit(talk.from)) then endTalk() end
	end
	DR:Fire("BOARD_TALK")
end)

-- The film moved: in the own talk the others hear of it, a moment later so that dragging along the bar is one message.
DR:On("GUIDE_MOVED", function()
	if Board:IsLive() and not applying then
		stateDue = stateDue or GetTime() + 0.15
		wake()
	end
end)
-- By the player's own hand: whoever looked on goes on alone.
DR:On("GUIDE_BY_HAND", function()
	if not applying then Board:Unfollow() end
end)
DR:On("GUIDE_CLOSED", function()
	if applying then return end -- the talk goes on with a boss of another raid
	Board:StopLive()
	Board:Unfollow()
end)
