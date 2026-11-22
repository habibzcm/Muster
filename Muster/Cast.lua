-- Muster - click to cast.
--
-- How it stays safe:
--   * One invisible protected button (MusterCastButton) does every click-cast. When you hover a castable
--     name or tile it moves over it and loads that spell and player; when you leave, it unloads and hides.
--   * It sits on UIParent and is never anchored to Muster's window, so the window stays free to open, close
--     and move in combat.
--   * A secure state driver wipes its spells and hides it the moment combat starts, without any of our code.
--   * Before each click it checks the target is still the player you hovered.
--   * "Buff next" is a second protected button (MusterNextButton) you can bind to a key.
local ADDON_NAME, ns = ...
local W, D, SP = ns.W, ns.Data, ns.Spells
local C = W.C
local Cast = {}
ns.Cast = Cast

local NEXT_BINDING = "CLICK MusterNextButton:LeftButton"
Cast.NEXT_BINDING = NEXT_BINDING
_G.BINDING_HEADER_MUSTER = "Muster"
_G["BINDING_NAME_" .. NEXT_BINDING] = "Buff next"

local btn, nextBtn, hl, armed, pending
local recent = {}          -- [name..key] = time a buff was just cast, so Buff next doesn't repeat it
local function Now() return GetTime() end
local function InCombat() return InCombatLockdown and InCombatLockdown() end

local myClass
function Cast.MyClass()
    if not myClass then local _, c = UnitClass("player"); myClass = c end
    return myClass
end

---------------------------------------------------------------------------
-- Spell queries (all guarded: anything hidden or missing just reads as "unknown")
---------------------------------------------------------------------------
local function Plain(v) return ns.plain(v) end

-- The spell ID the game would cast for this name, or nil if you don't know it.
local function KnownName(name)
    if not name then return nil end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" and info.spellID then return Plain(info.spellID) or true end
    end
    if GetSpellInfo then
        local ok, n, _, _, _, _, _, id = pcall(GetSpellInfo, name)
        if ok and n then return Plain(id) or true end
    end
    return nil
end
Cast.KnownName = KnownName

local function KnownID(id)
    for _, fn in ipairs({ IsPlayerSpell, IsSpellKnown, C_SpellBook and C_SpellBook.IsSpellKnown }) do
        if fn then
            local ok, v = pcall(fn, id)
            if ok and Plain(v) == true then return true end
        end
    end
    return false
end

-- index of your best rank in our table, or nil when we can't tell
function Cast.TopRank(single)
    if not single or not single.ranks then return nil end
    for i = #single.ranks, 1, -1 do
        if KnownID(single.ranks[i][1]) then return i end
    end
    local id = KnownName(single.name)
    if type(id) == "number" then
        for i, r in ipairs(single.ranks) do if r[1] == id then return i end end
    end
    return nil
end

function Cast.ItemCount(id)
    if not id then return 0 end
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, id)
        if ok and type(Plain(n)) == "number" then return n end
    end
    if GetItemCount then
        local ok, n = pcall(GetItemCount, id)
        if ok and type(Plain(n)) == "number" then return n end
    end
    return 0
end

-- true / false / nil (unknown)
function Cast.InRange(spell, unit)
    if not spell or not unit then return nil end
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, v = pcall(C_Spell.IsSpellInRange, spell, unit)
        v = ok and Plain(v)
        if v == true or v == false then return v end
        if v == 1 then return true elseif v == 0 then return false end
    end
    return nil
end

-- your resource, by power type
local POWER = { [0] = "mana", [1] = "rage", [2] = "focus", [3] = "energy" }
function Cast.PowerName()
    local t = UnitPowerType and ns.Safe(UnitPowerType, "player")
    return POWER[t or 0] or "mana"
end

-- returns a short reason ("Not enough rage") or nil
function Cast.NoMana(spell)
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, usable, noMana = pcall(C_Spell.IsSpellUsable, spell)
        if ok and Plain(usable) == false and Plain(noMana) == true then
            local p = Cast.PowerName()
            if p == "rage" then return "Not enough rage (Bloodrage gives you some)" end
            return "Not enough " .. p
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Planning: what a click on this player would cast
---------------------------------------------------------------------------
-- Pick the rank to cast on this player: your setting, lowered if they are too low level for it.
function Cast.Single(prefKey, single, m)
    local out = { spell = single.name, text = single.name }
    if ns.db.noDownrank[Cast.MyClass()] or not single.ranks then return out end
    local top = Cast.TopRank(single)
    if not top then return out end
    local want = top
    local pick = ns.db.ranks[prefKey]
    if pick and pick > 0 and pick < top then want = pick end
    local lvl = m and type(m.level) == "number" and m.level > 0 and m.level or nil
    if ns.db.autoRank and lvl then
        while want > 1 and single.ranks[want][2] - 10 > lvl do want = want - 1 end
    end
    if want ~= top then
        out.spell = single.ranks[want][1]
        out.byId = true
        out.text = single.name .. " (Rank " .. want .. ")"
        if not (pick and pick == want) and lvl then out.note = "Rank " .. want .. ": " .. m.name .. " is level " .. lvl end
    end
    return out
end

-- Which blessing this player should get from you.
function Cast.PickBlessing(m, refreshOnly)
    local me = UnitName("player")
    local has, mine = {}, nil
    for _, a in ipairs(m.auras or {}) do
        local n = a.name and a.name:lower()
        if n then
            for _, b in ipairs(SP.BLESSINGS) do
                if n == b.single.name:lower() or n == b.group.name:lower() then
                    has[b.key] = true
                    if a.srcName == me or a.src == "player" then mine = b end
                end
            end
        end
    end
    if refreshOnly then return mine end
    local role = SP.BlessRole(m)
    local order = { ns.db.blessPref[role] }
    local rest = {}
    for k in pairs(SP.BLESS_FALLBACK) do rest[#rest + 1] = k end
    table.sort(rest, function(a, b) return SP.BLESS_FALLBACK[a] < SP.BLESS_FALLBACK[b] end)
    for _, k in ipairs(rest) do order[#order + 1] = k end
    for _, k in ipairs(order) do
        local b = SP.blessByKey[k]
        if b and not has[k] and KnownName(b.single.name) then return b end
    end
    return mine   -- they have everything you could give: refresh yours
end

local function Group(group)
    local reagent = group.reagent
    if group.reagentLow and (UnitLevel("player") or 60) < 60 then reagent = group.reagentLow end
    local n = Cast.ItemCount(reagent)
    local out = { spell = group.name, text = group.name, reagent = reagent, count = n }
    if reagent and n == 0 then out.block = "No " .. (SP.REAGENT_NAMES[reagent] or "reagent") end
    return out
end

-- Returns a plan for clicking this buff on this player (m may be nil for self buffs), or nil.
function Cast.Plan(def, m, opts)
    if not ns.db.castEnabled or not def then return nil end
    local info = SP.byDef[def.key]
    if not info or info.class ~= Cast.MyClass() then return nil end
    opts = opts or {}
    local plan = { def = def, m = m, key = def.key .. ":" .. (m and m.name or "-") .. (opts.groupOnly and ":g" or "") }
    if info.self then
        if not KnownName(info.self.name) then return nil end
        plan.single = { spell = info.self.name, text = info.self.name, self = true }
        plan.groupOnly = false
        return plan
    end
    if not m then return nil end
    local single, group, prefKey = info.single, info.group, def.key
    if info.blessing then
        local s = ns.StateOf(m, def)
        local b = Cast.PickBlessing(m, s == "soon")
        if not b then return nil end
        single, group, prefKey = b.single, b.group, "bless:" .. b.key
        plan.blessing = b
    end
    if not KnownName(single.name) then return nil end
    plan.single = Cast.Single(prefKey, single, m)
    if group and KnownName(group.name) then plan.group = Group(group) end
    plan.groupOnly = opts.groupOnly and plan.group ~= nil
    if not m.online then plan.block = m.name .. " is offline"
    elseif m.dead then plan.block = m.name .. " is dead" end
    return plan
end

-- Can this player be clicked for this buff right now (used to mark chips and tiles)?
function Cast.Castable(def, m)
    if not ns.db.castEnabled or not def then return false end
    local info = SP.byDef[def.key]
    if not info or info.class ~= Cast.MyClass() then return false end
    if info.self then return KnownName(info.self.name) ~= nil end
    if not m or not m.online or m.dead then return false end
    local s = ns.StateOf(m, def)
    return s == "missing" or s == "partial" or s == "soon"
end

---------------------------------------------------------------------------
-- Feedback
---------------------------------------------------------------------------
local function Toast(text, col)
    if ns.UI and ns.UI.Toast then ns.UI.Toast(text, col) else ns.Print(text) end
end
Cast.Toast = Toast

local function Friendly(msg, p)
    if type(msg) ~= "string" then return nil end
    local who = p and p.m and p.m.name
    local l = msg:lower()
    if who and (l:find("range") or l:find("too far")) then return who .. " is out of range" end
    if who and l:find("line of sight") then return "You can't see " .. who end
    if l:find("more powerful") then return (who and (who .. " already has a stronger version") or "A stronger version is already active") end
    return msg
end

---------------------------------------------------------------------------
-- The protected buttons
---------------------------------------------------------------------------
local SNIPPET = [[
    if newstate == "fight" then
        self:SetAttribute("type1", nil)
        self:SetAttribute("shift-type1", nil)
        self:SetAttribute("type", nil)
        self:Hide()
        local n = self:GetFrameRef("next")
        if n then n:SetAttribute("type", nil) end
    end
]]

local function ClickMode(b)
    local down = GetCVar and GetCVar("ActionButtonUseKeyDown") == "1"
    if b.clickDown ~= down then
        b:RegisterForClicks(down and "AnyDown" or "AnyUp")
        b.clickDown = down
    end
end

local function Record(p, group)
    if not p then return end
    local s = group and p.group or p.single
    pending = { plan = p, group = group, t = Now(), byId = s and s.byId, text = s and s.text }
end

local function Build()
    if btn then return true end
    if InCombat() then return false end
    btn = CreateFrame("Button", "MusterCastButton", UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    btn:SetFrameStrata("DIALOG")
    btn:SetFrameLevel(40)
    btn:Hide()
    ClickMode(btn)
    btn:EnableMouseWheel(true)

    nextBtn = CreateFrame("Button", "MusterNextButton", UIParent, "SecureActionButtonTemplate")
    nextBtn:SetSize(1, 1)
    nextBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
    nextBtn:SetAlpha(0)
    ClickMode(nextBtn)

    btn:SetFrameRef("next", nextBtn)
    btn:SetAttribute("_onstate-fight", SNIPPET)
    if RegisterStateDriver then RegisterStateDriver(btn, "fight", "[combat] fight; peace") end

    -- hover look: a soft lift over whatever you're about to cast on
    hl = CreateFrame("Frame", nil, UIParent)
    hl.fill = W.Round(hl, { 1, 1, 1 }, 6, "OVERLAY")
    hl.fill:SetColor({ 1, 1, 1 }, 0.13)
    hl:Hide()

    -- check the target is still who you hovered; then remember the cast for feedback
    btn:SetScript("PreClick", function(self, button)
        if InCombat() or not armed then return end
        local p = armed.plan
        if button ~= "LeftButton" then return end
        local shift = IsShiftKeyDown and IsShiftKeyDown()
        local unit = p.m and p.m.unit
        if unit and not (p.single and p.single.self) then
            local nm = ns.Safe(UnitName, unit)
            if nm and nm ~= p.m.name then
                self:SetAttribute("type1", nil); self:SetAttribute("shift-type1", nil)
                armed.cancelled = true
                Toast("The group changed. Hover " .. p.m.name .. " again.", C.warn)
                return
            end
        end
        local useGroup = p.groupOnly or (shift and p.group ~= nil)
        if p.block then Toast(p.block, C.bad); return end
        if shift and not p.groupOnly and not p.group then
            Toast("You don't know a group version of " .. (p.single and p.single.text or "this"), C.sec); return
        end
        if useGroup and p.group and p.group.block then Toast(p.group.block, C.bad); return end
        Record(p, useGroup)
    end)
    btn:SetScript("PostClick", function(self, button)
        if not armed then return end
        local p = armed.plan
        if button == "RightButton" and p.m and ns.UI and ns.UI.ShowPlayer then
            Cast.Disarm()
            ns.UI.ShowPlayer(p.m)
            return
        end
        if armed.cancelled and not InCombat() then
            local o = armed.owner
            Cast.Disarm()
            if o and o:IsVisible() then Cast.Hover(o) end
        end
    end)
    btn:SetScript("OnEnter", function() if armed then Cast.Tooltip(btn, armed.plan) end end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
        Cast.Disarm()
    end)
    btn:SetScript("OnMouseWheel", function(_, d)
        local target = armed and armed.wheel
        Cast.Disarm()
        if target then
            local fn = target:GetScript("OnMouseWheel")
            if fn then fn(target, d) end
        end
    end)

    nextBtn:SetScript("PreClick", function(self)
        if InCombat() then return end
        local p = self.plan
        if not p then return end
        local unit = p.m and p.m.unit
        if unit and not (p.single and p.single.self) then
            local nm = ns.Safe(UnitName, unit)
            if nm and nm ~= p.m.name then
                self:SetAttribute("type", nil)
                Toast("The group changed. Press again.", C.warn)
                return
            end
        end
        Record(p, self.useGroup)
    end)
    nextBtn:SetScript("PostClick", function(self)
        if InCombat() then Toast("Buff next is off during combat.", C.warn); return end
        if not self.plan then Toast(self.why or "Everyone has your buffs.", C.good) end
    end)
    return true
end
Cast.Build = Build

---------------------------------------------------------------------------
-- Hover: bind a frame to a buff and player, then arm on hover
---------------------------------------------------------------------------
local owners = setmetatable({}, { __mode = "k" })

-- Called while drawing: marks a chip, tile or button as castable. Returns true if it is.
function Cast.Bind(owner, def, m, opts)
    owners[owner] = true
    if def and Cast.Castable(def, m) then
        owner.castDef, owner.castM, owner.castOpts = def, m, opts
        owner.castKey = def.key .. ":" .. (m and m.name or "-") .. (opts and opts.groupOnly and ":g" or "")
        return true
    end
    owner.castDef, owner.castM, owner.castOpts, owner.castKey = nil, nil, nil, nil
    return false
end

-- Called from the owner's OnEnter. Arms the button over it; returns true if it did.
function Cast.Hover(owner)
    if InCombat() or not owner.castDef then return false end
    local plan = Cast.Plan(owner.castDef, owner.castM, owner.castOpts)
    if not plan then return false end
    return Cast.Arm(owner, plan, owner.castOpts and owner.castOpts.wheel)
end

local function SetSpell(prefix, s, unit)
    btn:SetAttribute(prefix .. "type1", s and "spell" or "none")
    btn:SetAttribute(prefix .. "spell1", s and s.spell or nil)
    btn:SetAttribute(prefix .. "unit1", (s and not s.self) and unit or nil)
end

function Cast.Arm(owner, plan, wheel)
    if InCombat() or not plan or not Build() then return false end
    local l, b = owner:GetLeft(), owner:GetBottom()
    local w, h = owner:GetWidth(), owner:GetHeight()
    if not l or not b or not w or w <= 0 then return false end
    local s = (owner:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    ClickMode(btn)
    btn:ClearAllPoints()
    btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, b * s)
    btn:SetSize(w * s, h * s)
    local unit = plan.m and plan.m.unit
    local ok = not plan.block
    if plan.groupOnly then
        SetSpell("", ok and plan.group and not plan.group.block and plan.group or nil, unit)
        SetSpell("shift-", ok and plan.group and not plan.group.block and plan.group or nil, unit)
    else
        SetSpell("", ok and plan.single or nil, unit)
        SetSpell("shift-", ok and plan.group and not plan.group.block and plan.group or nil, unit)
    end
    armed = { owner = owner, plan = plan, wheel = wheel, key = owner.castKey }
    hl:ClearAllPoints()
    hl:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, b * s)
    hl:SetSize(w * s, h * s)
    hl:SetFrameStrata("DIALOG")
    hl:SetFrameLevel(39)
    hl:Show()
    btn:Show()
    if owner:IsMouseOver() ~= false then Cast.Tooltip(btn, plan) end
    return true
end

function Cast.Disarm()
    if hl then hl:Hide() end
    if not btn or InCombat() then armed = nil; return end
    if armed then GameTooltip:Hide() end
    btn:Hide()
    btn:ClearAllPoints()
    armed = nil
end

function Cast.Armed() return armed end

-- After the window redraws: keep the button over the same player, or re-arm whatever is under the mouse.
function Cast.Revalidate()
    if InCombat() or not btn then return end
    if armed then
        local o = armed.owner
        if not o:IsVisible() or o.castKey ~= armed.key then
            Cast.Disarm()
        else
            local plan = Cast.Plan(o.castDef, o.castM, o.castOpts)
            if plan then Cast.Arm(o, plan, armed.wheel) else Cast.Disarm() end
            return
        end
    end
    for o in pairs(owners) do
        if o.castDef and o:IsVisible() and o:IsMouseOver() then
            if Cast.Hover(o) then return end
        end
    end
end

---------------------------------------------------------------------------
-- Tooltip for an armed button
---------------------------------------------------------------------------
function Cast.Tooltip(owner, p)
    if not p then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local who = p.m and p.m.name
    local s = p.groupOnly and p.group or p.single
    GameTooltip:SetText((s and s.text or "?") .. ((who and not (p.single and p.single.self)) and ("  ›  " .. who) or ""), 1, 1, 1)
    local function L(t, c) c = c or C.sec; GameTooltip:AddLine(t, c[1], c[2], c[3], true) end
    if p.block then L(p.block, C.bad) end
    if p.groupOnly then
        L("Click: " .. p.group.text .. " on " .. who .. "'s party", C.text2)
    elseif p.single.self then
        L("Click: cast it. It reaches your whole party.", C.text2)
    else
        L("Click: cast on " .. (who or "them"), C.text2)
        if p.single.note then L(p.single.note, C.muted) end
        if p.group then
            if p.group.block then L("Shift-click: " .. p.group.text .. " (" .. p.group.block:lower() .. ")", C.bad)
            else L("Shift-click: " .. p.group.text .. " on their party", C.text2) end
        end
        if p.m then L("Right-click: all of " .. who .. "'s buffs", C.muted) end
    end
    if p.group and p.group.reagent and not p.group.block then
        L((SP.REAGENT_NAMES[p.group.reagent] or "Reagent") .. ": " .. p.group.count, C.muted)
    end
    local spell = s and s.spell
    if p.m and spell and not (p.single and p.single.self) and Cast.InRange(spell, p.m.unit) == false then L(who .. " is out of range", C.warn) end
    local short = spell and Cast.NoMana(spell)
    if short then L(short, C.warn) end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Buff next
---------------------------------------------------------------------------
local ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3, NONE = 3 }

local function PartyMissing(card, m)
    local n = 0
    for _, x in ipairs(card.missing) do
        if not ns.snap.raid or (x.group or 1) == (m.group or 1) then n = n + 1 end
    end
    return n
end

function Cast.NextPlan()
    if not ns.db.castEnabled then return nil, nil, "Click to cast is off." end
    local snap = ns.snap
    if not snap or not snap.cards then return nil end
    local best, bestScore, useGroup
    for _, c in ipairs(snap.cards) do
        local info = SP.byDef[c.def.key]
        if info and info.class == Cast.MyClass() and c.provided then
            if info.self then
                if c.todo > 0 or #c.soon > 0 then
                    local plan = Cast.Plan(c.def, nil)
                    if plan and not recent["-" .. c.def.key] then
                        local score = 100 + c.def.order
                        if not bestScore or score < bestScore then best, bestScore, useGroup = plan, score, false end
                    end
                end
            else
                local list = {}
                for _, m in ipairs(c.missing) do list[#list + 1] = { m = m, w = 0 } end
                for _, m in ipairs(c.partial) do list[#list + 1] = { m = m, w = 1 } end
                for _, s in ipairs(c.soon) do list[#list + 1] = { m = s.m, w = 2 } end
                for _, it in ipairs(list) do
                    local m = it.m
                    if not recent[m.name .. c.def.key] and m.online and not m.dead then
                        local plan = Cast.Plan(c.def, m)
                        if plan and not plan.block and Cast.InRange(plan.single.spell, m.unit) ~= false then
                            local score = it.w * 1000 + (ROLE_RANK[m.role] or 3) * 100 + c.def.order
                            if not bestScore or score < bestScore then
                                local grp = false
                                if ns.db.preferGroup and plan.group and not plan.group.block and (IsInGroup and IsInGroup())
                                    and PartyMissing(c, m) >= 3 then grp = true end
                                best, bestScore, useGroup = plan, score, grp
                            end
                        end
                    end
                end
            end
        end
    end
    return best, useGroup
end

function Cast.UpdateNext()
    if InCombat() or not Build() then return end
    local plan, useGroup, why = Cast.NextPlan()
    nextBtn.plan, nextBtn.useGroup, nextBtn.why = plan, useGroup, why
    ClickMode(nextBtn)
    if plan then
        local s = useGroup and plan.group or plan.single
        nextBtn:SetAttribute("type", "spell")
        nextBtn:SetAttribute("spell", s.spell)
        nextBtn:SetAttribute("unit", (not s.self and plan.m) and plan.m.unit or nil)
    else
        nextBtn:SetAttribute("type", nil)
        nextBtn:SetAttribute("spell", nil)
        nextBtn:SetAttribute("unit", nil)
    end
end

function Cast.NextKey()
    if not GetBindingKey then return nil end
    local ok, k = pcall(GetBindingKey, NEXT_BINDING)
    return ok and k or nil
end

---------------------------------------------------------------------------
-- Events: cast results, combat, group changes
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UI_ERROR_MESSAGE",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "CVAR_UPDATE", "PLAYER_LEVEL_UP", "SPELLS_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a1, a2)
    if not ns.db then return end
    if e == "UNIT_SPELLCAST_SENT" then
        if a1 == "player" and pending and Now() - pending.t < 1.5 then pending.sent = true end
    elseif e == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" and pending and pending.sent then
            local p = pending.plan
            local who = p.m and p.m.name
            recent[(who or "-") .. p.def.key] = Now()
            Toast((pending.text or "Cast") .. ((who and not (p.single and p.single.self)) and (pending.group and (" on " .. who .. "'s party") or (" on " .. who)) or ""), C.good)
            pending = nil
            ns.Request()
        end
    elseif e == "UI_ERROR_MESSAGE" then
        if pending and Now() - pending.t < 1.5 and not pending.handled then
            pending.handled = true
            local msg = Friendly(Plain(a2), pending.plan)
            if msg then Toast(msg, C.bad) end
            pending = nil
        end
    elseif e == "PLAYER_REGEN_DISABLED" then
        armed = nil
        if hl then hl:Hide() end
    elseif e == "PLAYER_REGEN_ENABLED" then
        ns.Request()
    elseif e == "GROUP_ROSTER_UPDATE" then
        Cast.Disarm()
    elseif e == "CVAR_UPDATE" then
        if not InCombat() and btn then ClickMode(btn); ClickMode(nextBtn) end
    end
end)

-- A lower rank that produced no cast at all means this class can't downrank here: stop trying.
local watch = CreateFrame("Frame")
watch:SetScript("OnUpdate", function()
    local p = pending
    if not p or p.sent or p.handled then
        if p and p.sent and Now() - p.t > 6 then pending = nil end
        return
    end
    if Now() - p.t < 0.8 then return end
    pending = nil
    if p.byId then
        ns.db.noDownrank[Cast.MyClass()] = true
        Toast("Your class can't cast lower ranks here. Muster will use your best rank.", C.warn)
        Cast.UpdateNext()
    end
end)

-- forget "just cast" marks after a few seconds
local tidy = CreateFrame("Frame")
local tAcc = 0
tidy:SetScript("OnUpdate", function(_, dt)
    tAcc = tAcc + dt
    if tAcc < 1 then return end
    tAcc = 0
    local now = Now()
    for k, t in pairs(recent) do if now - t > 4 then recent[k] = nil end end
end)

function Cast.Init()
    Build()
    ns.Listen(function()
        if not InCombat() then Cast.UpdateNext() end
    end)
end
