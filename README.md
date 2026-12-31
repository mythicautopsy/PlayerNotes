# PlayerNotes

**Rate the players you group with and get reminded when you meet them again.** Made for WoW Forever.

Had a great tank? A healer who rage-quit after one wipe? Give them a green tick or a red X, add a short note, and PlayerNotes will tell you the next time they join your group.

A simpler take on "I Will Remember You": no setup, no options maze.

## Features

- **Rate anyone in three clicks.** Right-click a player (party frame, target, or their name in chat) and choose **Add player note**. Pick good or bad and type a short note (up to 150 characters).
- **Reminders when you group again.** When a player you've rated joins your group, you get a chat message and a big on-screen warning with your rating and note. Bad ratings also play a warning sound.
- **Rate your group after a dungeon.** When you finish a dungeon, a "Rate your group" window lists everyone from the run, including people who left partway. Pick an icon and add a note for whoever you like, then save.
- **Friends and guildmates are left out.** People on your friends list (including Battle.net friends) and members of your guild don't appear in the rating window, don't get PlayerNotes lines on their tooltips and don't trigger a reminder when they join your group. If your whole group is friends or guildmates, the rating window doesn't open at all. You can still rate them by right-clicking, and `/pn friends` turns all of this back on for them.
- **Shared guild database.** Everyone in your guild who uses PlayerNotes builds one database together: ratings, who gave them, notes, and player details (level, race, class, guild, last seen). It syncs on its own, and you can catch up from any guildmate who's online. Guild ratings show as their own line next to yours ("Guild: 2 good, 1 bad") on tooltips, in the group reminder and in the note window, and the notes list has a "Guild database" view. New ratings share their note unless you untick "Share my note with guild"; notes written before this feature stay private. Your guildmates aren't kept in PlayerNotes at all: they can't be rated, aren't recorded, and anyone already saved is removed when they're in your guild. Type `/pn share` to turn sharing off.
- **Player details.** For everyone you rate, PlayerNotes keeps their level, race, class, guild, how many times you've grouped together, and when and where you last saw them. Only rated players are kept.
- **Dungeon history.** Remembers which dungeons you've run with each player, with the date and bosses killed (last 15 runs per player).
- **Notes list.** Tabs switch between All, Good, Bad and the whole Guild database, each with a count. Click a column header to sort (name, level, guild, note, last dungeon, last seen), search by name, guild, note or dungeon, and click any row to edit. Class icons and coloured names make it easy to scan.
- **Tooltips.** Hovering over a player shows your rating, note, how often you've grouped and your last dungeon together.
- **Minimap button.** Left-click opens your notes, right-click rates your current group, drag to move it.
- Notes are shared by all characters on your account.

### When does a dungeon count as finished?

WoW Forever has no end-of-dungeon screen, so PlayerNotes treats a run as finished when you **leave the dungeon alive** or **the group breaks up while you're inside**, as long as at least one boss died or you were inside for 10+ minutes. Dying and releasing your spirit doesn't count.

You can always open the window yourself with `/pn feedback`.

## Commands

| Command | What it does |
| --- | --- |
| `/pn` | Note for your target, or open your notes list if you have no player targeted |
| `/pn add Name-Realm` | Add or edit a note for a player |
| `/pn feedback` | Rate your current group (or your last dungeon group) |
| `/pn list` | Open your notes list |
| `/pn print` | Print all notes to chat |
| `/pn delete Name-Realm` | Remove a player |
| `/pn friends` | Show or hide friends and guildmates in the rating window, tooltips and reminders (hidden by default) |
| `/pn share` | Turn the shared guild database on or off (on by default) |
| `/pn sharenotes` | Whether new ratings share their note by default (yes by default) |
| `/pn sync` | Catch up with online guildmates now |
| `/pn check` | Check whether your target counts as a friend or guildmate |
| `/pn auto` | Turn the automatic after-dungeon window on or off |
| `/pn warn` | Turn the big on-screen reminder on or off |
| `/pn minimap` | Show or hide the minimap button |
| `/pn help` | List commands |

`/playernotes` works anywhere `/pn` does.

## Install

1. Fully quit WoW. A `/reload` isn't enough for a newly installed addon.
2. Unzip into `World of Warcraft\_forever_\Interface\AddOns\`. You should end up with `AddOns\PlayerNotes\PlayerNotes.toc` (not a `PlayerNotes` folder inside another `PlayerNotes` folder).
3. Start WoW Forever and make sure PlayerNotes is ticked on the AddOns screen.

Or install it with the CurseForge app.

## Author

Created by MythicAutopsy @ The Monsoon Brigade (Alliance PVE Server)

Interested in joining Singapore's Largest WoW Forever Community? Join our Discord here: https://discord.gg/WsKde39nX4
