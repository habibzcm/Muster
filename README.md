# Muster

A group buff checker for **WoW Forever** dungeons and raids. Between pulls it shows who is missing which buff, which class should cast it, and what is about to run out, and lets you hand out your own buffs with a click.

Download it from CurseForge, or grab this repo and copy the `Muster` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## What it does

- **Check tab:** a readiness score, your group laid out like raid frames, and one card per class saying what it has to hand out and to whom
- **Roster tab:** every player against every tracked buff, with timers, sorting, role filters and party groups in raids
- **Tracking tab:** switch buffs on and off, or add your own by name or spell ID and choose who needs them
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

## Limits

Muster reads buffs, and casts them, out of combat and between pulls. It pauses during fights and updates as soon as the fight ends. Flasks, elixirs, food and world buffs are matched by their English names.

## Found a bug, or have an idea?

Open an [issue](../../issues). For bugs it helps to include your Muster version and the output of `/muster diag`.

## Credits

The interface uses the [Inter](https://rsms.me/inter/) font (SIL OFL) and [Tabler Icons](https://tabler.io/icons) (MIT). Their licenses are in `Muster/media`.

## License

MIT, see [LICENSE](LICENSE).
