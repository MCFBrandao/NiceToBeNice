local _, ns = ...

local category

-- The window has two pages. The first lists every message as a sentence with a
-- switch. "Change words" opens the second, which only has that message's phrases.
-- Every change is saved at once.

local ROW_HEIGHT = 38

-- Everything the window is made of, by kind, so that Skin.lua can restyle it.
local parts = { labels = {}, checkboxes = {}, buttons = {}, tabs = {} }
ns.optionParts = parts

local function label(parent, font, width)
	local text = parent:CreateFontString(nil, "ARTWORK", font)
	text:SetJustifyH("LEFT")
	if width then text:SetWidth(width) end
	parts.labels[#parts.labels + 1] = { text = text, font = font }
	return text
end

local function checkbox(parent)
	local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	box:SetSize(26, 26)
	parts.checkboxes[#parts.checkboxes + 1] = box
	return box
end

local function button(parent, width, text)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetText(text)
	parts.buttons[#parts.buttons + 1] = b
	return b
end

local function fullPage(panel)
	local page = CreateFrame("Frame", nil, panel)
	page:SetPoint("TOPLEFT", 0, 0)
	page:SetPoint("BOTTOMRIGHT", 0, 0)
	return page
end

-- What a moment does, such as '/wave, or "hi" in chat'.
function ns.Example(moment)
	local emote = moment.emotes and "/" .. moment.emotes[1]:lower()
	if moment.silent then return emote end
	local pool = moment.key == "guildHello" and ns.GuildHelloPool() or moment.key
	local phrase = ns.GetPhrases(pool)[1]:gsub("{name}", "Thrall")
	if not emote then return phrase end
	if moment.guild then return phrase .. " (or " .. emote .. ", if they're in my group and near me)" end
	return emote .. ", or in chat if nobody is near: " .. phrase
end

-- Page 1: the switches. Returns the page and a function that updates it.
local function buildListPage(panel, openWords)
	local page = fullPage(panel)

	local master = checkbox(page)
	master:SetPoint("TOPLEFT", 14, -12)
	local masterText = label(page, "GameFontNormalLarge")
	masterText:SetPoint("LEFT", master, "RIGHT", 4, 0)
	masterText:SetText("Say nice things for me")

	local quiet = button(page, 130, "Quiet for an hour")
	quiet:SetPoint("TOPRIGHT", -16, -14)
	local quietText = label(page, "GameFontHighlight")
	quietText:SetPoint("RIGHT", quiet, "LEFT", -10, 0)

	local list = CreateFrame("Frame", nil, page)
	list:SetPoint("TOPLEFT", 14, -50)
	list:SetPoint("BOTTOMRIGHT", -16, 0)

	local rows = {}
	local function refresh()
		master:SetChecked(ns.db.enabled)
		local quietUntil = ns.QuietUntil()
		quiet:SetText(quietUntil and "End quiet" or "Quiet for an hour")
		quietText:SetText(quietUntil and ("Quiet until " .. date("%H:%M", quietUntil)) or "")
		list:SetAlpha(ns.db.enabled and not quietUntil and 1 or 0.45)
		for _, row in ipairs(rows) do
			local on = ns.db.moments[row.moment.key] ~= false
			local shade = on and 1 or 0.5
			row.box:SetChecked(on)
			row.text:SetTextColor(shade, shade, shade)
			row.sample:SetText("Example: " .. ns.Example(row.moment))
		end
	end

	local y = 0
	local function addSection(title, guild)
		local header = label(list, "GameFontNormal")
		header:SetPoint("TOPLEFT", 2, y - 4)
		header:SetText(title)
		y = y - 24
		for _, moment in ipairs(ns.MOMENTS) do
			if (moment.guild or false) == guild then
				local row = { moment = moment }
				row.box = checkbox(list)
				row.box:SetPoint("TOPLEFT", 0, y)
				row.box:SetScript("OnClick", function(self)
					ns.db.moments[moment.key] = self:GetChecked() and true or false
					refresh()
				end)
				row.text = label(list, "GameFontHighlight")
				row.text:SetPoint("TOPLEFT", 32, y - 3)
				row.text:SetText(moment.text)
				row.sample = label(list, "GameFontDisableSmall")
				row.sample:SetPoint("TOPLEFT", 32, y - 19)
				if not moment.silent then
					local change = button(list, 110, "Change words")
					change:SetPoint("TOPRIGHT", 0, y - 3)
					change:SetScript("OnClick", function() openWords(moment) end)
				end
				rows[#rows + 1] = row
				y = y - ROW_HEIGHT
			end
		end
		y = y - 8
	end
	addSection("In my group", false)
	addSection("In guild chat (sent when you next press a key)", true)

	quiet:SetScript("OnClick", function()
		ns.SetQuiet(not ns.QuietUntil())
		refresh()
	end)
	master:SetScript("OnClick", function(self)
		ns.db.enabled = self:GetChecked() and true or false
		refresh()
	end)
	return page, refresh
end

-- Page 2: the phrases of one message. Returns the page and a function that
-- shows a message on it.
local function buildWordsPage(panel, goBack)
	local page = fullPage(panel)
	local moment, pool

	local back = button(page, 80, "Back")
	back:SetPoint("TOPLEFT", 16, -14)

	local title = label(page, "GameFontNormalLarge", 580)
	title:SetPoint("TOPLEFT", 16, -50)
	local hint = label(page, "GameFontHighlight", 580)
	hint:SetPoint("TOPLEFT", 16, -76)

	local tabs = parts.tabs
	for i = 1, 4 do
		tabs[i] = button(page, 100, "")
		tabs[i]:SetPoint("TOPLEFT", 16 + (i - 1) * 104, -114)
	end

	local box = CreateFrame("Frame", nil, page)
	box:SetPoint("BOTTOMRIGHT", -38, 74)
	local background = box:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints()
	background:SetColorTexture(0, 0, 0, 0.45)
	local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 6, -6)
	scroll:SetPoint("BOTTOMRIGHT", -6, 6)

	local editor = CreateFrame("EditBox", nil, scroll)
	editor:SetMultiLine(true)
	editor:SetAutoFocus(false)
	editor:SetFontObject("ChatFontNormal")
	editor:SetWidth(550)
	scroll:SetScrollChild(editor)
	parts.box, parts.background, parts.scroll, parts.editor = box, background, scroll, editor
	scroll:EnableMouse(true)
	scroll:SetScript("OnMouseDown", function() editor:SetFocus() end)

	local status = label(page, "GameFontHighlightSmall", 580)
	status:SetPoint("BOTTOMLEFT", 16, 50)
	local restore = button(page, 180, "Restore original words")
	restore:SetPoint("BOTTOMLEFT", 16, 18)

	local function fillEditor()
		editor:SetText(table.concat(ns.GetPhrases(pool.key), "\n"))
	end

	local function showPool(newPool)
		editor:ClearFocus() -- before the switch, while it still belongs to the old one
		pool = newPool
		for i, tab in ipairs(tabs) do
			tab.chosen = moment.pools[i] == pool
			if tab.chosen then tab:LockHighlight() else tab:UnlockHighlight() end
			if ns.StyleTab then ns.StyleTab(tab) end
		end
		fillEditor()
		editor:SetCursorPosition(0)
		status:SetText("Changes are saved as you type.")
	end

	for i, tab in ipairs(tabs) do
		tab:SetScript("OnClick", function() showPool(moment.pools[i]) end)
	end

	editor:SetScript("OnTextChanged", function(self, typed)
		if not typed then return end
		local kept, refused = ns.SetPhrases(pool.key, self:GetText())
		if refused > 0 then
			status:SetText("|cffff8060Lines with \"ding\" can't be used: they'd set off other players' addons.|r")
		elseif kept == 0 then
			status:SetText("Empty, so the original words will be used.")
		else
			status:SetText("|cff80ff80Saved.|r")
		end
	end)
	-- Shows what was really kept once the player is done typing.
	editor:SetScript("OnEditFocusLost", fillEditor)
	editor:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	-- Keeps the line being typed in view.
	editor:SetScript("OnCursorChanged", function(_, _, cursorY, _, height)
		local top, view, offset = -cursorY, scroll:GetHeight(), scroll:GetVerticalScroll()
		if top < offset then
			scroll:SetVerticalScroll(top)
		elseif top + height > offset + view then
			scroll:SetVerticalScroll(top + height - view)
		end
	end)

	restore:SetScript("OnClick", function()
		editor:ClearFocus()
		ns.db.phrases[pool.key] = nil
		fillEditor()
		status:SetText("|cff80ff80The original words are back.|r")
	end)
	back:SetScript("OnClick", function()
		editor:ClearFocus()
		goBack()
	end)
	page:SetScript("OnHide", function() editor:ClearFocus() end)

	return page, function(newMoment)
		moment = newMoment
		title:SetText(moment.text)
		hint:SetText((moment.emotes and "When it can't use an emote, it" or "The addon")
			.. " says one of these lines, picked at random. Write one per line."
			.. (moment.named and "\nWhere you write {name}, it says the player's first name." or ""))
		local hasTabs = #moment.pools > 1
		for i, tab in ipairs(tabs) do
			tab:SetShown(hasTabs)
			if hasTabs then tab:SetText(moment.pools[i].label) end
		end
		box:SetPoint("TOPLEFT", 16, hasTabs and -144 or -116)
		showPool(moment.pools[1])
	end
end

local function buildPanel()
	local panel = CreateFrame("Frame")
	panel:Hide()
	local listPage, refreshList, wordsPage, showWords

	local function goToList()
		wordsPage:Hide()
		refreshList()
		listPage:Show()
	end
	listPage, refreshList = buildListPage(panel, function(moment)
		listPage:Hide()
		showWords(moment)
		wordsPage:Show()
	end)
	wordsPage, showWords = buildWordsPage(panel, goToList)
	wordsPage:Hide()

	panel:SetScript("OnShow", goToList)
	parts.panel, parts.refresh = panel, refreshList
	return panel
end

function ns.SetupOptions()
	if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
	category = Settings.RegisterCanvasLayoutCategory(buildPanel(), "Nice to be Nice")
	Settings.RegisterAddOnCategory(category)
	ns.SetupSkin()
end

-- Slash commands ------------------------------------------------------------

local function findMoment(word)
	for _, moment in ipairs(ns.MOMENTS) do
		if moment.key:lower() == word then return moment end
	end
end

local function momentNames()
	local names = {}
	for _, moment in ipairs(ns.MOMENTS) do names[#names + 1] = moment.key end
	return table.concat(names, ", ")
end

local function poolFor(moment)
	return moment.key == "guildHello" and ns.GuildHelloPool() or moment.key
end

local commands = {}

function commands.on() ns.db.enabled = true; ns.Print("on.") end
function commands.off() ns.db.enabled = false; ns.Print("off.") end

function commands.quiet()
	ns.SetQuiet(not ns.QuietUntil())
	local quietUntil = ns.QuietUntil()
	ns.Print(quietUntil and ("quiet until " .. date("%H:%M", quietUntil) .. ".") or "no longer quiet.")
end

function commands.debug()
	ns.db.debug = not ns.db.debug
	ns.Print("debug messages " .. (ns.db.debug and "on." or "off."))
end

function commands.status()
	ns.Print((ns.db.enabled and "on" or "off") .. (ns.QuietUntil() and ", but quiet for now" or ""))
	for _, moment in ipairs(ns.MOMENTS) do
		print(("  %s: %s"):format(moment.key, ns.db.moments[moment.key] ~= false and "on" or "off"))
	end
end

-- Shows a phrase only to the player.
function commands.test(word)
	local moment = findMoment(word)
	if not moment then return ns.Print("use /ntbn test followed by one of: " .. momentNames()) end
	if moment.emotes then ns.Print("with an emote: /" .. moment.emotes[1]:lower()) end
	if not moment.silent then ns.Print("in chat: " .. ns.PickPhrase(poolFor(moment), "Thrall")) end
end

-- Really does it, emote or phrase, through the same queue as the automatic ones.
function commands.say(word)
	local moment = findMoment(word)
	if not moment then return ns.Print("use /ntbn say followed by one of: " .. momentNames()) end
	if moment.silent then return ns.Print("that one only works when it really happens.") end
	if moment.guild and not IsInGuild() then return ns.Print("you're not in a guild.") end
	if not moment.guild and not IsInGroup() then return ns.Print("you're not in a group.") end
	ns.Say(moment.key, {
		where = moment.guild and "GUILD" or "GROUP", pool = poolFor(moment), forced = true,
	})
	ns.Print("on its way" .. (moment.guild and ", with a key press in about 10 seconds." or "."))
end

SLASH_NICETOBENICE1, SLASH_NICETOBENICE2 = "/ntbn", "/nicetobenice"
SlashCmdList.NICETOBENICE = function(input)
	local command, rest = input:lower():match("^%s*(%S*)%s*(.-)%s*$")
	if command == "" then
		if category then return Settings.OpenToCategory(category:GetID()) end
		command = "help"
	end
	if commands[command] then return commands[command](rest) end
	ns.Print("/ntbn opens the options. Also: /ntbn on, off, quiet, status, debug, test <moment>, say <moment>")
end
