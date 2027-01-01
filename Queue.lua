local ADDON, ns = ...

-- Every message goes through this queue, which decides when it may be sent.
--  * Each message waits a short random time and there is a gap between messages.
--  * Forever refuses addon chat during boss fights ("chat lockdown"), so
--    messages wait until it ends.
--  * Forever refuses guild chat that an addon sends without a key press, so
--    guild messages go out with the player's next key press.
--  * A message that waited too long is dropped: a late "hi" is worse than none.

local MIN_GAP = 2
local MIN_DELAY, MAX_DELAY = 2, 5

local queue = {}
ns.queue = queue
local lastSentAt = -MIN_GAP
local lastSent -- kept briefly, in case the game reports it as blocked
local ticker, keyFrame

local function groupChannel()
	if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end

local function inLockdown()
	local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
	return check ~= nil and check() == true
end

local function sendChat(text, chatType)
	local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
	send(text, chatType)
end

-- One of the game's own emotes, such as /thank, aimed at a player. Forever asks
-- for a key press for /say, /yell and written emotes, but not for these.
local function performEmote(emote, target)
	local perform = C_ChatInfo and C_ChatInfo.PerformEmote or DoEmote
	perform(emote, target)
end

local function channelFor(entry)
	if entry.where == "GUILD" then return IsInGuild() and "GUILD" or nil end
	if entry.where == "EMOTE" then return "EMOTE" end
	return groupChannel()
end

local function removeAt(index)
	return table.remove(queue, index)
end

local function dropExpired(now)
	for i = #queue, 1, -1 do
		if now >= queue[i].expiresAt then
			ns.Debug("dropped, waited too long: " .. queue[i].moment)
			removeAt(i)
		end
	end
end

local function sendAt(index)
	local entry = removeAt(index)
	local channel = channelFor(entry)
	if not channel or not (entry.forced or ns.IsEnabled(entry.moment)) then return end
	local text
	if entry.emote then
		text = entry.emote .. " " .. entry.target
	else
		local pool = type(entry.pool) == "function" and entry.pool() or entry.pool
		text = ns.PickPhrase(pool, entry.name)
		if not text then return end
	end
	lastSentAt = GetTime()
	lastSent = entry
	entry.sentAt = lastSentAt
	ns.Debug(("sending to %s: %s"):format(channel, text))
	if entry.emote then
		performEmote(entry.emote, entry.target)
	else
		sendChat(text:sub(1, 255), channel)
	end
	if entry.onSent then
		-- A refused message is only reported afterwards, so wait before counting it.
		C_Timer.After(1.5, function()
			if not entry.blocked then entry.onSent() end
		end)
	end
end

-- Sends the first message that is due. fromKey says that a key press is behind
-- this call, which is the only time that guild messages may go out.
local function process(fromKey)
	local now = GetTime()
	dropExpired(now)
	if now - lastSentAt < MIN_GAP or inLockdown() then return end
	for i, entry in ipairs(queue) do
		if now >= entry.readyAt and (entry.needsKey or false) == fromKey then
			sendAt(i)
			return
		end
	end
end

local function wantsKey()
	local now = GetTime()
	for _, entry in ipairs(queue) do
		if entry.needsKey and now >= entry.readyAt then return true end
	end
	return false
end

-- The key listener passes every key on to the game. That setting can't be
-- changed in combat, so the listener isn't created until combat is over:
-- without it, the frame would swallow the player's keys.
local function updateKeyFrame()
	local wanted = wantsKey()
	if not keyFrame then
		if not wanted or InCombatLockdown() then return end
		keyFrame = CreateFrame("Frame", nil, UIParent)
		keyFrame:Hide()
		keyFrame:SetPropagateKeyboardInput(true)
		keyFrame:EnableKeyboard(true)
		keyFrame:SetScript("OnKeyDown", function() process(true) end)
	end
	keyFrame:SetShown(wanted)
end

local function tick()
	process(false)
	updateKeyFrame()
	if #queue == 0 and ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function enqueue(entry)
	queue[#queue + 1] = entry
	ticker = ticker or C_Timer.NewTicker(0.5, tick)
end

-- options: where ("GROUP", "GUILD" or "EMOTE"), pool and name, or emote and target,
-- keepFor (seconds until it is dropped), notBefore, forced, onSent
function ns.Say(moment, options)
	if not (options.forced or ns.IsEnabled(moment)) then return end
	local now = GetTime()
	local ready = now + MIN_DELAY + math.random() * (MAX_DELAY - MIN_DELAY)
	local entry = {
		moment = moment,
		where = options.where,
		pool = options.pool or moment,
		name = options.name,
		emote = options.emote,
		target = options.target,
		forced = options.forced,
		onSent = options.onSent,
		needsKey = options.where == "GUILD",
		readyAt = math.max(ready, options.notBefore or 0),
	}
	entry.expiresAt = entry.readyAt + (options.keepFor or 120)
	enqueue(entry)
	ns.Debug("queued: " .. moment)
	return entry
end

function ns.FindQueued(moment)
	for _, entry in ipairs(queue) do
		if entry.moment == moment then return entry end
	end
end

-- Messages meant for a group the player has left must not reach the next one.
function ns.ClearGroupMessages()
	for i = #queue, 1, -1 do
		if queue[i].where == "GROUP" then removeAt(i) end
	end
end

-- The game reports a refused message here, not as an error. Try it once more,
-- this time with a key press.
ns.On("ADDON_ACTION_BLOCKED", function(addon)
	local entry = lastSent
	if addon ~= ADDON or not entry or GetTime() - entry.sentAt > 1 then return end
	lastSent = nil
	entry.blocked = true
	ns.Debug("the game refused the message: " .. entry.moment)
	if entry.retried then return end
	local again = {}
	for key, value in pairs(entry) do again[key] = value end
	again.blocked, again.retried, again.needsKey = nil, true, true
	again.readyAt = GetTime() + MIN_GAP
	enqueue(again)
end)
