local ADDON, ns = ...

ns.ADDON = ADDON
ns.handlers = {}

local frame = CreateFrame("Frame")
ns.frame = frame

-- Adds a handler for a game event. Events this client does not know are skipped,
-- because registering one raises an error.
function ns.On(event, handler)
	local list = ns.handlers[event]
	if not list then
		if not pcall(frame.RegisterEvent, frame, event) then return false end
		list = {}
		ns.handlers[event] = list
	end
	list[#list + 1] = handler
	return true
end

frame:SetScript("OnEvent", function(_, event, ...)
	for _, handler in ipairs(ns.handlers[event] or {}) do handler(...) end
end)

-- Forever hides some values from addons ("secret" values). Comparing one raises
-- an error, so everything read from the game goes through here first.
function ns.Clean(value)
	if issecretvalue and issecretvalue(value) then return nil end
	return value
end

function ns.Print(text)
	print("|cff7fd5ffNice to be Nice:|r " .. text)
end

function ns.Debug(text)
	if ns.db and ns.db.debug then ns.Print("|cff999999" .. text .. "|r") end
end

-- Characters in Forever have a first and a last name. UnitName returns them as
-- two values, while chat and other events give one text, such as "Ann Smith".

function ns.FirstName(name)
	return name and name:match("^[^%-%s]+")
end

-- One spelling for every form, to compare names: "Ann Smith", "Ann-Smith" and
-- "Ann Smith-Realm" all become "Ann Smith".
function ns.NameKey(name, lastName)
	if lastName and lastName ~= "" then name = name .. " " .. lastName end
	local first, last = name:match("^([^%-%s]+)[%-%s]+([^%-%s]+)")
	return first and (first .. " " .. last) or name
end

function ns.IsMe(name)
	local first, last = UnitName("player")
	first, last = ns.Clean(first), ns.Clean(last)
	if not name or not first then return false end
	return name == first or ns.NameKey(name) == ns.NameKey(first, last)
end

local QUIET_SECONDS = 60 * 60

-- When quiet mode ends, or nil when it is off. Saved, so it survives a login.
function ns.QuietUntil()
	local quietUntil = ns.db.quietUntil
	return quietUntil and time() < quietUntil and quietUntil or nil
end

function ns.SetQuiet(on)
	ns.db.quietUntil = on and time() + QUIET_SECONDS or nil
end

function ns.IsEnabled(momentKey)
	return ns.db.enabled and not ns.QuietUntil() and ns.db.moments[momentKey] ~= false
end

-- Phrases -------------------------------------------------------------------

function ns.GetPhrases(poolKey)
	return ns.db.phrases[poolKey] or ns.DEFAULT_PHRASES[poolKey]
end

-- "ding" as a word, also when stretched ("diiing", "dinggg") or "dinged".
function ns.SaysDing(text)
	text = text:gsub("|H.-|h.-|h", " "):lower()
	return text:find("%f[%a]di+ng+%f[%A]") ~= nil or text:find("%f[%a]dinged%f[%A]") ~= nil
end

-- Saves edited phrases, one per line. Returns how many were kept, and how many
-- were refused because they would set off other copies of the addon.
function ns.SetPhrases(poolKey, text)
	local kept, refused = {}, 0
	for line in text:gmatch("[^\r\n]+") do
		line = line:gsub("|", ""):match("^%s*(.-)%s*$")
		if line ~= "" then
			if ns.GUILD_POOLS[poolKey] and ns.SaysDing(line) then
				refused = refused + 1
			else
				kept[#kept + 1] = line
			end
		end
	end
	ns.db.phrases[poolKey] = #kept > 0 and kept or nil
	return #kept, refused
end

local lastPhrase = {}

-- A random phrase from the pool, never the same one twice in a row.
function ns.PickPhrase(poolKey, name)
	local usable, fresh = {}, {}
	for _, phrase in ipairs(ns.GetPhrases(poolKey)) do
		if name or not phrase:find("{name}", 1, true) then usable[#usable + 1] = phrase end
	end
	if #usable == 0 then -- every phrase needs a name and there is none
		for _, phrase in ipairs(ns.GetPhrases(poolKey)) do
			local plain = phrase:gsub("[, ]*{name}", ""):match("^%s*(.-)%s*$")
			if plain ~= "" then usable[#usable + 1] = plain end
		end
	end
	for _, phrase in ipairs(usable) do
		if phrase ~= lastPhrase[poolKey] then fresh[#fresh + 1] = phrase end
	end
	if #fresh == 0 then fresh = usable end
	if #fresh == 0 then return nil end
	local phrase = fresh[math.random(#fresh)]
	lastPhrase[poolKey] = phrase
	-- A function, so that a "%" in a name is not read as a pattern.
	return (phrase:gsub("{name}", function() return name or "" end))
end

-- Saved settings ------------------------------------------------------------

ns.On("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	NiceToBeNiceDB = NiceToBeNiceDB or {}
	local db = NiceToBeNiceDB
	if db.enabled == nil then db.enabled = true end
	db.moments = db.moments or {} -- [moment] = false when switched off
	db.phrases = db.phrases or {} -- [pool] = list, only when edited
	db.greeted = db.greeted or {} -- [guild] = when it was last greeted, from time()
	ns.db = db
	if ns.SetupOptions then ns.SetupOptions() end
end)
