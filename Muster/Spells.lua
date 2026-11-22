-- Muster - the spells behind each buff: which class casts it, single and group versions, ranks and reagents.
-- Ranks are { spellID, level learned }. Casting the top rank always goes by name (the game picks your best);
-- a lower rank goes by spell ID and is only used when the player asks for it or the target is too low level.
local ADDON_NAME, ns = ...
local SP = {}
ns.Spells = SP

SP.REAGENT_NAMES = {
    [17020] = "Arcane Powder", [17028] = "Holy Candle", [17029] = "Sacred Candle",
    [17021] = "Wild Berries", [17026] = "Wild Thornroot", [21177] = "Symbol of Kings",
}

-- buff key -> how to cast it
SP.byDef = {
    fort = { class = "PRIEST",
        single = { name = "Power Word: Fortitude", ranks = { { 1243, 1 }, { 1244, 12 }, { 1245, 24 }, { 2791, 36 }, { 10937, 48 }, { 10938, 60 } } },
        group = { name = "Prayer of Fortitude", reagent = 17029 } },
    spirit = { class = "PRIEST",
        single = { name = "Divine Spirit", ranks = { { 14752, 30 }, { 14818, 40 }, { 14819, 50 }, { 27841, 60 } } },
        group = { name = "Prayer of Spirit", reagent = 17029 } },
    shadow = { class = "PRIEST",
        single = { name = "Shadow Protection", ranks = { { 976, 30 }, { 10957, 42 }, { 10958, 56 } } },
        group = { name = "Prayer of Shadow Protection", reagent = 17029 } },
    int = { class = "MAGE",
        single = { name = "Arcane Intellect", ranks = { { 1459, 1 }, { 1460, 14 }, { 1461, 28 }, { 10156, 42 }, { 10157, 56 } } },
        group = { name = "Arcane Brilliance", reagent = 17020 } },
    amp = { class = "MAGE",
        single = { name = "Amplify Magic", ranks = { { 1008, 18 }, { 8455, 30 }, { 10169, 42 }, { 10170, 54 } } } },
    motw = { class = "DRUID",
        single = { name = "Mark of the Wild", ranks = { { 1126, 1 }, { 5232, 10 }, { 6756, 20 }, { 5234, 30 }, { 8907, 40 }, { 9884, 50 }, { 9885, 60 } } },
        group = { name = "Gift of the Wild", reagent = 17026, reagentLow = 17021 } },
    thorns = { class = "DRUID",
        single = { name = "Thorns", ranks = { { 467, 6 }, { 782, 14 }, { 1075, 24 }, { 8914, 34 }, { 9756, 44 }, { 9910, 54 } } } },
    bshout = { class = "WARRIOR", self = { name = "Battle Shout" } },
    tsa = { class = "HUNTER", self = { name = "Trueshot Aura" } },
    bless = { class = "PALADIN", blessing = true },
}

-- Paladin blessings. Salvation is gone in WoW Forever.
SP.BLESSINGS = {
    { key = "might",  text = "Might",
      single = { name = "Blessing of Might", ranks = { { 19740, 4 }, { 19834, 12 }, { 19835, 22 }, { 19836, 32 }, { 19837, 42 }, { 19838, 52 }, { 25291, 60 } } },
      group = { name = "Greater Blessing of Might", reagent = 21177 } },
    { key = "wisdom", text = "Wisdom",
      single = { name = "Blessing of Wisdom", ranks = { { 19742, 14 }, { 19850, 24 }, { 19852, 34 }, { 19853, 44 }, { 19854, 54 }, { 25290, 60 } } },
      group = { name = "Greater Blessing of Wisdom", reagent = 21177 } },
    { key = "kings",  text = "Kings",
      single = { name = "Blessing of Kings", ranks = { { 20217, 20 } } },
      group = { name = "Greater Blessing of Kings", reagent = 21177 } },
    { key = "light",  text = "Light",
      single = { name = "Blessing of Light", ranks = { { 19977, 40 }, { 19978, 50 }, { 19979, 60 } } },
      group = { name = "Greater Blessing of Light", reagent = 21177 } },
    { key = "sanct",  text = "Sanctuary",
      single = { name = "Blessing of Sanctuary", ranks = { { 20911, 30 }, { 20912, 40 }, { 20913, 50 }, { 20914, 60 } } },
      group = { name = "Greater Blessing of Sanctuary", reagent = 21177 } },
}
SP.blessByKey = {}
for _, b in ipairs(SP.BLESSINGS) do SP.blessByKey[b.key] = b end

-- default blessing per kind of player; the player can change these in Settings
SP.BLESS_ROLES = {
    { key = "tank",     text = "Tanks",           default = "kings" },
    { key = "healer",   text = "Healers",         default = "wisdom" },
    { key = "caster",   text = "Casters",         default = "wisdom" },
    { key = "physical", text = "Physical damage", default = "might" },
}
-- used when the first choice is taken or unknown
SP.BLESS_FALLBACK = { kings = 1, might = 2, wisdom = 3, light = 4, sanct = 5 }

-- What kind of player is this, for blessings?
local PHYS = { WARRIOR = 1, ROGUE = 1, HUNTER = 1 }
function SP.BlessRole(m)
    local r = m.role or "NONE"
    if r == "TANK" then return "tank" end
    if r == "HEALER" then return "healer" end
    if r == "NONE" and not ns.rolesKnown and m.class == "WARRIOR" then return "physical" end
    if PHYS[m.class or ""] then return "physical" end
    if m.class == "PALADIN" or m.class == "DRUID" or m.class == "SHAMAN" then
        return r == "DAMAGER" and "physical" or "caster"
    end
    return "caster"
end
