-- Muster - Uptime: how well buffs were kept up over a dungeon or raid, per player, per buff and per buffer.
--
-- A "run" starts by itself when you enter a dungeon or raid (or by hand, for open-world fights). Once a second
-- every member's buffs are checked and each second is added to two counters per buff: time it should have
-- been up, and time it was up. A second only counts when it's fair to count it:
--   * the member wants the buff (same rules as the Check tab) and someone in the group can cast it,
--   * the member is online, alive and close enough for the game to show their buffs,
--   * the game doesn't hide their buffs (it can, in combat - then the second is skipped, never counted as missing).
-- Time is kept for the whole run, for combat, and for boss fights, and every boss pull separately.
-- A "drop" is a buff falling off a living member; the time until it's back is the rebuff time. Both are
-- credited to the caster whose buff it was, which is how the Buffers view knows who kept what up.
local ADDON_NAME, ns = ...
local D = ns.Data
local Safe = ns.Safe

local U = {}
ns.Uptime = U

local SEGS = { "all", "combat", "boss" }
U.SEGS = SEGS
local RESUME_GAP = 1800   -- back in the same instance within 30 minutes: same run
local MAX_STEP = 2.5      -- a sample never counts for more than this (lag spikes)
local SKIP_GAP = 6        -- a longer gap (loading screen, freeze) counts as nothing
local REREAD = 5          -- re-read a member's buffs at least this often, even without an event
local MIN_RUN = 120       -- shorter runs (zoned in and straight out) aren't kept

local cur                 -- the run being recorded (lives in the saved variables, so /reload keeps it)
local recording = false
local live = {}           -- name -> key -> { up, srcs, last, downAt, segs }
local cache = {}          -- name -> { at, token, map, hidden, partial }
local dirty = {}          -- unit token -> true
local boss                -- { rec = boss record, fallback = bool, quietSince = GetTime() }
local lastSample
local listeners = {}

function U.Listen(fn) listeners[#listeners + 1] = fn end
local function Changed() for _, fn in ipairs(listeners) do pcall(fn) end end

local function DB()
    local db = ns.db.uptime
    if not db then db = {}; ns.db.uptime = db end
    db.runs = db.runs or {}
    db.probe = db.probe or { cRead = 0, cHidden = 0, sRead = 0, sHidden = 0 }
    return db
end

local function Now() return time() end

local function InCombat()
    if InCombatLockdown and InCombatLockdown() then return true end
    return Safe(UnitAffectingCombat, "player") == true
end

---------------------------------------------------------------------------
-- Which buffs are measured
---------------------------------------------------------------------------
local function Measured(d)
    if not d.enabled or d.cat == "world" then return false end
    if d.cat == "cons" and not ns.db.uptimeCons then return false end
    return true
end

function U.MeasuredDefs()
    local out = {}
    for _, d in ipairs(ns.defs) do if Measured(d) then out[#out + 1] = d end end
    return out
end

---------------------------------------------------------------------------
-- Buckets
---------------------------------------------------------------------------
-- e: should have been up, u: was up (seconds), d: drops, r: rebuffs, rs: rebuff seconds total, rm: slowest
local function Bucket(t, key)
    local b = t[key]
    if not b then b = { e = 0, u = 0, d = 0, r = 0, rs = 0, rm = 0 }; t[key] = b end
    return b
end

local function MemberRec(name)
    local m = cur.members[name]
    if not m then m = { s = {} }; cur.members[name] = m end
    return m
end

local function CasterSeg(name, key, seg)
    local c = cur.casters[name]
    if not c then c = { d = {} }; cur.casters[name] = c end
    c.d[key] = c.d[key] or {}
    local b = c.d[key][seg]
    if not b then b = { u = 0, p = 0, d = 0, r = 0, rs = 0 }; c.d[key][seg] = b end
    return b, c
end

---------------------------------------------------------------------------
-- Runs
---------------------------------------------------------------------------
local function NewRun(name, kind, inst, diff)
    cur = {
        id = Now(), name = name or "Unknown", kind = kind or "party", inst = inst, diff = diff,
        started = Now(), last = Now(), raid = false, most = 1,
        secs = { all = 0, combat = 0, boss = 0 },
        members = {}, casters = {}, bosses = {}, defs = {},
        diag = { cRead = 0, cHidden = 0 },
    }
    DB().cur = cur
    wipe(live); wipe(cache); boss = nil
    if not ns.db.uptimeIntro then
        ns.db.uptimeIntro = true
        ns.Print("is now recording buff uptime for " .. cur.name .. " - who kept which buff up, per boss and per fight. Have a look with |cffffffff/muster uptime|r.")
    end
    Changed()
end

local function Round(x) return math.floor((x or 0) + 0.5) end

-- Tidy a finished run before it goes into history (whole seconds, no empty buckets).
local function Compact(run)
    for _, m in pairs(run.members) do
        for key, segs in pairs(m.s) do
            for seg, b in pairs(segs) do
                if type(b) == "table" and seg ~= "srcs" then
                    if (b.e or 0) < 0.5 then segs[seg] = nil
                    else b.e, b.u, b.rs, b.rm = Round(b.e), Round(b.u), Round(b.rs), Round(b.rm) end
                end
            end
        end
    end
    for _, c in pairs(run.casters) do
        for _, segs in pairs(c.d) do
            for seg, b in pairs(segs) do
                if (b.p or 0) < 0.5 and (b.u or 0) < 0.5 and (b.r or 0) == 0 then segs[seg] = nil
                else b.u, b.p, b.rs = Round(b.u), Round(b.p), Round(b.rs) end
            end
        end
    end
    for _, bs in ipairs(run.bosses) do
        bs.d = Round(bs.d)
        for _, keys in pairs(bs.m) do
            for k, b in pairs(keys) do
                keys[k] = { e = Round(b.e), u = Round(b.u), d = b.d, r = b.r, rs = b.rs and Round(b.rs), rm = b.rm and Round(b.rm) }
            end
        end
    end
    for k, v in pairs(run.secs) do run.secs[k] = Round(v) end
end

local function EndBoss(ok)
    if not boss then return end
    if ok ~= nil then boss.rec.ok = ok end
    boss = nil
    Changed()
end

-- Finish the current run: keep it if it's worth keeping.
local function Finish()
    if not cur then return end
    EndBoss(nil)
    local run = cur
    cur, recording = nil, false
    DB().cur = nil
    wipe(live); wipe(cache)
    run.ended = run.last
    if (run.secs.all or 0) >= MIN_RUN and (run.most or 1) > 1 then
        Compact(run)
        local runs = DB().runs
        table.insert(runs, 1, run)
        local keep = ns.db.uptimeKeep or 15
        while #runs > keep do table.remove(runs) end
        -- a one-line result, only in your own chat
        local seg = (run.secs.combat or 0) >= 60 and "combat" or "all"
        local ok, S = pcall(U.Summary, run, seg)
        if ok and S and S.pct then
            local line = U.RunTitle(run) .. " saved: buffs " .. math.floor(S.pct * 100 + 0.5) .. "% up " .. U.SegText(seg)
            if S.top then line = line .. ", top buffer " .. S.top.name end
            ns.Print(line .. ". |cffffffff/muster uptime|r")
        end
    end
    Changed()
end

-- Where are we? Starts, resumes, pauses and ends runs.
function U.CheckZone()
    if not ns.db then return end
    local db = DB()
    if not cur and db.cur then cur = db.cur end   -- after /reload or login
    local inInst, itype = false, nil
    if IsInInstance then inInst, itype = IsInInstance() end
    local inDungeon = inInst and (itype == "party" or itype == "raid")
    if inDungeon and ns.db.uptimeAuto then
        local name, _, _, diffName, _, _, _, instID = GetInstanceInfo()
        if cur and cur.kind ~= "manual" and cur.inst == instID and cur.name == name and Now() - (cur.last or 0) < RESUME_GAP then
            cur.away = nil
        else
            if cur then Finish() end
            NewRun(name, itype, instID, diffName)
        end
        recording = true
    elseif cur and cur.kind == "manual" then
        recording = true
    else
        recording = false
        if cur then
            cur.away = cur.away or Now()
            if Now() - (cur.last or 0) >= RESUME_GAP then Finish() end
        end
    end
    Changed()
end

function U.StartManual()
    if cur then Finish() end
    local zone = (GetRealZoneText and GetRealZoneText()) or "Session"
    NewRun(zone ~= "" and zone or "Session", "manual")
    recording = true
    lastSample = GetTime()
    Changed()
end

function U.Stop()
    Finish()
    U.CheckZone()   -- inside an instance with auto on, a fresh run starts right away
end

function U.ClearHistory()
    wipe(DB().runs)
    Changed()
end

function U.DeleteRun(run)
    local runs = DB().runs
    for i, r in ipairs(runs) do if r == run then table.remove(runs, i); break end end
    Changed()
end

function U.Current() return cur end
function U.IsRecording() return recording and cur ~= nil end
function U.History() return DB().runs end
function U.BossActive() return boss and boss.rec end

---------------------------------------------------------------------------
-- Boss fights
---------------------------------------------------------------------------
local function StartBoss(name, fallback)
    if not cur or not recording then return end
    -- the boss frame was spotted first, then the game's encounter event came: same pull
    if boss and boss.fallback and not fallback then
        boss.fallback = false
        if name then boss.rec.n = name end
        return
    end
    if boss then EndBoss(nil) end
    local rec = { n = name or "Boss", t = cur.secs.all, d = 0, m = {} }
    cur.bosses[#cur.bosses + 1] = rec
    boss = { rec = rec, fallback = fallback }
    Changed()
end

---------------------------------------------------------------------------
-- Reading one member: which measured buffs they have, from whom
---------------------------------------------------------------------------
local probe
local function Read(unit, name, now, inCombat, isMe)
    local c = cache[name]
    if c and c.token == unit and not dirty[unit] and now - c.at < REREAD then return c end
    dirty[unit] = nil
    local list, secret, gaps = ns.ReadAuras(unit)
    gaps = gaps or 0
    -- hidden: nothing readable; partial: some entries hidden or unrecognisable, so "not found" isn't proof of "missing"
    c = { at = now, token = unit, map = {}, hidden = #list == 0 and (secret > 0 or gaps > 0), partial = secret > 0 or gaps > 0 }
    local names = {}
    for _, a in ipairs(list) do
        local defs = ns.DefsFor(a)
        -- between pulls the name is visible: remember the ID, for fights where only the ID shows
        if not inCombat and a.name and a.id and #defs > 0 then ns.LearnAuraId(a.id, defs) end
        if #defs == 0 and not a.name then c.partial = true end
        for _, d in ipairs(defs) do
            local e = c.map[d.key]
            if not e then e = { n = 0, srcs = {} }; c.map[d.key] = e; names[d.key] = {} end
            local nm = (a.name and a.name:lower() or tostring(a.id)):gsub("^greater ", "")
            if d.kind ~= "count" then e.n = 1 elseif not names[d.key][nm] then names[d.key][nm] = true; e.n = e.n + 1 end
            if a.srcName then e.srcs[a.srcName] = true end
            -- when it runs out (GetTime clock); 0 = no end time known or never runs out
            local ex = (type(a.exp) == "number" and a.exp > 0) and a.exp or 0
            if e.exp == nil then e.exp = ex elseif ex == 0 or e.exp == 0 then e.exp = 0 else e.exp = math.max(e.exp, ex) end
            if inCombat and not isMe then
                if a.srcName then probe.sRead = probe.sRead + 1 else probe.sHidden = probe.sHidden + 1 end
            end
        end
    end
    if inCombat and not isMe then
        if c.hidden or c.partial then probe.cHidden = probe.cHidden + 1; cur.diag.cHidden = cur.diag.cHidden + 1
        else probe.cRead = probe.cRead + 1; cur.diag.cRead = cur.diag.cRead + 1 end
    end
    cache[name] = c
    return c
end

local function Keys(set)
    local out = {}
    for k in pairs(set or {}) do out[#out + 1] = k end
    return out
end

---------------------------------------------------------------------------
-- One sample
---------------------------------------------------------------------------
local function Sample(dt)
    local now = GetTime()
    local inCombat = InCombat()
    probe = DB().probe

    -- boss fights: the game's encounter events, or a boss frame in combat when those don't come
    if boss and not inCombat then
        boss.quietSince = boss.quietSince or now
        if boss.fallback or now - boss.quietSince > 5 then EndBoss(nil) end
    elseif boss then
        boss.quietSince = nil
    end
    if inCombat and not boss and Safe(UnitExists, "boss1") then
        StartBoss(Safe(UnitName, "boss1"), true)
    end
    local bossRec = boss and boss.rec

    local active = { all = true, combat = inCombat, boss = bossRec ~= nil }
    cur.secs.all = cur.secs.all + dt
    if inCombat then cur.secs.combat = cur.secs.combat + dt end
    if bossRec then cur.secs.boss = cur.secs.boss + dt; bossRec.d = bossRec.d + dt end
    cur.last = Now()

    local tokens = ns.Tokens()
    if tokens.raid then cur.raid = true end
    -- who's here (dead casters count: they'll be back)
    local here, present, count = {}, {}, 0
    for _, unit in ipairs(tokens) do
        if Safe(UnitExists, unit) then
            local name = Safe(UnitName, unit)
            -- in raids the game briefly says "Unknown" while a member's data loads: skip that moment
            if name and name ~= "" and name ~= (UNKNOWNOBJECT or "Unknown") and name ~= "Unknown" then
                local _, class = Safe(UnitClass, unit)
                local online = Safe(UnitIsConnected, unit) ~= false
                here[#here + 1] = { unit = unit, name = name, class = class, online = online }
                if online and class then present[class] = (present[class] or 0) + 1 end
                count = count + 1
            end
        end
    end
    if count > (cur.most or 1) then cur.most = count end
    local names = {}
    for _, h in ipairs(here) do names[h.name] = h.class or true end

    local defs = U.MeasuredDefs()
    for _, d in ipairs(defs) do
        if not cur.defs[d.key] then
            cur.defs[d.key] = { t = d.title, i = d.icon, c = d.cat, o = d.optional and true or nil, n = d.order, k = d.kind }
        end
    end

    for _, h in ipairs(here) do
        local unit, name = h.unit, h.name
        local isMe = unit == "player" or Safe(UnitIsUnit, unit, "player") == true
        local mr = MemberRec(name)
        mr.class = h.class or mr.class
        mr.role = ns.RoleOf(unit)
        mr.group = ns.SubgroupOf(unit, tokens.raid)
        mr.me = isMe or nil
        local lv = live[name]
        if not lv then lv = {}; live[name] = lv end
        local dead = Safe(UnitIsDeadOrGhost, unit) == true
        local visible = isMe or Safe(UnitIsVisible, unit) ~= false
        if not h.online or dead then
            -- buffs are lost on death; that's not a drop, and a rebuff timer started before doesn't carry over
            if dead then wipe(lv) end
        elseif visible then
            local c = Read(unit, name, now, inCombat, isMe)
            -- between pulls everything should be readable: if it isn't, skip the moment. In a fight, carry on below.
            if inCombat or not c.hidden then
                local m = { class = mr.class, role = mr.role }
                for _, d in ipairs(defs) do
                    local key = d.key
                    local st = lv[key]
                    if not st then st = {}; lv[key] = st end
                    local provided = d.from == nil
                    local casters = 0
                    if d.from then
                        for _, cl in ipairs(d.from) do casters = casters + (present[cl] or 0) end
                        provided = casters > 0
                    end
                    if provided and D.Wants(m, d) then
                        local e = c.map[key]
                        local frac, srcs = 0, {}
                        if e then
                            if d.kind == "count" then
                                local need = math.max(1, math.min(casters, d.cap or casters))
                                frac = math.min(1, e.n / need)
                            else
                                frac = 1
                            end
                            for s in pairs(e.srcs) do if names[s] then srcs[#srcs + 1] = s end end
                        end
                        local unsure = c.hidden or c.partial
                        local carried = false
                        if inCombat and st.up and frac < (st.frac or 1) then
                            -- in a fight the game can hide buffs: one that was up stays up until it runs out
                            local runsOut = st.exp and st.exp > 0 and now >= st.exp
                            if not runsOut then
                                frac, srcs, carried = st.frac or 1, st.srcs or srcs, true
                            end
                        end
                        if carried then cur.carried = (cur.carried or 0) + dt end
                        -- not found, but some buffs couldn't be read: only count it missing if it was missing before
                        local skip = frac == 0 and unsure and not (inCombat and st.up == false)
                        if not carried and frac > 0 and e then st.exp = e.exp end
                        if not skip then
                            local segsM = mr.s[key]
                            if not segsM then segsM = {}; mr.s[key] = segsM end
                            for seg, on in pairs(active) do
                                if on then
                                    local b = Bucket(segsM, seg)
                                    b.e = b.e + dt
                                    b.u = b.u + dt * frac
                                end
                            end
                            if bossRec then
                                bossRec.m[name] = bossRec.m[name] or {}
                                local bb = bossRec.m[name][key]
                                if not bb then bb = { e = 0, u = 0 }; bossRec.m[name][key] = bb end
                                bb.e = bb.e + dt
                                bb.u = bb.u + dt * frac
                            end
                            -- credit casters: the ones whose buff is on now, or whose buff it was before it fell off
                            if #srcs > 0 then
                                st.last = srcs
                                segsM.src = srcs[1]
                                segsM.srcs = segsM.srcs or {}
                                for _, s in ipairs(srcs) do segsM.srcs[s] = true end
                            end
                            local share = (d.kind == "count") and (1 / math.max(1, math.min(casters, d.cap or casters))) or 1
                            local on = {}
                            for _, s in ipairs(srcs) do on[s] = true end
                            for _, s in ipairs(d.from and st.last or {}) do
                                for seg, act in pairs(active) do
                                    if act then
                                        local cb = CasterSeg(s, key, seg)
                                        cb.p = cb.p + dt * share
                                        if on[s] then cb.u = cb.u + dt * share end
                                    end
                                end
                                cur.casters[s].class = cur.casters[s].class or (type(names[s]) == "string" and names[s] or nil)
                            end
                            -- drops and rebuffs
                            local up = frac >= 0.999
                            if st.up == true and not up then
                                st.downAt, st.segs = now, {}
                                for seg, act in pairs(active) do
                                    if act then st.segs[seg] = true; Bucket(segsM, seg).d = Bucket(segsM, seg).d + 1 end
                                end
                                if bossRec then
                                    st.boss = bossRec.m[name][key]
                                    st.boss.d = (st.boss.d or 0) + 1
                                end
                                for _, s in ipairs(d.from and st.srcs or {}) do
                                    if not on[s] then
                                        for seg in pairs(st.segs) do local cb = CasterSeg(s, key, seg); cb.d = cb.d + 1 end
                                    end
                                end
                            elseif st.up == false and up and st.downAt then
                                local rt = now - st.downAt
                                for seg in pairs(st.segs or {}) do
                                    local b = Bucket(segsM, seg)
                                    b.r, b.rs = b.r + 1, b.rs + rt
                                    if rt > b.rm then b.rm = rt end
                                end
                                if st.boss then
                                    local bb = st.boss
                                    bb.r, bb.rs = (bb.r or 0) + 1, (bb.rs or 0) + rt
                                    if rt > (bb.rm or 0) then bb.rm = rt end
                                end
                                local was = {}
                                for _, s in ipairs(st.srcs or {}) do was[s] = true end
                                for _, s in ipairs(d.from and srcs or {}) do
                                    if not was[s] then
                                        for seg in pairs(st.segs or {}) do
                                            local cb = CasterSeg(s, key, seg)
                                            cb.r, cb.rs = cb.r + 1, cb.rs + rt
                                        end
                                    end
                                end
                                st.downAt, st.segs, st.boss = nil, nil, nil
                            end
                            st.up, st.srcs = up, srcs
                            if not carried then st.frac = frac end
                        end
                    else
                        st.up, st.downAt, st.segs = nil, nil, nil
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Driver and events
---------------------------------------------------------------------------
local driver = CreateFrame("Frame")
local acc, zoneAcc = 0, 0
driver:SetScript("OnUpdate", function(_, el)
    if not ns.db then return end
    acc, zoneAcc = acc + el, zoneAcc + el
    if zoneAcc >= 30 then zoneAcc = 0; U.CheckZone() end
    if acc < 1 then return end
    acc = 0
    local now = GetTime()
    if not (recording and cur) then lastSample = now; return end
    local dt = lastSample and (now - lastSample) or 0
    lastSample = now
    if dt <= 0 or dt > SKIP_GAP then return end
    local ok, err = pcall(Sample, math.min(dt, MAX_STEP))
    if not ok then
        U.lastError = err
        if not U.warned then U.warned = true; ns.Print("uptime hit an error and skipped a moment: " .. tostring(err)) end
    end
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "UNIT_AURA",
    "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_LOGOUT" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, e, a, b, c, d, f)
    if not ns.db then return end
    if e == "UNIT_AURA" then
        if type(a) == "string" then dirty[a] = true end
    elseif e == "ENCOUNTER_START" then
        StartBoss(b)
    elseif e == "ENCOUNTER_END" then
        if boss and not boss.fallback then EndBoss(f == 1) elseif boss then boss.rec.ok = (f == 1); EndBoss(nil) end
    elseif e == "PLAYER_LOGOUT" then
        if cur then cur.last = Now() end
    else
        U.CheckZone()
    end
end)

---------------------------------------------------------------------------
-- Can buffs be read in combat on this client? (learned as you play)
---------------------------------------------------------------------------
-- returns "unknown" | "ok" | "hidden" | "mixed", and whether casters can be seen in combat
function U.Visibility()
    local p = DB().probe
    local n = p.cRead + p.cHidden
    local vis
    if n < 20 then vis = "unknown"
    elseif p.cHidden > n * 0.8 then vis = "hidden"
    elseif p.cHidden > n * 0.2 then vis = "mixed"
    else vis = "ok" end
    local sn = p.sRead + p.sHidden
    local src = sn < 20 and "unknown" or (p.sRead > sn * 0.3 and "ok" or "hidden")
    return vis, src
end

---------------------------------------------------------------------------
-- Summaries for the view and for chat
---------------------------------------------------------------------------
local function Required(info)
    return not info.o or ns.db.optionalCount
end

function U.RunTitle(run)
    local bits = { run.name or "Run" }
    if run.diff and run.diff ~= "" and run.diff ~= "Normal" then bits[#bits + 1] = run.diff end
    return table.concat(bits, " ")
end

-- seg: "all" | "combat" | "boss"; bossIdx: one boss pull, or nil for all of them
function U.Summary(run, seg, bossIdx)
    local S = { run = run, seg = seg, defs = {}, members = {}, casters = {}, e = 0, u = 0, drops = 0, rebuffs = 0, rs = 0 }
    local bs = bossIdx and run.bosses[bossIdx]
    S.secs = bs and bs.d or (run.secs[seg] or 0)
    S.boss = bs
    local order = {}
    for key, info in pairs(run.defs) do order[#order + 1] = { key = key, info = info } end
    table.sort(order, function(x, y)
        local cx = D.catByKey[x.info.c] and D.catByKey[x.info.c].order or 9
        local cy = D.catByKey[y.info.c] and D.catByKey[y.info.c].order or 9
        if cx ~= cy then return cx < cy end
        return (x.info.n or 99) < (y.info.n or 99)
    end)
    local byKey = {}
    for _, o in ipairs(order) do
        local dd = { key = o.key, title = o.info.t, icon = o.info.i, cat = o.info.c, optional = o.info.o, required = Required(o.info),
                     e = 0, u = 0, d = 0, r = 0, rs = 0, rm = 0, members = 0 }
        byKey[o.key] = dd
    end
    for name, m in pairs(run.members) do
        local row = { name = name, class = m.class, role = m.role, group = m.group, me = m.me, cells = {}, e = 0, u = 0, d = 0 }
        for key, dd in pairs(byKey) do
            local b
            if bs then b = bs.m[name] and bs.m[name][key]
            else b = m.s[key] and m.s[key][seg] end
            if b and (b.e or 0) >= 1 then
                local cell = { e = b.e, u = b.u, d = b.d or 0, r = b.r or 0, rs = b.rs or 0, rm = b.rm or 0,
                               src = m.s[key] and m.s[key].src }
                row.cells[key] = cell
                dd.e, dd.u = dd.e + b.e, dd.u + b.u
                dd.d, dd.r, dd.rs = dd.d + cell.d, dd.r + cell.r, dd.rs + cell.rs
                if cell.rm > dd.rm then dd.rm = cell.rm end
                dd.members = dd.members + 1
                row.d = row.d + cell.d
            end
        end
        if next(row.cells) then S.members[#S.members + 1] = row end
    end
    for _, o in ipairs(order) do
        local dd = byKey[o.key]
        if dd.e >= 1 then
            dd.pct = dd.u / dd.e
            dd.never = dd.u < 0.5
            S.defs[#S.defs + 1] = dd
            if dd.required and not dd.never then S.e, S.u = S.e + dd.e, S.u + dd.u end
            S.drops, S.rebuffs, S.rs = S.drops + dd.d, S.rebuffs + dd.r, S.rs + dd.rs
        end
    end
    S.pct = S.e > 0 and (S.u / S.e) or nil
    -- buffs nobody had go to the bottom of the list
    local ranked = {}
    for i, dd in ipairs(S.defs) do ranked[i] = { dd = dd, i = i } end
    table.sort(ranked, function(x, y)
        if x.dd.never ~= y.dd.never then return not x.dd.never end
        return x.i < y.i
    end)
    for i, x in ipairs(ranked) do S.defs[i] = x.dd end
    -- each player's own number: required buffs that someone actually cast
    for _, row in ipairs(S.members) do
        for key, cell in pairs(row.cells) do
            local dd = byKey[key]
            if dd.required and not dd.never then row.e, row.u = row.e + cell.e, row.u + cell.u end
        end
        row.pct = row.e > 0 and (row.u / row.e) or nil
    end
    -- buffers: whose buffs these were (not per boss: a pull is too short to judge a buffer on)
    if not bs then
        for name, c in pairs(run.casters) do
            local cr = { name = name, class = c.class or (run.members[name] and run.members[name].class), keys = {}, u = 0, p = 0, d = 0, r = 0, rs = 0 }
            for key, segs in pairs(c.d) do
                local b = segs[seg]
                if b and byKey[key] and ((b.p or 0) >= 1 or (b.r or 0) > 0) then
                    cr.keys[#cr.keys + 1] = { key = key, title = byKey[key].title, icon = byKey[key].icon, u = b.u, p = b.p, d = b.d, r = b.r, rs = b.rs,
                                              pct = b.p > 0 and b.u / b.p or nil }
                    cr.u, cr.p, cr.d, cr.r, cr.rs = cr.u + b.u, cr.p + b.p, cr.d + b.d, cr.r + b.r, cr.rs + b.rs
                end
            end
            if #cr.keys > 0 then
                local covered = {}
                for mname, m in pairs(run.members) do
                    for _, k in ipairs(cr.keys) do
                        local sk = m.s[k.key]
                        if sk and (sk.src == name or (sk.srcs and sk.srcs[name])) then covered[mname] = true end
                    end
                end
                cr.covered = 0
                for _ in pairs(covered) do cr.covered = cr.covered + 1 end
                cr.pct = cr.p > 0 and cr.u / cr.p or nil
                table.sort(cr.keys, function(x, y) return (x.p or 0) > (y.p or 0) end)
                S.casters[#S.casters + 1] = cr
            end
        end
        -- best kept up first; on a tie the faster rebuffer, then fewer drops, then more players covered
        table.sort(S.casters, function(x, y)
            local px, py = x.pct or 0, y.pct or 0
            if math.abs(px - py) > 0.005 then return px > py end
            local ax, ay = x.r > 0 and x.rs / x.r or nil, y.r > 0 and y.rs / y.r or nil
            if ax and ay and math.abs(ax - ay) >= 1 then return ax < ay end
            if x.d ~= y.d then return x.d < y.d end
            if x.covered ~= y.covered then return x.covered > y.covered end
            return x.name < y.name
        end)
        -- the top buffer needs real work behind the number: at least 5 minutes of buff time
        local top = S.casters[1]
        if top and (top.p or 0) >= 300 and (top.pct or 0) >= 0.9 then S.top = top end
    end
    return S
end

function U.SegText(seg)
    return seg == "boss" and "during boss fights" or (seg == "combat" and "during fights" or "over the whole run")
end

function U.PostSummary(run, seg, bossIdx)
    local S = U.Summary(run, seg, bossIdx)
    if #S.defs == 0 then ns.Print("nothing to post yet " .. U.SegText(seg) .. ".") return end
    local where = S.boss and ("against " .. S.boss.n) or U.SegText(seg)
    local lines = {}
    local bits, never = {}, {}
    for _, dd in ipairs(S.defs) do
        if dd.never then never[#never + 1] = dd.title
        else
            bits[#bits + 1] = dd.title .. " " .. math.floor(dd.pct * 100 + 0.5) .. "%" .. (dd.d > 0 and (" (" .. dd.d .. " drop" .. (dd.d == 1 and "" or "s") .. ")") or "")
        end
    end
    if #bits == 0 then ns.Print("no buffs were up " .. where .. ".") return end
    lines[#lines + 1] = "Buff uptime " .. where .. " - " .. U.RunTitle(run) .. " (" .. ns.Fmt(S.secs) .. "): " .. table.concat(bits, ", ")
    -- the lowest player and buff pairs worth a look
    local low = {}
    for _, row in ipairs(S.members) do
        for key, cell in pairs(row.cells) do
            local p = cell.u / cell.e
            if p < 0.9 and cell.e >= 30 then
                local dd
                for _, x in ipairs(S.defs) do if x.key == key then dd = x end end
                if dd and dd.required and not dd.never then low[#low + 1] = { name = row.name, title = dd.title, p = p } end
            end
        end
    end
    table.sort(low, function(x, y) return x.p < y.p end)
    if #low > 0 then
        local lb = {}
        for i = 1, math.min(4, #low) do lb[#lb + 1] = low[i].name .. " " .. low[i].title .. " " .. math.floor(low[i].p * 100 + 0.5) .. "%" end
        lines[#lines + 1] = "Lowest: " .. table.concat(lb, ", ")
    end
    if S.top then
        local t = S.top
        lines[#lines + 1] = "Top buffer: " .. t.name .. " - " .. math.floor(t.pct * 100 + 0.5) .. "% kept up" ..
            (t.r > 0 and (", " .. t.r .. " rebuff" .. (t.r == 1 and "" or "s") .. ", " .. ns.Fmt(t.rs / t.r) .. " on average") or "")
    end
    if #never > 0 then lines[#lines + 1] = "Not cast: " .. table.concat(never, ", ") end
    local ch = ns.ReportChannel()
    for _, l in ipairs(lines) do
        local text = "[Muster] " .. l
        if #text > 250 then text = text:sub(1, 247) .. "..." end
        if ch then SendChatMessage(text, ch) else ns.Print(l) end
    end
end

-- for tests
U._sample = function(dt) if cur then Sample(dt) end end
U._live = live
