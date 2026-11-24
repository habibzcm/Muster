# Muster

## 0.6.0-beta
- **New Uptime tab: how well buffs were kept up.** Muster records every dungeon and raid by itself and shows, for each buff, how much of the time it was actually up - for boss fights, all fights, or the whole run, in plain words: "Buffs were up 97% of the time during fights."
  - **Group uptime ring** and a line per buff with its percentage, how often it fell off and how fast it came back.
  - **Players:** a heat map of every player against every buff (green 95%+, amber 80%+, red below). Hover a cell for time up, time missing, drops, rebuff time and who cast it last. Lowest first, or by name.
  - **Buffers:** each caster's record - how well their buffs stayed up on the players they buffed, players covered, drops and average rebuff time - with a Top buffer.
  - **Boss fights:** every pull is kept on its own (kills and wipes), so you can look at a single fight.
  - **Fair numbers:** a second only counts when the player needs the buff, someone in the group can cast it, and the player is alive, online and in sight. Blessings count per Paladin. Buffs nobody cast are listed apart instead of pulling the number down. Death isn't a drop.
  - **History:** finished runs are kept (15 by default) to look back at, and coming back within 30 minutes (corpse run, repairs) continues the same run. Start a session by hand for world bosses.
  - **Post uptime** sends a short summary to chat: each buff, the lowest players and the top buffer.
  - **Buffs during fights:** WoW Forever hides some buff details during fights. A buff that was up when the fight started counts as up until it runs out (or the player dies), and buffs are recognised by ID when their name is hidden, so fights never show buffs falling off that didn't. Between pulls everything is read directly. The tab says when fight numbers are partly estimated.
- Settings: a new Uptime card (record in dungeons and raids, include consumables, runs to keep, clear history).
- Commands: `/muster uptime` opens the tab; `/muster uptime start | stop | post`.
- The header tabs are slightly narrower to make room for the new tab, and the line under the title no longer runs into them.

## 0.5.0-beta
- Click to cast: click a name on your own class's card, or a buff tile in the Roster or the player panel, to cast that buff on them. Shift-click casts the group version on their party (Prayer of Fortitude, Arcane Brilliance, Gift of the Wild, Greater Blessings). Right-click shows all of their buffs.
- A "Party" or "Group N" button on each of your buffs casts the group version on the party missing it most; shouts and auras get a "Cast" button.
- Buff next: bind a key in Settings. Each press buffs the next player who needs one of your buffs, tanks first, and uses the group version when 3 or more in a party need it. Works with the window closed.
- Ranks: choose which rank of each buff you cast, and by default players too low level for your best rank get the best one they can receive. If your class can't cast lower ranks, Muster notices and sticks to your best rank.
- Paladins: choose which blessing tanks, healers, casters and physical damage dealers get. If someone already has it from another Paladin, you give your next one.
- Clear feedback: a short message when a cast lands or fails ("Jimi is out of range", "No Sacred Candle").
- Safe in combat: casting switches itself off when a fight starts and the window stays free to close and move.
- Blessing of Salvation is gone from WoW Forever, so Muster no longer looks for it.
- Buffs nobody in the group can cast now show as grey tiles in the Roster and player panel, not red, matching the counts.
- A caster who dies between pulls still counts as able to cast their buff, so the readiness score no longer jumps while they wait for a resurrect. Offline casters don't count.
- Settings: the Ranks card shows for every class, and explains when your class always casts its best rank.

## 0.4.1
- Settings no longer shows the "What Muster can read" diagnostics card. The same numbers are still available with /muster diag.
- A real logo: a war banner with two rally chevrons. Shown in the window header and as the addon's icon in the AddOns list.

## 0.4.0
- The window can be resized: drag the grip in the bottom-right corner (920x600 up to 1600x1100). Every tab reflows to the new size, the Tracking grid goes to four columns on wide windows, and the size is remembered. Reset positions in Settings also resets the size.
- Dark theme: neutral charcoal throughout. Colour is now used only where it means something (green, amber and red for status, and class colours). Light primary buttons, a raised dark tab with an underline, a monochrome logo, no coloured background glows.
- The readiness ring takes the status colour (green, amber or red).
- Esc closes the top thing first: the add-buff dialog, then the player drawer, then a dropdown, and only then the window.
- Polish: a short fade when switching tabs, a press effect on buttons, a draggable scrollbar that lights up on hover, switches turn green when on, quieter focus rings, compact header buttons on narrow windows.

## 0.3.0
- Fixed: a Lua error in groups ("attempt to perform boolean test on local 'checked'"). The game now hides some unit information from addons in groups; every unit lookup is now read safely.
- New interface, built from scratch:
  - A header with tabs (Check, Roster, Tracking, Settings) and Post and Ready check buttons, instead of a sidebar.
  - Check tab: a readiness ring with missing, running out and away counts; the group laid out like raid frames (big cards in a party, one column per group in a raid); then one card per class saying what it has to hand out and to whom. Buffs already covered collapse into a single line. Running out, coverage and "nobody here can cast" sit on the right.
  - Tracking tab: buffs as a grid of tiles with switches, grouped by section, plus an "Add your own buff" tile.
  - Add a buff in a focused dialog: name or spell ID with a live preview, dropdowns for who needs it and where it shows, class picker when needed, extra options tucked under "More options".
  - Player details open in a drawer that slides in from the right.
  - Roster: section labels over the buff columns, class strip on each row, party headers in raids.
  - Look: gradient glass panels, coloured glows, gradient buttons and tabs, dropdowns instead of rows of buttons.

## 0.2.0
- New Overview: a between-pulls checklist. Buffs are grouped by the class that casts them (Priest, Druid, Mage, Paladin, Warrior...), listing exactly who still needs each one. Plus a "Bring your own" card for flasks, food and world buffs, a "Nobody here can cast" card, a Running out list with timers, and coverage bars.
- Stat tiles: players fully buffed, buffs to hand out, running out, and who is offline, dead or out of range.
- Paladin blessings are counted properly: each player needs one blessing per Paladin in the group (up to four), and shows 1/2 when partly covered.
- New Buffs page: switch any buff on or off, per section, and add your own buffs by name or spell ID. You choose who needs them (everyone, mana users, melee, physical, tanks, healers, casters, or specific classes), the section, exact or "starts with" matching, and whether they count toward readiness. Edit or delete them any time.
- Track a buff straight from a player: open them in the Roster and press + next to any of their buffs.
- New built-in buffs: Amplify/Dampen Magic, and world buffs (Dragonslayer, Zandalar, Songflower, Warchief's Blessing, Dire Maul, Darkmoon Faire), off by default.
- Roster: class icons, role, party and level under each name, role filter, "Needs something" filter, click a buff icon in the header to see who lacks it, raid party grouping with "x of 5 ready", sort by clicking the headers, buff timers and blessing counts on tiles, a tooltip on every tile.
- Player panel: what they need, every tracked buff, and every buff they have with time left and who cast it.
- Settings: separate warning times for class buffs and consumables, where Post sends (auto, party, raid, say, only me), preview before posting, pill only in dungeons and raids, window size, reset positions.
- Ready check button for leaders and assistants.
- Roles: uses assigned roles; if nobody has one, falls back to class.
- Look: rounded icons, soft window shadow and glow, cleaner cards, segmented controls, focus rings on inputs.

## 0.1.0
- First version.
