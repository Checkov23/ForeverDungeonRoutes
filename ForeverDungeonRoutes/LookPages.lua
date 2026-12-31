local _, DR = ...
local L = DR.L

-- The two pages the styles with a layout of their own (Looks.lua) show in the map's place: all dungeons with their pictures,
-- and the settings. What is on them and what a click does is here, how a card and a row look is the style's:
--   look.card = { width, gap, Build(card), Place(card, w, h), Paint(card), height(w) }
--   look.option = { height, Build(row), Paint(row), BuildChip(chip), PaintChip(chip), BuildHead(head) }

local floor, max, min = math.floor, math.max, math.min
local Pages = {}
DR.LookPages = Pages

-- Dungeons ------------------------------------------------------------------------------------------------------------------

function Pages.Gallery(look, parent)
	local kit, spec = look.kit, look.card
	local g = CreateFrame("Frame", nil, parent)
	g:EnableMouse(true)
	g.Scroll = kit:Scroll(g)
	g.Scroll:SetPoint("TOPLEFT")
	g.Scroll:SetPoint("BOTTOMRIGHT")
	g.cards, g.raids = {}, false

	local function makeCard(i)
		local card = CreateFrame("Button", nil, g.Scroll.Child)
		card:RegisterForClicks("LeftButtonUp")
		card.kit = kit
		card.Art = card:CreateTexture(nil, "BACKGROUND", nil, 1)
		spec.Build(card)
		card:SetScript("OnClick", function(x) DR.Window.Actions.choose(x.info.key) end)
		card:SetScript("OnEnter", function(x)
			x.over = true
			spec.Paint(x)
		end)
		card:SetScript("OnLeave", function(x)
			x.over = false
			spec.Paint(x)
		end)
		g.cards[i] = card
		return card
	end

	-- only the pictures of the cards in view are loaded: they are large files of the game
	function g:Load()
		local top = self.Scroll:GetVerticalScroll()
		local bottom = top + self.Scroll:GetHeight()
		for _, card in ipairs(self.cards) do
			if card:IsShown() then
				local seen = card.y < bottom + 60 and card.y + card.h > top - 60
				if seen and card.art ~= card.info.key then
					card.art = card.info.key
					card.hasArt = DR.DungeonArt(card.Art, card.info.key, card.artW, card.artH, spec.part, spec.at)
					card.Art:SetShown(card.hasArt)
				elseif not seen and card.art then
					card.art = nil
					card.Art:SetTexture(nil)
				end
			end
		end
	end
	local to = g.Scroll.To
	g.Scroll.To = function(x, v)
		to(x, v)
		if g.ready then g:Load() end
	end

	function g:Show_(raids)
		self.raids = raids == true
		self.Scroll:SetVerticalScroll(0)
		self:Fill()
	end

	function g:Fill()
		local w = self:GetWidth() - (spec.rightRoom or 10)
		if w <= 0 then return end
		local shown = DR.Window:GetShownKey()
		local columns = max(1, floor((w + spec.gap) / (spec.width + spec.gap)))
		if spec.fold and columns > 1 then columns = columns - columns % 2 end -- as many on each side of the fold
		local wide = floor((w - (columns - 1) * spec.gap - (columns > 1 and spec.fold or 0)) / columns)
		local high = spec.height(wide)
		self.ready = false
		local n = 0
		for _, dungeon in ipairs(DR.Dungeons) do
			if (dungeon.raid == true) == self.raids then
				n = n + 1
				local card = self.cards[n] or makeCard(n)
				local col, row = (n - 1) % columns, floor((n - 1) / columns)
				if spec.down then -- filled column by column, as in a book
					local rows = math.ceil(self:Count(self.raids) / columns)
					col, row = floor((n - 1) / rows), (n - 1) % rows
				end
				card.info, card.current = DR.CardState(dungeon), dungeon.key == shown
				card.x, card.y, card.w, card.h = col * (wide + spec.gap), row * (high + (spec.rowGap or spec.gap)), wide, high
				if spec.fold and columns > 1 and col >= columns / 2 then card.x = card.x + spec.fold end
				card:ClearAllPoints()
				card:SetPoint("TOPLEFT", card.x, -card.y)
				card:SetSize(wide, high)
				if card.artFor ~= wide then card.artFor, card.art = wide, nil end
				spec.Place(card, wide, high)
				card:Show()
				spec.Paint(card)
			end
		end
		for i = n + 1, #self.cards do
			self.cards[i]:Hide()
			self.cards[i].art = nil
			self.cards[i].Art:SetTexture(nil)
		end
		local rows = math.ceil(n / columns)
		self.ready = true
		self.Scroll.step = high + (spec.rowGap or spec.gap)
		self.Scroll:Content(w, rows * (high + (spec.rowGap or spec.gap)) - (spec.rowGap or spec.gap))
		self:Load()
	end

	function g:Count(raids)
		local n = 0
		for _, dungeon in ipairs(DR.Dungeons) do
			if (dungeon.raid == true) == raids then n = n + 1 end
		end
		return n
	end

	-- the list where the shown dungeon is, scrolled so that its card can be seen
	function g:Open()
		local dungeon = DR:GetDungeon(DR.Window:GetShownKey())
		self:Show_(dungeon ~= nil and dungeon.raid == true)
		for _, card in ipairs(self.cards) do
			if card:IsShown() and card.current then self.Scroll:Reveal(card.y, card.h, 20) end
		end
	end
	return g
end

-- Settings --------------------------------------------------------------------------------------------------------------------

local GROUPS = {
	{ "Map", { "gameMinimap", "bossPictures", "showQuests", "centerMap", "centerMe", "locate", "showRoom", "showRoomName", "showGroup" } },
	{ "Bosses and route", { "bossClick", "autoCheck", "line" } },
	{ "In the dungeon", { "onEnter", "showTracker", "showWeekly", "talks", "listChannel" } },
	{ "Window", { "theme", "lookChoice", "showStops", "listScale", "opacity", "minimapButton" } },
}

function Pages.Options(look, parent)
	local kit, spec = look.kit, look.option
	local o = CreateFrame("Frame", nil, parent)
	o:EnableMouse(true)
	o.Scroll = kit:Scroll(o)
	o.Scroll:SetPoint("TOPLEFT")
	o.Scroll:SetPoint("BOTTOMRIGHT")
	local child = o.Scroll.Child
	o.rows, o.heads = {}, {}

	local function makeRow(i)
		local row = CreateFrame("Button", nil, child)
		row:SetPoint("TOPLEFT") -- a text is measured only once it has a place
		row.kit, row.chips = kit, {}
		row.Label = kit:Text(row, spec.role or "text", spec.size or 12, "text")
		row.Label:SetSpacing(2)
		spec.Build(row)
		row:SetScript("OnClick", function(x)
			if x.choices then return end
			x.set(not x.get())
			o:Fill()
		end)
		row:SetScript("OnEnter", function(x)
			x.over = true
			spec.Paint(x)
		end)
		row:SetScript("OnLeave", function(x)
			x.over = false
			spec.Paint(x)
		end)
		o.rows[i] = row
		return row
	end

	local function makeChip(row, i)
		local chip = CreateFrame("Button", nil, row)
		chip.kit = kit
		chip.Label = kit:Text(chip, spec.chipRole or "strong", spec.chipSize or 11, "text", "CENTER")
		chip.Label:SetPoint("CENTER", 0, 0)
		chip.Label:SetWordWrap(false)
		spec.BuildChip(chip)
		chip:SetScript("OnClick", function(x)
			row.set(x.value)
			o:Fill()
		end)
		chip:SetScript("OnEnter", function(x)
			x.over = true
			spec.PaintChip(x)
		end)
		chip:SetScript("OnLeave", function(x)
			x.over = false
			spec.PaintChip(x)
		end)
		row.chips[i] = chip
		return chip
	end

	-- places a row's label and its choices for a width; returns its height
	local function fit(row, w)
		local pad, gap = spec.pad or 0, spec.chipGap or 4
		row.Label:ClearAllPoints()
		row.Label:SetPoint("TOPLEFT", pad, -(spec.top or 7))
		if not row.choices then
			local wide = w - pad - spec.toggle - 10
			row.Label:SetWidth(wide)
			for _, chip in ipairs(row.chips) do chip:Hide() end
			return max(spec.height, floor(row.Label:GetStringHeight() + 2 * (spec.top or 7) + 0.5))
		end
		row.Label:SetWidth(0)
		local label, total = row.Label:GetStringWidth(), -gap
		for i, choice in ipairs(row.choices) do
			local chip = row.chips[i] or makeChip(row, i)
			chip.value = choice[1]
			chip.Label:SetText(choice[2])
			chip.need = floor(chip.Label:GetStringWidth() + 2 * (spec.chipPad or 9) + 0.5)
			chip:SetSize(chip.need, spec.chipHeight or 20)
			chip:Show()
			total = total + chip.need + gap
		end
		for i = #row.choices + 1, #row.chips do row.chips[i]:Hide() end
		local beside = pad + label + 14 + total <= w - (spec.chipRight or 0)
		local x, y = beside and w - (spec.chipRight or 0) - total or pad, beside and -(spec.chipTop or 5) or -(spec.top or 7) - (spec.size or 12) - 8
		for i = 1, #row.choices do
			local chip = row.chips[i]
			if not beside and x > pad and x + chip.need > w then
				x, y = pad, y - (spec.chipHeight or 20) - gap
			end
			chip:ClearAllPoints()
			chip:SetPoint("TOPLEFT", x, y)
			x = x + chip.need + gap
		end
		return beside and spec.height or floor(-y + (spec.chipHeight or 20) + 6)
	end

	function o:Fill()
		local w = self:GetWidth() - 12
		if w <= 0 then return end
		local byKey = {}
		for _, entry in ipairs(DR.Window.Actions.settings()) do byKey[entry[1]] = entry end
		local columns = w >= (spec.columnMin or 300) * 2 + spec.gap and 2 or 1
		local wide = floor((w - (columns - 1) * (spec.gap + (columns > 1 and spec.fold or 0))) / columns)
		local n, blocks = 0, {}
		for g, group in ipairs(GROUPS) do
			local head = self.heads[g]
			if not head then
				head = CreateFrame("Frame", nil, child)
				head.kit = kit
				spec.BuildHead(head)
				self.heads[g] = head
			end
			head.Label:SetText(spec.upper and DR.Caps(L[group[1]]) or L[group[1]])
			local block = { head = head, rows = {}, height = spec.head }
			local function add(entry, title)
				if entry.absent then return end
				if entry.entries then
					for _, sub in ipairs(entry.entries) do add(sub, sub.choices and entry[2] or nil) end
					return
				end
				n = n + 1
				local row = self.rows[n] or makeRow(n)
				row.get, row.set = DR.Window.Actions.access(entry)
				row.choices, row.setting = entry.choices, entry[1]
				row.Label:SetText(title and title .. ": " .. entry[2] or entry[2])
				row.h = fit(row, wide)
				block.rows[#block.rows + 1] = row
				block.height = block.height + row.h
			end
			for _, key in ipairs(group[2]) do
				if byKey[key] and not (look.without and look.without[key]) then add(byKey[key]) end
			end
			blocks[g] = block
		end
		for i = n + 1, #self.rows do self.rows[i]:Hide() end
		-- the groups in reading order, the second column from the half on
		local y, col, all = { 0, 0 }, 1, 0
		for _, block in ipairs(blocks) do all = all + block.height + spec.groupGap end
		for g, block in ipairs(blocks) do
			if columns > 1 then col = g <= 2 and 1 or 2 end
			local x = (col - 1) * (wide + spec.gap + (spec.fold or 0))
			block.head:ClearAllPoints()
			block.head:SetPoint("TOPLEFT", x, -y[col])
			block.head:SetSize(wide, spec.head)
			y[col] = y[col] + spec.head
			for i, row in ipairs(block.rows) do
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", x, -y[col])
				row:SetSize(wide, row.h)
				row.last = i == #block.rows
				row.on = not row.choices and row.get() and true or false
				row:Show()
				spec.Paint(row)
				if row.choices then
					local now = row.get()
					for k = 1, #row.choices do
						row.chips[k].on = row.chips[k].value == now
						spec.PaintChip(row.chips[k])
					end
				end
				y[col] = y[col] + row.h
			end
			y[col] = y[col] + spec.groupGap
		end
		local all = max(y[1], y[2]) - spec.groupGap
		-- the lines about the addon: at the foot of the page, in a narrow window at the end of the list
		local foot, at = look.Foot, 0
		for _, size in ipairs({ 0, 1, 2, 3 }) do -- both buttons fit in every language
			for _, b in ipairs({ foot.Report, foot.Reset }) do
				kit:SetFont(b.Label, b.opts.role or "strong", b.opts.size - size)
				b:Fit()
			end
			at = foot.Report.need + 8
			-- in the open book the second one begins on the right page where the left one is too narrow for both
			if spec.fold and columns > 1 and at + foot.Reset.need > wide then at = wide + spec.gap + spec.fold + 2 end
			if at + foot.Reset.need <= foot:GetWidth() then break end
		end
		foot.Reset:ClearAllPoints()
		foot.Reset:SetPoint("LEFT", at, 0)
		local lines = max(foot.One:GetStringWidth(), foot.Two:GetStringWidth())
		local narrow = at + foot.Reset.need + 24 + lines > foot:GetWidth()
		foot.One:SetShown(not narrow)
		foot.Two:SetShown(not narrow)
		self.One:SetShown(narrow)
		self.Two:SetShown(narrow)
		if narrow then
			self.One:SetPoint("TOPLEFT", 0, -all - 14)
			self.Two:SetPoint("TOPLEFT", 0, -all - 30)
			all = all + 46
		end
		self.Scroll:Content(w, all)
	end
	o.One, o.Two = kit:Text(child, spec.aboutRole or "text", 11, "second"), kit:Text(child, spec.aboutRole or "text", 11, "faint")
	o.One:SetText((Pages.About()))
	o.Two:SetText((select(2, Pages.About())))
	return o
end

-- The lines at the foot of the settings: version, and the licence's notice.
function Pages.About()
	return ("Forever Dungeon Routes %s, \194\169 2026 Checkov23"):format(DR.version),
		"Free software (GNU GPL v3 or later), no warranty, see LICENSE.txt"
end
