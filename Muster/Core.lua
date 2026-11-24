-- Muster - core: reads the group's buffs out of combat and works out who has what and who still needs what.
local ADDON_NAME, ns = ...
local D = ns.Data
ns.VERSION = "0.6.0-beta"

local DEFAULTS = {
    scale = 1, expireSecs = 180, consumableSecs = 300, hideIdle = false,
    pill = true, pillWhere = "group", view = "check",
    sort = "missing", missingOnly = false, roleFilter = "all", raidGroups = true, showOffline = true,
    optionalCount = false, reportTo = "auto", reportExpiring = false,
    tracked = {}, custom = {}, nextId = 1,
    -- click to cast
    castEnabled = true, preferGroup = true, autoRank = true, ranks = {}, noDownrank = {},
    blessPref = { tank = "kings", healer = "wisdom", caster = "wisdom", physical = "might" },
    -- uptime
    uptimeAuto = true, uptimeCons = true, uptimeKeep = 15, uptimeSeg = "combat", uptimeTab = "players",
}
ns.DEFAULTS = DEFAULTS

local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
ns.plain = plain

-- Calls a unit API and returns its results with any secret values turned into nil.
-- In groups the client may hand addons protected values that cannot be tested at all.
local function Safe(fn, ...)
    if not fn then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    for i = 2, #r do r[i] = plain(r[i]) end
    return unpack(r, 2, 6)
end
ns.Safe = Safe

local function lower(s) return type(s) == "string" and s:lower() or nil end

function ns.Print(msg)
    print("|cff6bc7faMuster|r " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Spell lookups
---------------------------------------------------------------------------
function ns.SpellInfo(q)
    if q == nil or q == "" then return end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, q)
        if ok and type(info) == "table" and info.name then return info.name, info.iconID, info.spellID end
    end
    if GetSpellInfo then
        local ok, name, _, icon, _, _, _, id = pcall(GetSpellInfo, q)
        if ok and name then return name, icon, id end
    end
end

local function SpellIcon(id)
    local _, icon = ns.SpellInfo(id)
    if icon then return icon end
    if GetSpellTexture then
        local ok, t = pcall(GetSpellTexture, id)
        if ok then return t end
    end
end

---------------------------------------------------------------------------
-- Definitions: built-in plus the player's own, rebuilt whenever settings change
---------------------------------------------------------------------------
ns.defs, ns.defByKey = {}, {}
local idIndex, nameIndex, prefixDefs = {}, {}, {}

local function Index(d)
    for _, id in ipairs(d.ids or {}) do
        idIndex[id] = idIndex[id] or {}
        table.insert(idIndex[id], d)
    end
    for _, n in ipairs(d.names or {}) do
        nameIndex[n] = nameIndex[n] or {}
        table.insert(nameIndex[n], d)
    end
    if d.prefixes then prefixDefs[#prefixDefs + 1] = d end
end

local function CustomDef(e)
    local d = {
        key = e.key, custom = true, entry = e, cat = e.cat or "custom",
        title = (e.title and e.title ~= "") and e.title or (e.name or ("Spell " .. tostring(e.id))),
        sub = e.name or ("Spell " .. tostring(e.id)),
        wants = e.wants or "all", classes = e.classes, optional = e.optional,
        consumable = e.cat == "cons", world = e.cat == "world",
        icon = e.icon or (e.id and SpellIcon(e.id)) or D.QUESTION,
    }
    if e.id then d.ids = { e.id } end
    local n = lower(e.name)
    if n and n ~= "" then
        if e.partial then d.prefixes = { n } else d.names = { n } end
    end
    return d
end

function ns.RebuildDefs()
    wipe(ns.defs); wipe(ns.defByKey); wipe(idIndex); wipe(nameIndex); wipe(prefixDefs)
    local list = {}
    for _, b in ipairs(D.builtin) do
        local d = b
        d.world = d.cat == "world"
        if not d.iconResolved and d.ids and d.ids[1] then
            local t = SpellIcon(d.ids[1])
            if t then d.icon = t end
            d.iconResolved = true
        end
        list[#list + 1] = d
    end
    for _, e in ipairs(ns.db.custom) do list[#list + 1] = CustomDef(e) end
    for i, d in ipairs(list) do
        d.order = i
        local t = ns.db.tracked[d.key]
        if d.custom then d.enabled = d.entry.enabled ~= false else
            if t == nil then d.enabled = not d.off else d.enabled = t end
        end
        ns.defs[#ns.defs + 1] = d
        ns.defByKey[d.key] = d
        Index(d)
    end
    table.sort(ns.defs, function(a, b)
        local ca, cb = D.catByKey[a.cat].order, D.catByKey[b.cat].order
        if ca ~= cb then return ca < cb end
        return a.order < b.order
    end)
end

-- Remember which buffs an aura ID belongs to (learned when the name is visible too).
function ns.LearnAuraId(id, defs)
    if not (type(id) == "number" and id > 0 and ns.db) or #defs == 0 then return end
    if idIndex[id] then return end   -- already known from the built-in list
    ns.db.learnedIds = ns.db.learnedIds or {}
    local known = ns.db.learnedIds[id]
    if known then return end
    local keys = {}
    for _, d in ipairs(defs) do keys[#keys + 1] = d.key end
    ns.db.learnedIds[id] = keys
end

function ns.DefsFor(a)
    local out, seen = {}, {}
    local function add(list)
        for _, d in ipairs(list or {}) do if not seen[d] then seen[d] = true; out[#out + 1] = d end end
    end
    if a.id then
        add(idIndex[a.id])
        -- learned IDs only stand in when the name is hidden; a visible name always decides
        local learned = not a.name and ns.db and ns.db.learnedIds and ns.db.learnedIds[a.id]
        if learned then for _, k in ipairs(learned) do if ns.defByKey[k] then add({ ns.defByKey[k] }) end end end
    end
    local n = lower(a.name)
    if n then
        add(nameIndex[n])
        for _, d in ipairs(prefixDefs) do
            if not seen[d] then
                local hit = false
                for _, p in ipairs(d.prefixes) do if n:sub(1, #p) == p then hit = true; break end end
                if hit and d.exclude then
                    for _, x in ipairs(d.exclude) do if n == x then hit = false end end
                end
                if hit then seen[d] = true; out[#out + 1] = d end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Reading one unit
---------------------------------------------------------------------------
local hasC = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
ns.apiName = hasC and "C_UnitAuras" or (UnitAura and "UnitAura" or "none")

-- Returns the readable buffs, how many were unreadable, and how many slots came back empty in the middle of
-- the list (in combat the game can hide single entries; reading stops only after several empty slots in a row).
local function ReadAuras(unit)
    local list, secret, gaps, empty = {}, 0, 0, 0
    for i = 1, 60 do
        local a
        if hasC then
            local ok, data = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not ok then break end
            if not data then
                empty = empty + 1
                if empty >= 3 then break end
            else
                a = { id = plain(data.spellId), name = plain(data.name), icon = plain(data.icon),
                      count = plain(data.applications), dur = plain(data.duration), exp = plain(data.expirationTime),
                      src = plain(data.sourceUnit) }
            end
        elseif UnitAura then
            local ok, name, icon, count, _, dur, exp, src, _, _, id = pcall(UnitAura, unit, i, "HELPFUL")
            if not ok then break end
            if name == nil then
                empty = empty + 1
                if empty >= 3 then break end
            else
                a = { id = plain(id), name = plain(name), icon = plain(icon), count = plain(count),
                      dur = plain(dur), exp = plain(exp), src = plain(src) }
            end
        else
            break
        end
        if a and empty > 0 then gaps = gaps + empty end
        if a then empty = 0 end
        if not a then
            -- an empty slot: counted as a gap only if a buff follows it
        elseif a.id == nil and a.name == nil then
            secret = secret + 1
        else
            if not a.icon and a.id then a.icon = SpellIcon(a.id) end
            if a.src then
                a.srcName = Safe(UnitName, a.src)
            end
            list[#list + 1] = a
        end
    end
    return list, secret, gaps
end

local function Tokens()
    local t = { "player" }
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do
            local u = "raid" .. i
            if Safe(UnitExists, u) and not Safe(UnitIsUnit, u, "player") then t[#t + 1] = u end
        end
        t.raid = true
    elseif IsInGroup and IsInGroup() then
        for i = 1, (GetNumSubgroupMembers() or 0) do t[#t + 1] = "party" .. i end
    end
    return t
end

local function RoleOf(unit)
    if UnitGroupRolesAssigned then
        local r = Safe(UnitGroupRolesAssigned, unit)
        if type(r) == "string" and r ~= "" then return r end
    end
    return "NONE"
end

local function SubgroupOf(unit, raid)
    if not raid or not GetRaidRosterInfo then return 1 end
    if unit == "player" then
        for i = 1, (GetNumGroupMembers() or 0) do
            if Safe(UnitIsUnit, "raid" .. i, "player") then unit = "raid" .. i; break end
        end
    end
    local idx = tonumber(unit:match("^raid(%d+)$"))
    if idx then
        local _, _, sg = Safe(GetRaidRosterInfo, idx)
        if type(sg) == "number" then return sg end
    end
    return 1
end

ns.ReadAuras, ns.Tokens, ns.RoleOf, ns.SubgroupOf = ReadAuras, Tokens, RoleOf, SubgroupOf

---------------------------------------------------------------------------
-- States
---------------------------------------------------------------------------
local function Threshold(d)
    if d.world then return 0 end
    if d.consumable then return ns.db.consumableSecs end
    return ns.db.expireSecs
end

local function Left(a)
    if a and a.dur and a.dur > 0 and a.exp and a.exp > 0 then return a.exp - GetTime() end
end
ns.Left = Left

-- Returns state, aura, secondsLeft, have, need.
-- state: "ok" | "soon" | "partial" | "missing" | "unknown" | "off" | "na"
function ns.StateOf(m, d)
    if not D.Wants(m, d) then return "na" end
    if not m.online or m.dead then return "off" end
    if m.unknown then return "unknown" end
    local a = m.have[d.key]
    if d.kind == "count" then
        local have = m.count[d.key] or 0
        local casters = 0
        for _, cl in ipairs(d.from or {}) do casters = casters + ((ns.snap.present or {})[cl] or 0) end
        local need = math.max(1, math.min(casters, d.cap or casters))
        if have == 0 then return "missing", nil, nil, 0, need end
        if have < need then return "partial", a, Left(a), have, need end
        local left = Left(a)
        if left and left < Threshold(d) then return "soon", a, left, have, need end
        return "ok", a, left, have, need
    end
    if not a then return "missing" end
    local left = Left(a)
    if left and left < Threshold(d) then return "soon", a, left end
    return "ok", a, left
end

local function Required(d) return d.enabled and (not d.optional or ns.db.optionalCount) end
ns.Required = Required

---------------------------------------------------------------------------
-- Scan
---------------------------------------------------------------------------
ns.diag = { scans = 0, units = 0, auras = 0, secret = 0, last = 0, paused = 0 }
ns.snap = { members = {}, cards = {}, totals = {}, providers = {}, selfServe = {}, unavailable = {}, expiring = {}, time = 0, present = {} }
local prev = {}

local function Assign(m)
    m.have, m.count = {}, {}
    local names = {}
    for _, a in ipairs(m.auras) do
        for _, d in ipairs(ns.DefsFor(a)) do
            local cur = m.have[d.key]
            if d.kind == "count" then
                names[d.key] = names[d.key] or {}
                local nm = lower(a.name) or tostring(a.id)
                nm = nm:gsub("^greater ", "")
                if not names[d.key][nm] then
                    names[d.key][nm] = true
                    m.count[d.key] = (m.count[d.key] or 0) + 1
                end
                -- the one running out first decides "soon"
                local la, lc = Left(a), Left(cur)
                if not cur or (la and (not lc or la < lc)) then m.have[d.key] = a end
            else
                m.count[d.key] = 1
                local la, lc = Left(a) or math.huge, Left(cur) or math.huge
                if not cur or la > lc then m.have[d.key] = a end
            end
            if d.custom and d.entry and not d.entry.icon and a.icon then
                d.entry.icon = a.icon; d.icon = a.icon
            end
        end
    end
end

function ns.Scan()
    local inCombat = InCombatLockdown and InCombatLockdown() or false
    if inCombat and ns.snap.time > 0 then
        ns.diag.paused = ns.diag.paused + 1
        ns.snap.inCombat = true
        ns.Notify()
        return ns.snap
    end
    local diag = ns.diag
    diag.scans = diag.scans + 1
    local now = GetTime()
    local tokens = Tokens()
    local members, present = {}, {}
    for _, unit in ipairs(tokens) do
        if Safe(UnitExists, unit) then
            local name = Safe(UnitName, unit) or "?"
            local _, class = Safe(UnitClass, unit)
            local m = {
                unit = unit, name = name, class = class, role = RoleOf(unit),
                group = SubgroupOf(unit, tokens.raid), online = Safe(UnitIsConnected, unit) ~= false,
                dead = Safe(UnitIsDeadOrGhost, unit) == true, me = unit == "player",
                level = Safe(UnitLevel, unit),
            }
            m.range = true
            if not m.me and UnitInRange then
                local r, checked = Safe(UnitInRange, unit)
                if checked == true and r ~= nil then m.range = r == true end
            end
            if m.online then
                local list, secret = ReadAuras(unit)
                diag.units = diag.units + 1
                diag.auras = diag.auras + #list
                diag.secret = diag.secret + secret
                if secret > 0 and #list == 0 then
                    local p = prev[name]
                    if p then m.auras, m.stale = p.auras, p.time else m.auras, m.unknown = {}, true end
                else
                    m.auras = list
                    prev[name] = { auras = list, time = now }
                end
                if class then present[class] = (present[class] or 0) + 1 end   -- dead casters still count: they'll be back up
            else
                m.auras = (prev[name] and prev[name].auras) or {}
            end
            members[#members + 1] = m
        end
    end
    ns.snap.present = present
    ns.rolesKnown = false
    for _, m in ipairs(members) do if m.role ~= "NONE" then ns.rolesKnown = true end end
    for _, m in ipairs(members) do Assign(m) end

    local cards, byKey = {}, {}
    local tot = { members = #members, active = 0, ready = 0, missing = 0, soon = 0, unknown = 0, eligible = 0, covered = 0,
                  offline = 0, dead = 0, far = 0 }
    for _, m in ipairs(members) do
        if not m.online then tot.offline = tot.offline + 1
        elseif m.dead then tot.dead = tot.dead + 1
        else tot.active = tot.active + 1; if not m.range then tot.far = tot.far + 1 end end
    end
    for _, d in ipairs(ns.defs) do
        if d.enabled then
            local c = { def = d, have = {}, missing = {}, partial = {}, soon = {}, unknown = {}, eligible = 0, casters = {} }
            for _, cl in ipairs(d.from or {}) do
                for _, m in ipairs(members) do
                    if m.class == cl and m.online then c.casters[#c.casters + 1] = m end
                end
            end
            c.provided = d.from == nil or #c.casters > 0
            for _, m in ipairs(members) do
                local s, a, left = ns.StateOf(m, d)
                if s ~= "na" and s ~= "off" then
                    c.eligible = c.eligible + 1
                    if s == "ok" then c.have[#c.have + 1] = m
                    elseif s == "soon" then c.have[#c.have + 1] = m; c.soon[#c.soon + 1] = { m = m, left = left }
                    elseif s == "partial" then c.partial[#c.partial + 1] = m
                    elseif s == "missing" then c.missing[#c.missing + 1] = m
                    elseif s == "unknown" then c.unknown[#c.unknown + 1] = m end
                end
            end
            table.sort(c.soon, function(x, y) return x.left < y.left end)
            c.covered = #c.have
            c.todo = #c.missing + #c.partial
            if c.eligible == 0 or not c.provided then c.state = "idle"
            elseif c.todo == 0 and #c.unknown == 0 then c.state = (#c.soon > 0) and "warn" or "good"
            elseif c.todo * 2 >= c.eligible then c.state = "bad"
            else c.state = "warn" end
            if c.provided and c.eligible > 0 and Required(d) then
                tot.eligible = tot.eligible + c.eligible
                tot.covered = tot.covered + c.covered
                tot.missing = tot.missing + c.todo
                tot.soon = tot.soon + #c.soon
                tot.unknown = tot.unknown + #c.unknown
            end
            cards[#cards + 1] = c
            byKey[d.key] = c
        end
    end
    tot.ratio = tot.eligible > 0 and (tot.covered / tot.eligible) or 1

    -- per member: what they still need (only things someone here can actually give)
    for _, m in ipairs(members) do
        m.need, m.soonList = {}, {}
        for _, c in ipairs(cards) do
            if c.provided and Required(c.def) then
                local s, _, left = ns.StateOf(m, c.def)
                if s == "missing" or s == "partial" then m.need[#m.need + 1] = c.def
                elseif s == "soon" then m.soonList[#m.soonList + 1] = { d = c.def, left = left } end
            end
        end
        m.missingN = #m.need
        if m.online and not m.dead and not m.unknown and m.missingN == 0 then tot.ready = tot.ready + 1 end
    end

    -- grouped for the overview: by caster class, self-serve, unavailable
    local providers, selfServe, unavailable = {}, {}, {}
    local provByClass = {}
    for _, c in ipairs(cards) do
        local d = c.def
        if c.eligible == 0 then
            -- nobody here wants it; skip from to-do lists
        elseif d.from == nil then
            selfServe[#selfServe + 1] = c
        elseif not c.provided then
            unavailable[#unavailable + 1] = c
        else
            local cl = d.from[1]
            for _, x in ipairs(d.from) do if present[x] then cl = x; break end end
            local p = provByClass[cl]
            if not p then
                p = { class = cl, casters = {}, items = {} }
                for _, m in ipairs(members) do if m.class == cl then p.casters[#p.casters + 1] = m end end
                provByClass[cl] = p
                providers[#providers + 1] = p
            end
            p.items[#p.items + 1] = c
        end
    end
    for _, p in ipairs(providers) do
        p.todo = 0
        for _, c in ipairs(p.items) do if Required(c.def) then p.todo = p.todo + c.todo end end
    end
    table.sort(providers, function(a, b)
        if a.todo ~= b.todo then return a.todo > b.todo end
        return a.class < b.class
    end)

    local expiring = {}
    for _, c in ipairs(cards) do
        if c.provided then
            for _, s in ipairs(c.soon) do expiring[#expiring + 1] = { m = s.m, d = c.def, left = s.left } end
        end
    end
    table.sort(expiring, function(a, b) return a.left < b.left end)

    diag.last = now
    ns.snap = { members = members, cards = cards, byKey = byKey, totals = tot, providers = providers, selfServe = selfServe,
                unavailable = unavailable, expiring = expiring, time = now, inCombat = false, present = present,
                raid = tokens.raid }
    ns.Notify()
    return ns.snap
end

---------------------------------------------------------------------------
-- Custom buffs
---------------------------------------------------------------------------
-- fields: query (name or spell id), title, wants, classes, cat, optional, partial
function ns.SaveCustom(f, existingKey)
    local q = strtrim and strtrim(f.query or "") or (f.query or "")
    if q == "" then return nil, "Type a buff name or spell ID." end
    local id = tonumber(q)
    local name, icon
    if id then
        name, icon = ns.SpellInfo(id)
        if not name and not f.name then return nil, "No spell with ID " .. id .. "." end
        name = name or f.name
    else
        local n, ic, sid = ns.SpellInfo(q)
        name, icon = n or q, ic
        if sid and not f.partial then id = nil end   -- match by name: every rank counts
    end
    local e
    if existingKey then
        for _, x in ipairs(ns.db.custom) do if x.key == existingKey then e = x end end
    end
    if not e then
        e = { key = "c" .. ns.db.nextId }
        ns.db.nextId = ns.db.nextId + 1
        table.insert(ns.db.custom, e)
    end
    e.query, e.id, e.name = q, id, name
    e.icon = icon or f.icon or e.icon
    e.title = f.title ~= "" and f.title or nil
    e.wants = f.wants or "all"
    e.classes = (e.wants == "classes") and f.classes or nil
    e.cat = f.cat or "custom"
    e.optional = f.optional and true or nil
    e.partial = f.partial and true or nil
    if e.enabled == nil then e.enabled = true end
    ns.RebuildDefs()
    ns.Request()
    return e
end

function ns.DeleteCustom(key)
    for i, x in ipairs(ns.db.custom) do
        if x.key == key then table.remove(ns.db.custom, i); break end
    end
    ns.db.tracked[key] = nil
    ns.RebuildDefs()
    ns.Request()
end

function ns.SetEnabled(d, on)
    if d.custom then d.entry.enabled = on else ns.db.tracked[d.key] = on end
    ns.RebuildDefs()
    ns.Request()
end

---------------------------------------------------------------------------
-- Listeners, throttled scanning, events
---------------------------------------------------------------------------
local listeners = {}
function ns.Listen(fn) listeners[#listeners + 1] = fn end
function ns.Notify() for _, fn in ipairs(listeners) do fn(ns.snap) end end

local dirty, wanted = true, function() return true end
function ns.Request() dirty = true end
function ns.SetWanted(fn) wanted = fn end

local driver = CreateFrame("Frame")
local acc, tickAcc = 0, 0
driver:SetScript("OnUpdate", function(_, dt)
    if not ns.db then return end
    acc = acc + dt
    tickAcc = tickAcc + dt
    if tickAcc >= 1 then tickAcc = 0; if wanted() then dirty = true end end
    if dirty and acc >= 0.3 then
        acc = 0
        if wanted() then dirty = false; ns.Scan() end
    end
end)

local function CopyDefaults(dst, src)
    for k, v in pairs(src) do
        if dst[k] == nil then
            if type(v) == "table" then dst[k] = {}; CopyDefaults(dst[k], v) else dst[k] = v end
        end
    end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
    "PLAYER_REGEN_DISABLED", "UNIT_AURA", "UNIT_CONNECTION", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "PLAYER_ROLES_ASSIGNED", "ZONE_CHANGED_NEW_AREA" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, unit)
    if e == "PLAYER_LOGIN" then
        MusterDB = MusterDB or {}
        ns.db = MusterDB
        CopyDefaults(ns.db, DEFAULTS)
        ns.opt = ns.db
        ns.RebuildDefs()
        if ns.Init then ns.Init() end
        dirty = true
    elseif not ns.db then
        return
    elseif e == "UNIT_AURA" then
        if unit == "player" or (type(unit) == "string" and (unit:find("^party") or unit:find("^raid"))) then dirty = true end
    else
        dirty = true
    end
end)

---------------------------------------------------------------------------
-- Chat report
---------------------------------------------------------------------------
local function Names(list, key)
    local n = {}
    for _, x in ipairs(list) do n[#n + 1] = (key and x[key] or x).name end
    return table.concat(n, ", ")
end

function ns.ReportLines()
    local lines = {}
    local s = ns.snap
    for _, p in ipairs(s.providers) do
        for _, c in ipairs(p.items) do
            if Required(c.def) and c.todo > 0 then
                local who = {}
                for _, m in ipairs(c.missing) do who[#who + 1] = m.name end
                for _, m in ipairs(c.partial) do who[#who + 1] = m.name end
                lines[#lines + 1] = c.def.title .. " (" .. (D.classNames[p.class] or p.class) .. "): " .. table.concat(who, ", ")
            end
        end
    end
    for _, c in ipairs(s.selfServe) do
        if Required(c.def) and c.todo > 0 then
            lines[#lines + 1] = "No " .. c.def.title .. ": " .. Names(c.missing)
        end
    end
    if ns.db.reportExpiring and #s.expiring > 0 then
        local bits = {}
        for i, x in ipairs(s.expiring) do
            if i > 8 then break end
            bits[#bits + 1] = x.m.name .. " " .. x.d.title .. " " .. ns.Fmt(x.left)
        end
        lines[#lines + 1] = "Running out: " .. table.concat(bits, ", ")
    end
    return lines
end

function ns.Fmt(sec)
    if not sec then return "" end
    sec = math.floor(sec)
    if sec >= 3600 then return math.floor(sec / 3600) .. "h" end
    if sec >= 60 then return math.floor(sec / 60) .. "m" end
    return math.max(0, sec) .. "s"
end

function ns.ReportChannel()
    local to = ns.db.reportTo
    if to == "self" then return nil end
    if to == "say" then return "SAY" end
    local raid, group = IsInRaid and IsInRaid(), IsInGroup and IsInGroup()
    if to == "raid" then return raid and "RAID" or (group and "PARTY" or nil) end
    if to == "party" then return group and "PARTY" or nil end
    if raid then return "RAID" elseif group then return "PARTY" end
end

function ns.PostMissing()
    ns.Scan()
    local ch = ns.ReportChannel()
    local lines = ns.ReportLines()
    if #lines == 0 then
        if ch then SendChatMessage("[Muster] Everyone has their buffs.", ch) else ns.Print("everyone has their buffs.") end
        return
    end
    for i, l in ipairs(lines) do
        if i > 10 then break end
        local text = "[Muster] " .. l
        if #text > 250 then text = text:sub(1, 247) .. "..." end
        if ch then SendChatMessage(text, ch) else ns.Print(l) end
    end
end

---------------------------------------------------------------------------
-- Diagnostics and slash
---------------------------------------------------------------------------
function ns.DiagText()
    local g = ns.diag
    local pct = g.units > 0 and string.format("%d%%", 100 * g.auras / math.max(1, g.auras + g.secret)) or "no data yet"
    return {
        "Aura reader: " .. ns.apiName,
        string.format("Reads: %d  ·  players read: %d  ·  buffs seen: %d", g.scans, g.units, g.auras),
        "Buffs readable: " .. pct,
        string.format("Paused for combat: %d times", g.paused),
    }
end

SLASH_MUSTER1 = "/muster"
SLASH_MUSTER2 = "/mus"
SlashCmdList["MUSTER"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, arg = msg:match("^(%S*)%s*(.*)$")
    if cmd == "" or cmd == "toggle" then
        if ns.UI then ns.UI.Toggle() end
    elseif cmd == "uptime" and arg ~= "" then
        local U = ns.Uptime
        if arg == "start" then U.StartManual(); ns.Print("recording uptime: " .. U.RunTitle(U.Current()) .. ".")
        elseif arg == "stop" or arg == "end" then
            if U.Current() then U.Stop(); ns.Print("run ended and kept in history.") else ns.Print("nothing is being recorded.") end
        elseif arg == "post" then
            local r = U.Current() or U.History()[1]
            if r then U.PostSummary(r, ns.db.uptimeSeg) else ns.Print("no uptime recorded yet.") end
        else ns.Print("/muster uptime  open the tab  ·  start  ·  stop  ·  post") end
    elseif cmd == "roster" or cmd == "buffs" or cmd == "settings" or cmd == "overview" or cmd == "check" or cmd == "tracking" or cmd == "uptime" then
        if ns.UI then ns.UI.Open(cmd) end
    elseif cmd == "add" and arg ~= "" then
        local e, err = ns.SaveCustom({ query = arg, wants = "all", cat = "custom" })
        ns.Print(e and ("now tracking " .. (e.name or arg) .. ".") or err)
    elseif cmd == "diag" then
        for _, l in ipairs(ns.DiagText()) do ns.Print(l) end
    elseif cmd == "post" or cmd == "report" then
        ns.PostMissing()
    elseif cmd == "pill" then
        ns.db.pill = not ns.db.pill
        if ns.UI then ns.UI.RefreshPill() end
        ns.Print("status pill " .. (ns.db.pill and "on" or "off"))
    elseif cmd == "scale" then
        local v = tonumber(arg)
        if v and v >= 0.7 and v <= 1.5 then ns.db.scale = v; if ns.UI then ns.UI.ApplyScale() end
        else ns.Print("/muster scale 0.7 to 1.5") end
    elseif cmd == "reset" then
        if ns.UI then ns.UI.ResetPositions() end
        ns.Print("window and pill moved back to the middle.")
    else
        ns.Print("/muster  open  ·  check  ·  roster  ·  tracking  ·  uptime  ·  settings  ·  add <buff>  ·  post  ·  pill  ·  scale <n>  ·  reset  ·  diag")
    end
end
