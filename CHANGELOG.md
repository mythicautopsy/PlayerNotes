# Changelog

## 1.5.0
- New: shared guild database, on by default. Everyone in your guild who uses PlayerNotes builds one combined database together: ratings (with who gave them), notes, and player details (level, race, class, guild, last seen).
- You can catch up from any guildmate who's online, so you get everyone's ratings even when the person who made them is offline.
- Guild ratings show as their own line next to yours (for example "Guild: ✓ 2  ✗ 1") on tooltips, in the group reminder and in the note window.
- New "Guild database" view in the notes list, with details filled in from guildmates.
- New ratings share their note by default; untick "Share my note with guild" to keep one private. Notes you wrote before this update stay private.
- Ratings about your own guildmates are never shared.
- Syncing only happens outside instances and combat, and only sends what's new.
- New commands: `/pn share` (turn sharing off or on), `/pn sharenotes`, `/pn sync`.
- Ratings are now just good or bad. The neutral rating is gone: old neutral ratings become "not rated", and their notes are kept.
- Redesigned notes list: tabs for All, Good, Bad and Guild database (each with a count), sortable columns (click a header), class icons, striped rows, wider Guild and Note columns, "Last seen" shown as "Today", "3d ago" and so on, and a message when a view is empty.
- PlayerNotes now only keeps players you've rated. Unrated players are removed once, and grouping no longer records people you haven't rated.
- Guildmates are no longer kept in PlayerNotes. Anyone on your guild roster, or whose saved guild is yours, is removed from your notes and the guild database, isn't recorded when you group, and can't be rated.

## 1.4.2
- Fixed: guildmates and friends were still getting reminders and tooltip lines. PlayerNotes now recognises them by name from your guild roster and friends lists (including Battle.net), with a guild-name check as a backup.
- New `/pn check`: shows whether your target counts as a friend or guildmate.

## 1.4.1
- Friends and guildmates no longer get PlayerNotes lines on their tooltips.
- No reminder (chat message, on-screen warning or sound) when a friend or guildmate joins your group.
- `/pn friends` now turns the rating window, tooltips and reminders back on for them.

## 1.4.0
- Friends (including Battle.net friends) and guildmates no longer appear in the "Rate your group" window. If your whole group is friends or guildmates, the window doesn't open.
- New command `/pn friends` to show them in the window again.
- You can still rate anyone by right-clicking them and choosing "Add player note".

## 1.3.1
- First stable release, confirmed working in WoW Forever.
