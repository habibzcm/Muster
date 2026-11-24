# Muster

A group buff checker for **WoW Forever** dungeons and raids. Between pulls it shows who is missing which buff, which class should cast it, and what is about to run out, and lets you hand out your own buffs with a click.

Download it from CurseForge, or grab this repo and copy the `Muster` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## What it does

- **Check tab:** a readiness score, your group laid out like raid frames, and one card per class saying what it has to hand out and to whom
- **Roster tab:** every player against every tracked buff, with timers, sorting, role filters and party groups in raids
- **Tracking tab:** switch buffs on and off, or add your own by name or spell ID and choose who needs them
- **Uptime tab:** how well every buff was kept up over a dungeon or raid, per player, per buff and per buffer, for boss fights, all fights or the whole run
- Buffs nobody in the group can cast are set aside instead of counted as missing
- Paladin blessings are counted per Paladin, so a player with two Paladins needs two blessings
- Post who needs what to party or raid chat, start a ready check, and keep an eye on the group with a small floating status badge

Type `/muster` in game to open it.

## Click to cast

Muster can cast your own buffs for you, one click per cast:

- **Click a name** on your class's card on the Check tab, or a missing buff tile in the Roster, to cast that buff on them. **Shift-click** casts the group version on their party (Prayer of Fortitude, Arcane Brilliance, Gift of the Wild, Greater Blessings). **Right-click** shows all of their buffs.
- **Party / Group buttons** on each of your buffs cast the group version on the party missing it most. Shouts and auras get a **Cast** button.
- **Buff next:** set a key in Settings. Each press buffs the next player who needs one of your buffs, tanks first, and switches to the group version when three or more in a party need it. Works with the window closed.
- **Ranks:** Priests, Mages, Druids and Paladins can choose which rank of each buff they cast. Players too low level for your best rank automatically get the best rank they can receive.
- **Paladins** choose which blessing tanks, healers, casters and physical damage dealers get. If someone already has it from another Paladin, you give your next one.
- A short message confirms each cast or says why it failed, like "Jimi is out of range" or "No Sacred Candle".

Casting switches itself off during combat. The Muster window stays free to close and move at all times.

## Uptime

Muster records every dungeon and raid by itself. Open the **Uptime** tab (or type `/muster uptime`) to see:

- **Group uptime** and a line per buff: how much of the time it was up, how often it fell off and how fast it came back.
- **Players:** a heat map of every player against every buff. Hover a cell for details, including who cast it last.
- **Buffers:** each caster's record, with a Top buffer.
- **Boss fights, In combat, Whole run:** switch between them, or pick a single boss pull (kills and wipes are both kept).

Seconds only count when they're fair: the player needs the buff, someone in the group can cast it, and the player is alive, online and in sight. Finished runs stay in history, and **Post uptime** sends a short summary to chat. `/muster uptime start` records an open-world session by hand.

## Limits

The Check and Roster tabs, and casting, work out of combat and between pulls: they pause during fights and update as soon as the fight ends. Uptime keeps measuring during fights. The game hides some buff details then, so a buff that was up when the fight started counts as up until it runs out, and the tab says when fight numbers are partly estimated. Flasks, elixirs, food and world buffs are matched by their English names.

## Found a bug, or have an idea?

Open an [issue](../../issues). For bugs it helps to include your Muster version and the output of `/muster diag`.

## Credits

The interface uses the [Inter](https://rsms.me/inter/) font (SIL OFL) and [Tabler Icons](https://tabler.io/icons) (MIT). Their licenses are in `Muster/media`.

## License

MIT, see [LICENSE](LICENSE).
