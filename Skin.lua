local ADDON, ns = ...

-- Makes the options window follow EllesmereUI for players who use it: its panels
-- and buttons, and the accent color and font chosen there. This only calls the
-- skinning functions EllesmereUI offers to other addons, and ships none of its
-- code, art or fonts:
-- https://github.com/EllesmereGaming/EllesmereUI/blob/main/SKINNING_API.md
-- Without EllesmereUI the window keeps the game's own look and font.

local GREY = 0.6

local function skinOptions(S)
	local parts = ns.optionParts

	-- EllesmereUI leaves the text on buttons alone. Buttons switch between font
	-- objects as the mouse moves over them, so they get font objects of their own.
	local buttonFont = CreateFont("NiceToBeNiceButtonFont")
	local chosenFont = CreateFont("NiceToBeNiceChosenFont")
	local editorFont = CreateFont("NiceToBeNiceEditorFont")

	local function setButtonFont(button, font)
		button:SetNormalFontObject(font)
		button:SetHighlightFontObject(font)
	end

	-- The chosen time of day is written in the accent color.
	function ns.StyleTab(tab)
		setButtonFont(tab, tab.chosen and chosenFont or buttonFont)
	end

	-- Runs again when the player changes the accent color or theme.
	local function applyLooks()
		local r, g, b = S.GetAccentColor()
		local path, outline = S.GetFont()
		buttonFont:SetFont(path, 12, outline or "")
		buttonFont:SetTextColor(1, 1, 1)
		chosenFont:SetFont(path, 12, outline or "")
		chosenFont:SetTextColor(r, g, b)
		editorFont:SetFont(path, 14, outline or "")
		editorFont:SetTextColor(1, 1, 1)
		for _, label in ipairs(parts.labels) do
			if label.font:find("Normal") then -- titles
				S.Font(label.text, r, g, b)
			elseif label.font:find("Disable") then -- examples
				S.Font(label.text, GREY, GREY, GREY)
			else
				S.Font(label.text, 1, 1, 1)
			end
		end
		parts.refresh() -- greys out the messages that are off
	end

	S.Panel(parts.panel)
	S.Panel(parts.box, { inset = true })
	parts.background:Hide()
	for _, box in ipairs(parts.checkboxes) do S.Checkbox(box) end
	for _, button in ipairs(parts.buttons) do
		S.Button(button)
		setButtonFont(button, buttonFont)
	end
	if parts.scroll.ScrollBar then S.ScrollBar(parts.scroll.ScrollBar) end
	parts.editor:SetFontObject(editorFont)
	applyLooks()
	S.OnLooksChanged(applyLooks)
end

function ns.SetupSkin()
	if EllesmereUI and EllesmereUI.RegisterSkin then
		EllesmereUI.RegisterSkin(ADDON, skinOptions)
	end
end
