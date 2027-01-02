# Changelog

## 0.1.6

- Emotes first: when the players are near enough to see it, the addon now uses one of the game's emotes right away (/wave, /thank, /congratulate, /cheer or /applaud) and says nothing in chat.
- Chat messages are for when no emote is possible: nobody is near, the message is for the guild, or the group wiped.
- Guild, party, raid and instance messages now wait a random 7 to 13 seconds.
- A group member who levels up and also says "ding" in guild chat is congratulated once, not twice.

## 0.1.5

- New: thanks whoever summons you, with the /thank emote.
- New: congratulates group members who level up, without them having to say "ding".
- New: quiet mode. One click in the options, or /ntbn quiet, stops all messages for an hour.
- Noticing that you were resurrected no longer hooks the game's accept button, which could cause trouble in Forever.

## 0.1.4

- If a player outside your group resurrects you, the addon now uses the /thank emote on them instead of a whisper.
- Hellos and welcomes are shorter and more low-key, and no longer address "everyone" or "all".
- Welcomes no longer say the player's name, and other messages use the first name only. You can still add {name} to any welcome.
- Fixed the addon not recognizing you and your group members by their first and last names. It could congratulate you on your own "ding".

## 0.1.3

- If you use EllesmereUI, the options window now matches it, with your accent color and your font. You can turn that off for this addon in EllesmereUI's own options.

## 0.1.2

- New, simpler options window. Every message is now one sentence with an on/off switch and an example of what it says.
- "Change words" opens a separate page for that message only. Your changes are saved as you type.

## 0.1.1

- The guild hello now waits 4 hours before it can be said again, instead of once per calendar day.
  Logging in this morning and again tonight greets your guild both times. A /reload never counts as a login.

## 0.1.0

First version, for World of Warcraft: Forever. It is an early version that has
not been fully tested in the game yet, so please report anything that looks off.

- Says hello to your guild when you log in, by time of day, once a day.
- Says hi when you join a group, and welcomes players who join later.
- Encourages the group after a wipe, and thanks it when the last boss dies.
- Thanks whoever resurrects you.
- Congratulates guildmates who say "ding" or earn an achievement, and welcomes new guild members.
- Every message has its own on/off switch and phrases you can edit.
