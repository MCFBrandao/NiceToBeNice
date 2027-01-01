local _, ns = ...

-- Built-in phrases. {name} becomes the player's name; when no name is known,
-- only phrases without {name} are used.
--
-- Guild phrases must never contain "ding": two players running the addon would
-- keep congratulating each other. The options panel enforces this as well.
ns.DEFAULT_PHRASES = {
	guildMorning = {
		"good morning all", "morning everyone", "morning guild :)",
		"hey all, good morning", "morning! hope everyone's doing well",
	},
	guildAfternoon = {
		"good afternoon all", "afternoon everyone", "hey guild, good afternoon",
		"afternoon all :)", "hi all, hope the day's going well",
	},
	guildEvening = {
		"good evening all", "evening everyone", "evening guild :)",
		"hey all, good evening", "hi all, hope you had a good day",
	},
	guildNight = {
		"hey all, late one tonight", "hi night owls", "hey everyone :)",
		"hello to whoever's still up", "hi all",
	},
	groupHello = {
		"hi", "hey", "howdy", "hi all", "hey everyone", "hello :)", "heya", "hey hey",
	},
	groupWelcome = {
		"welcome {name}", "hey {name}", "hi {name}, welcome", "howdy {name}",
		"welcome!", "hey, welcome :)", "hi there, welcome",
	},
	wipe = {
		"no worries, we got this", "all good, next one's ours", "close one, let's go again",
		"happens to the best of us", "unlucky, we'll get it", "well, the floor needed cleaning anyway",
		"shake it off, we got this",
	},
	resurrect = {
		"thanks for the rez {name}", "ty for the rez {name}", "back in action, thanks {name}",
		"thanks for the rez!", "ty for the rez :)", "much appreciated, the floor was cold",
	},
	lastBoss = {
		"gg all, thanks for the run", "GG!", "thanks for the group everyone", "gg, nice run",
		"ty all, great group", "good game all, that was fun", "thanks all, well played",
	},
	ding = {
		"grats {name}!", "gz {name}", "congrats {name} :)", "woo, grats {name}",
		"grats!", "gz!", "nice one, grats",
	},
	guildAchievement = {
		"grats {name}!", "nice one {name}", "gz {name} :)", "well done {name}",
		"grats!", "oh nice, gz",
	},
	guildWelcome = {
		"welcome {name}!", "welcome to the guild {name}", "hey {name}, welcome :)",
		"welcome aboard {name}", "welcome!", "hi and welcome :)",
	},
}

-- One entry per on/off switch, in the order the options window lists them.
--   text   the sentence next to the switch
--   aside  added after the example
--   named  whether its phrases can use {name}
--   pools  its lists of phrases, when it has more than one
ns.MOMENTS = {
	{ key = "groupHello", text = "When I join a group, say hi" },
	{ key = "groupWelcome", text = "When someone joins my group, welcome them", named = true },
	{ key = "wipe", text = "When the group wipes, cheer everyone up" },
	{ key = "resurrect", text = "When someone resurrects me, thank them", named = true,
		aside = " (or /thank, if they're not in my group)" },
	{ key = "lastBoss", text = "When the last boss dies, thank the group" },
	{ key = "guildHello", text = "When I log in, greet the guild (every 4 hours at most)", guild = true,
		pools = {
			{ key = "guildMorning", label = "Morning" }, { key = "guildAfternoon", label = "Afternoon" },
			{ key = "guildEvening", label = "Evening" }, { key = "guildNight", label = "Night" },
		} },
	{ key = "ding", text = "When a guildmate says \"ding\", congratulate them", guild = true, named = true },
	{ key = "guildAchievement", text = "When a guildmate earns an achievement, congratulate them", guild = true, named = true },
	{ key = "guildWelcome", text = "When someone joins the guild, welcome them", guild = true, named = true },
}

ns.MOMENT_BY_KEY, ns.GUILD_POOLS = {}, {}
for _, moment in ipairs(ns.MOMENTS) do
	moment.pools = moment.pools or { { key = moment.key } }
	ns.MOMENT_BY_KEY[moment.key] = moment
	for _, pool in ipairs(moment.pools) do
		if moment.guild then ns.GUILD_POOLS[pool.key] = true end
	end
end
