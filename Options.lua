local _, ns = ...

local category

local function buildPanel()
	local panel = CreateFrame("Frame")
	panel:Hide()

	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("Nice to be Nice")

	local refreshers = {}
	local editor, editorTitle, status, currentPool

	local function showPool(pool, title_)
		currentPool = pool
		editorTitle:SetText(title_ .. " (one phrase per line, {name} is the player's name)")
		editor:SetText(table.concat(ns.GetPhrases(pool), "\n"))
		editor:SetCursorPosition(0)
		status:SetText("")
	end

	local function addCheckbox(y, label, get, set)
		local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
		box:SetSize(24, 24)
		box:SetPoint("TOPLEFT", 14, y)
		local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		text:SetPoint("LEFT", box, "RIGHT", 4, 0)
		text:SetText(label)
		box:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
		refreshers[#refreshers + 1] = function() box:SetChecked(get()) end
	end

	local y = -42
	addCheckbox(y, "Enable the addon", function() return ns.db.enabled end,
		function(on) ns.db.enabled = on end)
	y = y - 30

	for _, moment in ipairs(ns.MOMENTS) do
		addCheckbox(y, moment.label, function() return ns.db.moments[moment.key] ~= false end,
			function(on) ns.db.moments[moment.key] = on end)
		local x = -16
		for i = #moment.pools, 1, -1 do
			local pool = moment.pools[i]
			local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
			button:SetSize(74, 20)
			button:SetPoint("TOPRIGHT", x, y - 2)
			button:SetText(pool.label)
			button:SetScript("OnClick", function()
				showPool(pool.key, #moment.pools > 1 and (moment.label .. ": " .. pool.label) or moment.label)
			end)
			x = x - 76
		end
		y = y - 26
	end

	editorTitle = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	editorTitle:SetPoint("TOPLEFT", 18, y - 10)
	editorTitle:SetWidth(600)
	editorTitle:SetJustifyH("LEFT")

	local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 18, y - 28)
	scroll:SetPoint("BOTTOMRIGHT", -38, 44)
	local background = panel:CreateTexture(nil, "BACKGROUND")
	background:SetPoint("TOPLEFT", scroll, -4, 4)
	background:SetPoint("BOTTOMRIGHT", scroll, 4, -4)
	background:SetColorTexture(0, 0, 0, 0.4)

	editor = CreateFrame("EditBox", nil, scroll)
	editor:SetMultiLine(true)
	editor:SetAutoFocus(false)
	editor:SetFontObject("ChatFontNormal")
	editor:SetWidth(560)
	editor:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	scroll:SetScrollChild(editor)
	scroll:EnableMouse(true)
	scroll:SetScript("OnMouseDown", function() editor:SetFocus() end)

	local save = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	save:SetSize(110, 22)
	save:SetPoint("BOTTOMLEFT", 16, 12)
	save:SetText("Save phrases")

	local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	reset:SetSize(110, 22)
	reset:SetPoint("LEFT", save, "RIGHT", 6, 0)
	reset:SetText("Use defaults")

	status = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	status:SetPoint("LEFT", reset, "RIGHT", 10, 0)

	local function reload(message)
		editor:SetText(table.concat(ns.GetPhrases(currentPool), "\n"))
		editor:ClearFocus()
		status:SetText(message)
	end

	save:SetScript("OnClick", function()
		local kept, refused = ns.SetPhrases(currentPool, editor:GetText())
		if refused > 0 then
			reload("Phrases containing \"ding\" were left out: they'd set off other players' addons.")
		elseif kept == 0 then
			reload("Nothing to save, so the defaults are back.")
		else
			reload("Saved.")
		end
	end)
	reset:SetScript("OnClick", function()
		ns.db.phrases[currentPool] = nil
		reload("Defaults restored.")
	end)

	panel:SetScript("OnShow", function()
		for _, refresh in ipairs(refreshers) do refresh() end
		if not currentPool then showPool("groupHello", ns.MOMENT_BY_KEY.groupHello.label) end
	end)
	return panel
end

function ns.SetupOptions()
	if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
	category = Settings.RegisterCanvasLayoutCategory(buildPanel(), "Nice to be Nice")
	Settings.RegisterAddOnCategory(category)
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

function commands.debug()
	ns.db.debug = not ns.db.debug
	ns.Print("debug messages " .. (ns.db.debug and "on." or "off."))
end

function commands.status()
	ns.Print(ns.db.enabled and "on" or "off")
	for _, moment in ipairs(ns.MOMENTS) do
		print(("  %s: %s"):format(moment.key, ns.db.moments[moment.key] ~= false and "on" or "off"))
	end
end

-- Shows a phrase only to the player.
function commands.test(word)
	local moment = findMoment(word)
	if not moment then return ns.Print("use /ntbn test followed by one of: " .. momentNames()) end
	ns.Print("would say: " .. ns.PickPhrase(poolFor(moment), "Thrall"))
end

-- Really sends a phrase, through the same queue as the automatic ones.
function commands.say(word)
	local moment = findMoment(word)
	if not moment then return ns.Print("use /ntbn say followed by one of: " .. momentNames()) end
	if moment.guild and not IsInGuild() then return ns.Print("you're not in a guild.") end
	if not moment.guild and not IsInGroup() then return ns.Print("you're not in a group.") end
	ns.Say(moment.key, {
		where = moment.guild and "GUILD" or "GROUP", pool = poolFor(moment), forced = true,
	})
	ns.Print("on its way" .. (moment.guild and ", with a key press in a few seconds." or "."))
end

SLASH_NICETOBENICE1, SLASH_NICETOBENICE2 = "/ntbn", "/nicetobenice"
SlashCmdList.NICETOBENICE = function(input)
	local command, rest = input:lower():match("^%s*(%S*)%s*(.-)%s*$")
	if command == "" then
		if category then return Settings.OpenToCategory(category:GetID()) end
		command = "help"
	end
	if commands[command] then return commands[command](rest) end
	ns.Print("/ntbn opens the options. Also: /ntbn on, off, status, debug, test <moment>, say <moment>")
end
