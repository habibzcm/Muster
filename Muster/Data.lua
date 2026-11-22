-- Muster - data: the standard buffs, who casts them, who wants them.
local ADDON_NAME, ns = ...
local D = {}
ns.Data = D

D.QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Categories, in display order.
D.cats = {
    { key = "class",  title = "Class buffs",  sub = "Cast by your group" },
    { key = "prot",   title = "Protection",   sub = "Situational, for certain bosses" },
    { key = "cons",   title = "Consumables",  sub = "Everyone brings their own" },
    { key = "world",  title = "World buffs",  sub = "Picked up out in the world" },
    { key = "custom", title = "Your buffs",   sub = "Added by you" },
}
D.catByKey = {}
for i, c in ipairs(D.cats) do c.order = i; D.catByKey[c.key] = c end

-- Who needs a buff. Serializable keys so custom buffs can use them too.
D.wants = {
    { key = "all",      text = "Everyone",        short = "Everyone" },
    { key = "mana",     text = "Mana users",      short = "Mana" },
    { key = "physical", text = "Physical damage", short = "Physical" },
    { key = "melee",    text = "Melee",           short = "Melee" },
    { key = "tank",     text = "Tanks",           short = "Tanks" },
    { key = "healer",   text = "Healers",         short = "Healers" },
    { key = "caster",   text = "Casters",         short = "Casters" },
    { key = "classes",  text = "Pick classes",    short = "Classes" },
}
D.wantsText = {}
for _, w in ipairs(D.wants) do D.wantsText[w.key] = w.text end

local MANA     = { PRIEST = 1, MAGE = 1, WARLOCK = 1, DRUID = 1, SHAMAN = 1, PALADIN = 1, HUNTER = 1 }
local MELEE    = { WARRIOR = 1, ROGUE = 1, PALADIN = 1, DRUID = 1, SHAMAN = 1 }
local PHYSICAL = { WARRIOR = 1, ROGUE = 1, PALADIN = 1, DRUID = 1, SHAMAN = 1, HUNTER = 1 }
local CASTER   = { PRIEST = 1, MAGE = 1, WARLOCK = 1, DRUID = 1, SHAMAN = 1 }

-- Does member m want buff def d?
function D.Wants(m, d)
    local w = d.wants or "all"
    local cl, role = m.class or "", m.role or "NONE"
    if w == "all" then return true end
    if w == "mana" then
        if not MANA[cl] then return false end
        if cl == "DRUID" and role == "TANK" then return false end
        return true
    end
    if w == "melee" then
        if not MELEE[cl] then return false end
        if role == "HEALER" then return false end
        if role == "NONE" and (cl == "DRUID" or cl == "SHAMAN") then return true end
        return true
    end
    if w == "physical" then
        if not PHYSICAL[cl] then return false end
        return role ~= "HEALER"
    end
    if w == "caster" then
        if not CASTER[cl] then return false end
        return role ~= "TANK"
    end
    -- roles: trust assigned roles; if nobody in the group has one, fall back to the usual classes
    if w == "tank" then
        if role ~= "NONE" then return role == "TANK" end
        if ns.rolesKnown then return false end
        return cl == "WARRIOR"
    end
    if w == "healer" then
        if role ~= "NONE" then return role == "HEALER" end
        if ns.rolesKnown then return false end
        return cl == "PRIEST"
    end
    if w == "classes" then
        return d.classes and d.classes[cl] and true or false
    end
    return true
end

-- Built-in buffs.
--   ids: any rank; names: exact lowercase; prefixes: lowercase name starts with
--   from: classes that cast it (nil = self-serve); kind "count": needs one per caster (blessings)
D.builtin = {
    { key = "fort",   cat = "class", title = "Stamina", sub = "Power Word: Fortitude", from = { "PRIEST" },
      icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
      ids = { 1243, 1244, 1245, 2791, 10937, 10938, 25389, 21562, 21564, 25392 },
      names = { "power word: fortitude", "prayer of fortitude" } },
    { key = "spirit", cat = "class", title = "Spirit", sub = "Divine Spirit", from = { "PRIEST" }, wants = "mana",
      icon = "Interface\\Icons\\Spell_Holy_DivineSpirit",
      ids = { 14752, 14818, 14819, 27841, 25312, 27681, 32999 },
      names = { "divine spirit", "prayer of spirit" } },
    { key = "motw",   cat = "class", title = "Mark of the Wild", sub = "Stats, armor and resistances", from = { "DRUID" },
      icon = "Interface\\Icons\\Spell_Nature_Regeneration",
      ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 26990, 21849, 21850, 26991 },
      names = { "mark of the wild", "gift of the wild" } },
    { key = "int",    cat = "class", title = "Intellect", sub = "Arcane Intellect", from = { "MAGE" }, wants = "mana",
      icon = "Interface\\Icons\\Spell_Holy_MagicalSentry",
      ids = { 1459, 1460, 1461, 10156, 10157, 27126, 23028, 27127 },
      names = { "arcane intellect", "arcane brilliance" } },
    { key = "bless",  cat = "class", title = "Blessings", sub = "One from each Paladin", from = { "PALADIN" }, kind = "count", cap = 4,
      icon = "Interface\\Icons\\Spell_Magic_GreaterBlessingofKings",
      ids = { 20217, 25898, 19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916, 19742, 19850, 19852, 19853, 19854,
              25290, 25894, 25918, 19977, 19978, 19979, 25890, 20911, 20912, 20913, 20914, 25899 },
      prefixes = { "blessing of ", "greater blessing of " },
      exclude = { "blessing of protection", "blessing of freedom", "blessing of sacrifice", "blessing of salvation" } },
    { key = "bshout", cat = "class", title = "Battle Shout", sub = "Melee attack power", from = { "WARRIOR" }, wants = "melee",
      icon = "Interface\\Icons\\Ability_Warrior_BattleShout",
      ids = { 6673, 5242, 6192, 11549, 11550, 11551, 25289, 2048 }, names = { "battle shout" } },
    { key = "tsa",    cat = "class", title = "Trueshot Aura", sub = "Attack power, from a Hunter", from = { "HUNTER" }, wants = "physical",
      optional = true, icon = "Interface\\Icons\\Ability_TrueShot",
      ids = { 19506, 20905, 20906, 27066 }, names = { "trueshot aura" } },

    { key = "shadow", cat = "prot", title = "Shadow resistance", sub = "Shadow Protection", from = { "PRIEST" }, optional = true, off = true,
      icon = "Interface\\Icons\\Spell_Shadow_AntiShadow",
      ids = { 976, 10957, 10958, 25433, 27683, 39374 }, names = { "shadow protection", "prayer of shadow protection" } },
    { key = "thorns", cat = "prot", title = "Thorns", sub = "For tanks", from = { "DRUID" }, wants = "tank", optional = true, off = true,
      icon = "Interface\\Icons\\Spell_Nature_Thorns",
      ids = { 467, 782, 1075, 8914, 9756, 9910, 26992 }, names = { "thorns" } },
    { key = "amp",    cat = "prot", title = "Amplify or Dampen Magic", sub = "From a Mage", from = { "MAGE" }, optional = true, off = true,
      icon = "Interface\\Icons\\Spell_Holy_FlashHeal",
      names = { "amplify magic", "dampen magic" } },

    { key = "flask",  cat = "cons", title = "Flask or elixir", sub = "Flask, battle or guardian elixir", consumable = true,
      icon = "Interface\\Icons\\INV_Potion_97",
      prefixes = { "flask of ", "elixir of ", "greater elixir", "supreme power", "distilled wisdom", "greater arcane",
                   "mighty troll", "spirit of zanza", "major troll", "greater intellect", "gift of arthas" } },
    { key = "food",   cat = "cons", title = "Well Fed", sub = "Food buff", consumable = true,
      icon = "Interface\\Icons\\INV_Misc_Food_15",
      names = { "well fed", "increased stamina", "increased intellect", "increased agility", "mana regeneration" },
      prefixes = { "well fed" } },

    { key = "ony",    cat = "world", title = "Dragonslayer", sub = "Rallying Cry of the Dragonslayer", optional = true, off = true,
      icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", ids = { 22888 }, names = { "rallying cry of the dragonslayer" } },
    { key = "zg",     cat = "world", title = "Spirit of Zandalar", sub = "Zul'Gurub heart", optional = true, off = true,
      icon = "Interface\\Icons\\Ability_Creature_Poison_05", ids = { 24425 }, names = { "spirit of zandalar" } },
    { key = "song",   cat = "world", title = "Songflower", sub = "Songflower Serenade", optional = true, off = true,
      icon = "Interface\\Icons\\Spell_Holy_MindVision", ids = { 15366 }, names = { "songflower serenade" } },
    { key = "wcb",    cat = "world", title = "Warchief's Blessing", sub = "Rend head, Orgrimmar", optional = true, off = true,
      icon = "Interface\\Icons\\Spell_Arcane_TeleportOrgrimmar", ids = { 16609 }, names = { "warchief's blessing" } },
    { key = "dmt",    cat = "world", title = "Dire Maul buffs", sub = "Fengus, Mol'dar, Slip'kik", optional = true, off = true,
      icon = "Interface\\Icons\\Spell_Nature_UnyeildingStamina", ids = { 22817, 22818, 22820 },
      names = { "fengus' ferocity", "mol'dar's moxie", "slip'kik's savvy" } },
    { key = "dmf",    cat = "world", title = "Darkmoon Faire", sub = "Sayge's Dark Fortune", optional = true, off = true,
      icon = "Interface\\Icons\\INV_Misc_Orb_02", prefixes = { "sayge's dark fortune" } },
}

D.classes = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
D.classNames = {
    WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid", DEATHKNIGHT = "Death Knight",
}
D.classColors = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
    ROGUE = { 1.00, 0.96, 0.41 }, PRIEST = { 0.95, 0.95, 0.95 }, SHAMAN = { 0.00, 0.44, 0.87 },
    MAGE = { 0.41, 0.80, 0.94 }, WARLOCK = { 0.58, 0.51, 0.79 }, DRUID = { 1.00, 0.49, 0.04 },
    DEATHKNIGHT = { 0.77, 0.12, 0.23 },
}
D.classIcons = {
    WARRIOR = "Interface\\Icons\\INV_Sword_27", PALADIN = "Interface\\Icons\\INV_Hammer_01",
    HUNTER = "Interface\\Icons\\INV_Weapon_Bow_07", ROGUE = "Interface\\Icons\\INV_ThrowingKnife_04",
    PRIEST = "Interface\\Icons\\INV_Staff_30", SHAMAN = "Interface\\Icons\\Spell_Nature_BloodLust",
    MAGE = "Interface\\Icons\\INV_Staff_13", WARLOCK = "Interface\\Icons\\Spell_Nature_FaerieFire",
    DRUID = "Interface\\Icons\\Ability_Druid_Maul",
}
D.roleOrder = { TANK = 1, HEALER = 2, DAMAGER = 3, NONE = 4 }
D.roleText = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage", NONE = "" }
