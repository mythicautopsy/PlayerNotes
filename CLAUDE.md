# PlayerNotes

Shared WoW Forever rules: ../CLAUDE.md (if present locally).

Rate players (good / bad, no neutral since 1.5.0, + note up to 150 chars), get warned
when they group with you again, and rate your group after a dungeon.

## Files
- `PlayerNotes.toc`, `PlayerNotes.lua` (~1,000 lines, one file, sections marked
  with `-----` banners: ratings, DB, tooltips, menus, minimap button, notes
  list, feedback window, slash, events).

## SavedVariables `PlayerNotesDB` (account-wide)
- `players[Name-Realm]` — rating, note, level/race/class/guild, group count,
  last seen (time/place), dungeon history (keep last 15 runs).
- `settings` — `autoFeedback`, `raidWarning`, `skipFriends`, `share`,
  `shareNotesDefault` (all default true), `trackAll` (default false since 1.5.0;
  `unratedRemoved` = one-time removal of unrated players), `shareMigrated`, `neutralRemoved`
  (old rating 0 -> nil on first load), plus minimap settings.
  `players[*].shareNote` = true/false per rating (nil = use shareNotesDefault; notes
  from before 1.5.0 were set to false on first load).
- `guild[Name-Realm]` = { name, by = { [raterKey] = { r, t, n, who, at } },
  info = { level, classFile, race, guild, seen, at } } — the shared guild database.
  `guildNewest[peerKey]` = peer's newest `at` already fetched; `deleted[key]` = when
  you deleted your rating; `guildDeleted["key|rater"]` = relayed deletions.
- Player keys are always `Name-Realm`; never build a key from a secret value.

## Behaviour to keep
- "Dungeon finished" = leave the instance alive, or the group breaks up while
  inside, AND (a boss died OR 10+ minutes inside). Release-spirit doesn't count.
- Details unreadable in combat are skipped and filled in on PLAYER_REGEN_ENABLED.
- Bad-rated players trigger a warning sound.
- Only rated players are kept in `players`.
- Guildmates are never kept (on roster OR saved `guild` == your guild): PurgeGuildmates runs after each roster rebuild
  (removes them from `players` and `guild`), CheckGroup doesn't record them, the
  editor and right-click menu refuse them, the rating window always skips them.
- Notes list: tabs (All / Good / Bad / Guild database) with counts, sortable headers
  (COLS ids: rating, name, level, guild, note, dungeon, seen), class icons, stripes.
- Friends (incl. Battle.net) and guildmates are left out of the rating window,
  tooltips and group reminders (`skipFriends`, `/pn friends`); if everyone is,
  the rating window doesn't open. Their data is still recorded. Detection is
  by name (cached guild roster + friends + Battle.net game accounts), then
  guild-name compare, then unit APIs; `/pn check` shows the result for target.
- Shared guild database (on by default, `/pn share`): prefix `PlayerNotes`, v2
  messages `H~2~newestAt`, `Q~2~since` (whisper), `B~2~Rater~Name,r,t^...`,
  `N~2~Rater~Name~t~note`, `I~2~Name~lvl~CLASS~race~guild~seen`, `D~2~Rater~Name~t`.
  Copies relay everything they know (own + received), filtered by the sender's
  local `at` clock, so you can catch up from anyone online. Whispers accepted only
  from the guild roster (re-read roster + retry once if unknown). Never store or
  send ratings about guildmates. Nothing sent in instances/combat (queue, 0.75s
  pacing, 5s backoff). Guild ratings always shown separately from your own.
  Tested with a texlua simulation (texluac -p for syntax).
- Entry points: right-click menu "Add player note", `/pn`, minimap button,
  addon compartment (`PlayerNotes_OnCompartmentClick`).

## Slash: `/pn`, `/playernotes` — add, feedback, list, print, delete, track,
friends, check, share, sharenotes, sync, auto, warn, minimap, help.
CHANGELOG.md: one `## <version>` section per release.
