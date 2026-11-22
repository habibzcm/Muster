# Muster

A group buff checker for **WoW Forever** dungeons and raids. Between pulls it shows who is missing which buff, which class should cast it, and what is about to run out.

Download it from CurseForge, or grab this repo and copy the `Muster` folder into `World of Warcraft\_forever_\Interface\AddOns\`.

## What it does

- **Check tab:** a readiness score, your group laid out like raid frames, and one card per class saying what it has to hand out and to whom
- **Roster tab:** every player against every tracked buff, with timers, sorting, role filters and party groups in raids
- **Tracking tab:** switch buffs on and off, or add your own by name or spell ID and choose who needs them
- Buffs nobody in the group can cast are set aside instead of counted as missing
- Paladin blessings are counted per Paladin, so a player with two Paladins needs two blessings
- Post who needs what to party or raid chat, start a ready check, and keep an eye on the group with a small floating status badge

Type `/muster` in game to open it.

## Limits

Muster reads buffs out of combat and between pulls. It pauses during fights and updates as soon as the fight ends. Flasks, elixirs, food and world buffs are matched by their English names.

## Found a bug, or have an idea?

Open an [issue](../../issues). For bugs it helps to include your Muster version and the output of `/muster diag`.

## Credits

The interface uses the [Inter](https://rsms.me/inter/) font (SIL OFL) and [Tabler Icons](https://tabler.io/icons) (MIT). Their licenses are in `Muster/media`.

## License

MIT, see [LICENSE](LICENSE).
