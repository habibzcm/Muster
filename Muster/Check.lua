-- Muster - Check: readiness ring, the group at a glance, and who has to cast what on whom.
local ADDON_NAME, ns = ...
local W, D, UI = ns.W, ns.Data, ns.UI
local C = W.C

local GAP = 12

function UI.BuildCheck(parent)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v:Hide()
    local scroll = W.Scroll(v)
    scroll:SetAllPoints()
    scroll.viewH = UI.CH
    local body = scroll.body
    local base = body:GetFrameLevel() or 1
    -- widths follow the window; Layout() recomputes them after a resize
    local HW, TOPH = 296, 236
    local BW, GW, RW, LW, GAW
    local function Dims()
        BW = UI.CW - 12
        GW = BW - GAP - HW
        RW = math.max(310, math.min(400, math.floor(BW * 0.33)))
        LW = BW - GAP - RW
        GAW = GW - 32
    end
    Dims()

    -----------------------------------------------------------------------
    -- Readiness hero
    -----------------------------------------------------------------------
    local hero = W.Panel(body, HW, TOPH, 16)
    hero:SetPoint("TOPLEFT", 0, 0)
    local hc = UI.Caption(hero, "Readiness")
    hc:SetPoint("TOPLEFT", 20, -20)
    hero.glow = W.Glow(hero, C.accent, 220, 220, 0.18)
    hero.glow:SetPoint("CENTER", hero, "TOPLEFT", 88, -112)
    hero.ring = W.Ring(hero, 140, 44, 7)
    hero.ring:SetPoint("TOPLEFT", 18, -42)
    hero.pct = W.Text(hero, 30, "S", "-", C.text, "CENTER")
    hero.pct:SetPoint("CENTER", hero.ring, "CENTER", 0, 6)
    hero.pctL = W.Text(hero, 10, "M", "COVERED", C.muted, "CENTER")
    hero.pctL:SetPoint("TOP", hero.pct, "BOTTOM", 0, -3)
    hero.stats = {}
    for i, lab in ipairs({ "missing", "running out", "not here" }) do
        local y = -46 - (i - 1) * 52
        local n = W.Text(hero, 22, "S", "0", C.text)
        n:SetPoint("TOPLEFT", 182, y)
        local l = W.Text(hero, 10, "M", lab:upper(), C.muted)
        l:SetPoint("TOPLEFT", n, "BOTTOMLEFT", 1, -3)
        local dot = W.Dot(hero, 6, C.good)
        dot:SetPoint("LEFT", n, "RIGHT", 8, 2)
        hero.stats[i] = { n = n, l = l, dot = dot }
    end
    hero.foot = W.Text(hero, 11, "M", "", C.sec)
    hero.foot:SetPoint("BOTTOMLEFT", 20, 18)

    -----------------------------------------------------------------------
    -- Group grid
    -----------------------------------------------------------------------
    local grid = W.Panel(body, GW, TOPH, 16)
    grid:SetPoint("TOPLEFT", HW + GAP, 0)
    grid.cap = UI.Caption(grid, "Group")
    grid.cap:SetPoint("TOPLEFT", 20, -20)
    grid.hint = W.Text(grid, 10, "R", "Click a player for details", C.muted, "RIGHT")
    grid.hint:SetPoint("TOPRIGHT", -20, -19)
    local GX, GY, GAH = 16, -44, TOPH - 44 - 16
    local gbase = grid:GetFrameLevel() or 1

    local function MemberTip(self)
        local m = self.m
        if not m then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local cc = UI.ClassColor(m)
        GameTooltip:SetText(m.name, cc[1], cc[2], cc[3])
        local bits = { D.classNames[m.class or ""] or "" }
        if m.role ~= "NONE" then bits[#bits + 1] = D.roleText[m.role] end
        if ns.snap.raid then bits[#bits + 1] = "Group " .. (m.group or 1) end
        GameTooltip:AddLine(table.concat(bits, "  ·  "), C.sec[1], C.sec[2], C.sec[3])
        local _, col, txt = UI.Status(m)
        GameTooltip:AddLine(txt, col[1], col[2], col[3])
        if #m.need > 0 then
            local t = {}
            for _, d in ipairs(m.need) do t[#t + 1] = d.title end
            GameTooltip:AddLine("Needs " .. table.concat(t, ", "), C.text2[1], C.text2[2], C.text2[3], true)
        end
        GameTooltip:Show()
    end

    local bigPool = W.Pool(function()
        local t = CreateFrame("Button", nil, grid)
        t:SetFrameLevel(gbase + 2)
        t.p = W.Panel(t, 100, GAH, 12)
        t.p:SetAllPoints()
        t.p:SetFrameLevel(gbase + 2)
        t.glow = W.Glow(t, C.accent, 96, 64, 0.2)
        t.glow:SetPoint("CENTER", t, "TOP", 0, -38)
        t.glow:SetFrameLevel(gbase + 3)
        t.cls = W.IconTile(t, 42)
        t.cls:SetPoint("TOP", 0, -16)
        t.cls:SetFrameLevel(gbase + 4)
        t.name = W.Text(t, 13, "S", "", C.text, "CENTER")
        t.name:SetPoint("TOP", 0, -66)
        t.name:SetWordWrap(false)
        t.role = W.Text(t, 10, "M", "", C.muted, "CENTER")
        t.role:SetPoint("TOP", t.name, "BOTTOM", 0, -3)
        t.state = UI.Pill(t)
        t.state:SetFrameLevel(gbase + 4)
        t.miss = {}
        for i = 1, 4 do
            local m = W.IconTile(t, 20)
            m:SetFrameLevel(gbase + 4)
            t.miss[i] = m
        end
        t.more = W.Text(t, 10, "S", "", C.bad)
        t:SetScript("OnClick", function(self) if self.m then UI.ShowPlayer(self.m) end end)
        t:SetScript("OnEnter", function(self) self.p:SetTint(self.cc, 0.16, self.cc); MemberTip(self) end)
        t:SetScript("OnLeave", function(self) self.p:SetTint(self.cc, 0.07, self.edge); GameTooltip:Hide() end)
        return t
    end)
    local smallPool = W.Pool(function()
        local t = CreateFrame("Button", nil, grid)
        t:SetFrameLevel(gbase + 2)
        t:SetHeight(30)
        t.bg = W.Round(t, C.card, 8)
        t.barF = CreateFrame("Frame", nil, t)
        t.barF:SetPoint("TOPLEFT", 4, -6); t.barF:SetPoint("BOTTOMLEFT", 4, 6); t.barF:SetWidth(3)
        t.bar = W.Round(t.barF, C.text, 1, "ARTWORK")
        t.name = W.Text(t, 11, "M", "", C.text)
        t.name:SetPoint("LEFT", 13, 0)
        t.name:SetWordWrap(false)
        t.badge = W.Chip(t, "", C.bad, C.track)
        t.badge:SetHeight(16)
        t.badge:SetPoint("RIGHT", -5, 0)
        t.badge:SetFrameLevel(gbase + 4)
        t.ok = W.Icon(t, "check", 12, C.good)
        t.ok:SetPoint("RIGHT", -8, 0)
        t:SetScript("OnClick", function(self) if self.m then UI.ShowPlayer(self.m) end end)
        t:SetScript("OnEnter", function(self) self.bg:SetColor(C.hover); MemberTip(self) end)
        t:SetScript("OnLeave", function(self) self.bg:SetColor(self.base); GameTooltip:Hide() end)
        return t
    end)

    local function SortMembers(list)
        table.sort(list, function(a, b)
            local ra, rb = D.roleOrder[a.role] or 4, D.roleOrder[b.role] or 4
            if ra ~= rb then return ra < rb end
            return a.name < b.name
        end)
    end

    local function FillGrid(s)
        bigPool:ReleaseAll(); smallPool:ReleaseAll()
        local members = {}
        for _, m in ipairs(s.members) do members[#members + 1] = m end
        if #members <= 5 then
            SortMembers(members)
            local n = 5
            local tw = math.floor((GAW - (n - 1) * 10) / n)
            for i, m in ipairs(members) do
                local t = bigPool:Acquire()
                t.m = m
                t:SetSize(tw, GAH)
                t:SetPoint("TOPLEFT", grid, "TOPLEFT", GX + (i - 1) * (tw + 10), GY)
                local cc = UI.ClassColor(m)
                local key, col, txt = UI.Status(m)
                t.cc, t.edge = cc, (key == "good") and nil or col
                t.p:SetTint(cc, 0.07, t.edge)
                t.glow:SetGlow(cc, (key == "off") and 0.05 or (m.class == "PRIEST" and 0.10 or 0.20))
                t.cls:SetIcon(D.classIcons[m.class or ""] or D.QUESTION, cc, key == "off")
                t.name:SetText(m.name)
                t.name:SetWidth(tw - 12)
                W.SetColor(t.name, key == "off" and C.muted or cc)
                local rb = {}
                if m.role ~= "NONE" then rb[#rb + 1] = D.roleText[m.role] end
                if m.me then rb[#rb + 1] = "you" end
                if m.online and not m.dead and not m.range then rb[#rb + 1] = "far" end
                t.role:SetText(table.concat(rb, "  ·  "))
                local short = key == "bad" and (m.missingN .. " missing") or (key == "warn" and (#m.soonList .. " expiring") or txt)
                t.state:Status(short, col)
                t.state:ClearAllPoints()
                t.state:SetPoint("TOP", t, "TOP", 0, -104)
                for _, x in ipairs(t.miss) do x:Hide() end
                t.more:SetText("")
                local list = {}
                for _, d in ipairs(m.need) do list[#list + 1] = { d = d, c = C.bad } end
                for _, x in ipairs(m.soonList) do list[#list + 1] = { d = x.d, c = C.warn } end
                local shown = math.min(#list, 4)
                local rowW = shown * 20 + (shown - 1) * 4
                for j = 1, shown do
                    local it = t.miss[j]
                    it:ClearAllPoints()
                    it:SetPoint("TOPLEFT", t, "TOPLEFT", math.floor((tw - rowW) / 2) + (j - 1) * 24, -138)
                    it:SetIcon(list[j].d.icon, list[j].c, list[j].c == C.bad)
                    if list[j].c == C.bad then it.icon:SetAlpha(0.6) end
                    it:Show()
                end
                if #list > 4 then
                    t.more:SetText("+" .. (#list - 4))
                    t.more:ClearAllPoints()
                    t.more:SetPoint("TOP", t, "TOP", 0, -164)
                end
            end
            for i = #members + 1, n do
                -- empty seat
                local t = bigPool:Acquire()
                t.m = nil
                t:SetSize(tw, GAH)
                t:SetPoint("TOPLEFT", grid, "TOPLEFT", GX + (i - 1) * (tw + 10), GY)
                t.cc, t.edge = C.muted, nil
                t.p:SetTint(nil); t.glow:SetGlow(C.muted, 0)
                t.cls:SetIcon(D.QUESTION, C.line, true); t.cls.icon:SetAlpha(0.15)
                t.name:SetText("Open spot"); W.SetColor(t.name, C.muted)
                t.role:SetText("")
                t.state:Hide()
                for _, x in ipairs(t.miss) do x:Hide() end
                t.more:SetText("")
            end
            return
        end
        -- raid: one column per party, like raid frames
        local groups, order = {}, {}
        for _, m in ipairs(members) do
            local g = m.group or 1
            if not groups[g] then groups[g] = {}; order[#order + 1] = g end
            table.insert(groups[g], m)
        end
        table.sort(order)
        local cols = math.max(1, #order)
        local cw = math.floor((GAW - (cols - 1) * 8) / cols)
        for ci, g in ipairs(order) do
            local list = groups[g]
            SortMembers(list)
            for ri, m in ipairs(list) do
                if ri > 5 then break end
                local t = smallPool:Acquire()
                t.m = m
                t:SetWidth(cw)
                t:SetPoint("TOPLEFT", grid, "TOPLEFT", GX + (ci - 1) * (cw + 8), GY - (ri - 1) * 34)
                local cc = UI.ClassColor(m)
                local key, col = UI.Status(m)
                t.base = key == "bad" and UI.Tint(C.bad, 0.12) or (key == "warn" and UI.Tint(C.warn, 0.10) or C.card)
                t.bg:SetColor(t.base)
                t.bar:SetColor(key == "off" and C.muted or cc)
                t.name:SetText(m.name)
                t.name:SetWidth(cw - 40)
                W.SetColor(t.name, key == "off" and C.muted or cc)
                t.badge:Hide(); t.ok:Hide()
                if key == "bad" then t.badge:SetText(tostring(m.missingN), C.bad, UI.Tint(C.bad, 0.3)); t.badge:Show()
                elseif key == "warn" then t.badge:SetText(tostring(#m.soonList), C.warn, UI.Tint(C.warn, 0.3)); t.badge:Show()
                elseif key == "good" then t.ok:Show() end
            end
        end
    end

    -----------------------------------------------------------------------
    -- To-do: cards per caster
    -----------------------------------------------------------------------
    local cards = W.Pool(function()
        local c = W.Panel(body, LW, 80, 16)
        c:SetFrameLevel(base + 1)
        c.glow = W.Glow(c, C.accent, 100, 76, 0.2)
        c.glow:SetPoint("CENTER", c, "TOPLEFT", 34, -38)
        c.tile = W.IconTile(c, 36)
        c.tile:SetPoint("TOPLEFT", 16, -14)
        c.glyph = W.Icon(c.tile, "bolt", 16, C.accent)
        c.glyph:SetPoint("CENTER")
        c.title = W.Text(c, 14, "S", "", C.text)
        c.title:SetPoint("TOPLEFT", 64, -16)
        c.sub = W.Cell(c, 11, "R", 200, C.sec)
        c.sub:SetPoint("TOPLEFT", 64, -35)
        c.badge = UI.Pill(c)
        c.badge:SetPoint("TOPRIGHT", -16, -20)
        c.badge:SetFrameLevel(base + 3)
        c.done = W.Text(c, 11, "M", "", C.good)
        c.doneIcon = W.Icon(c, "check", 12, C.good)
        return c
    end)
    local lines = W.Pool(function()
        local l = CreateFrame("Frame", nil, body)
        l:SetFrameLevel(base + 4)
        l:SetHeight(28)
        l:EnableMouse(true)
        l.hover = W.Round(l, C.hover, 8)
        l.hover:SetShown(false)
        l.tile = W.IconTile(l, 26)
        l.tile:SetPoint("TOPLEFT", 6, -3)
        l.title = W.Text(l, 12, "S", "", C.text)
        l.title:SetPoint("TOPLEFT", 42, -9)
        l.title:SetWordWrap(false)
        l.tag = W.Text(l, 10, "R", "", C.muted)
        l.tag:SetPoint("LEFT", l.title, "RIGHT", 7, 0)
        l.right = W.Text(l, 11, "S", "", C.sec, "RIGHT")
        l.right:SetPoint("TOPRIGHT", -8, -9)
        l.bar = W.Bar(l, 64, 5)
        l.bar:SetPoint("RIGHT", l.right, "LEFT", -10, 0)
        l.castBtn = W.Button(l, { text = "Cast", icon = "bolt", h = 24, size = 10, style = "accent" })
        l.castBtn:SetPoint("TOPRIGHT", -6, -5)
        l.castBtn:SetFrameLevel(base + 7)
        l.castBtn:SetScript("OnEnter", function(self) if ns.Cast then ns.Cast.Hover(self) end end)
        l.castBtn:Hide()
        l:SetScript("OnEnter", function(self) self.hover:SetShown(true); self.hover:SetColor(C.hover, 0.35); if self.d then UI.BuffTooltip(self.tile, self.d) end end)
        l:SetScript("OnLeave", function(self) self.hover:SetShown(false); GameTooltip:Hide() end)
        l:SetScript("OnMouseUp", function(self) if self.d then UI.RosterFilter(self.d.key) end end)
        return l
    end)
    local chips = W.Pool(function()
        local ch = UI.NameChip(body)
        ch:SetFrameLevel(base + 6)
        ch:EnableMouse(true)
        ch.castIcon = W.Icon(ch, "bolt", 9, C.text)
        ch.castIcon:SetPoint("RIGHT", -7, 0)
        ch.castIcon:Hide()
        ch:SetScript("OnEnter", function(self)
            if ns.Cast and ns.Cast.Hover(self) then return end
            if not self.m then return end
            local cc = UI.ClassColor(self.m)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.m.name, cc[1], cc[2], cc[3])
            if not self.m.range then GameTooltip:AddLine("Out of range", C.warn[1], C.warn[2], C.warn[3]) end
            GameTooltip:AddLine("Click for all of their buffs.", C.muted[1], C.muted[2], C.muted[3])
            GameTooltip:Show()
        end)
        ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ch:SetScript("OnMouseUp", function(self) if self.m then UI.ShowPlayer(self.m) end end)
        return ch
    end)
    local seps = W.Pool(function()
        local f = CreateFrame("Frame", nil, body)
        f:SetFrameLevel(base + 3)
        f:SetHeight(1)
        f.t = f:CreateTexture(nil, "ARTWORK"); f.t:SetAllPoints()
        f.t:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.6)
        return f
    end)
    local rows = W.Pool(function()
        local r = CreateFrame("Frame", nil, body)
        r:SetFrameLevel(base + 4)
        r:SetHeight(34)
        r:EnableMouse(true)
        r.tile = W.IconTile(r, 26)
        r.tile:SetPoint("LEFT", 0, 0)
        r.name = W.Cell(r, 12, "S", 130, C.text)
        r.name:SetPoint("LEFT", 36, 7)
        r.what = W.Cell(r, 10, "R", 150, C.muted)
        r.what:SetPoint("LEFT", 36, -8)
        r.time = UI.Pill(r)
        r.time:SetPoint("RIGHT", 0, 0)
        r:SetScript("OnEnter", function(self) if self.d then UI.BuffTooltip(self, self.d, self.m, self.st or "soon", nil, self.left) end end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnMouseUp", function(self) if self.m then UI.ShowPlayer(self.m) end end)
        return r
    end)

    local function Flow(items, x0, y, maxW, def)
        local x, used = x0, 1
        for _, it in ipairs(items) do
            local ch = chips:Acquire()
            ch.m = it.m
            ch:SetText(it.text, it.color, it.bg)
            local castable = ns.Cast and ns.Cast.Bind(ch, def, it.m, { wheel = scroll }) or false
            ch.castIcon:SetShown(castable)
            if castable then ch:SetWidth(ch:GetWidth() + 12) end
            local w = ch:GetWidth()
            if x > x0 and x + w > x0 + maxW then x = x0; y = y - 27; used = used + 1 end
            ch:SetPoint("TOPLEFT", body, "TOPLEFT", x, y)
            x = x + w + 6
        end
        return used
    end

    local function ChipsFor(c, q, playerHit)
        local out = {}
        local function ok(m) return q == "" or not playerHit or m.name:lower():find(q, 1, true) end
        for _, m in ipairs(c.missing) do
            if ok(m) then
                local col = UI.ClassColor(m)
                if not m.range then col = W.Mix(col, C.muted, 0.5) end
                out[#out + 1] = { m = m, text = m.name, color = col, bg = UI.Tint(C.bad, 0.30) }
            end
        end
        for _, m in ipairs(c.partial) do
            if ok(m) then
                local _, _, _, have, need = ns.StateOf(m, c.def)
                out[#out + 1] = { m = m, text = m.name .. "  " .. (have or 0) .. "/" .. (need or 0), color = UI.ClassColor(m), bg = UI.Tint(C.warn, 0.24) }
            end
        end
        for _, s in ipairs(c.soon) do
            if ok(s.m) then out[#out + 1] = { m = s.m, text = s.m.name .. "  " .. ns.Fmt(s.left), color = C.warn, bg = UI.Tint(C.warn, 0.18) } end
        end
        for _, m in ipairs(c.unknown) do
            if ok(m) then out[#out + 1] = { m = m, text = m.name .. "  ?", color = C.sec, bg = C.track } end
        end
        return out
    end

    local function Busy(c) return c.todo > 0 or #c.soon > 0 or #c.unknown > 0 end

    -- one caster card. returns new y
    local function Card(y, title, sub, icon, glyph, accent, items, mine)
        local busy, done = {}, {}
        for _, c in ipairs(items) do
            if Busy(c) then busy[#busy + 1] = c else done[#done + 1] = c end
        end
        if #busy + #done == 0 then return y end
        table.sort(busy, function(a, b) return a.def.order < b.def.order end)
        local card = cards:Acquire()
        card:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
        card:SetWidth(LW)
        card.sub:SetWidth(LW - 220)
        card.title:SetText(title)
        if mine and ns.db.castEnabled and #busy > 0 then
            sub = (sub and sub ~= "" and (sub .. "  ·  ") or "") .. "Click a name to cast, Shift-click for their party"
        end
        card.sub:SetText(sub or "")
        if icon then
            card.tile:SetIcon(icon, accent or C.edge); card.tile.icon:Show(); card.glyph:SetText("")
        else
            card.tile:SetIcon(nil, C.edge); card.tile.icon:Hide(); card.glyph:SetIcon(glyph or "bolt")
        end
        card.glow:SetGlow(accent or C.accent, 0.22)
        card.badge:Show()
        local todo = 0
        for _, c in ipairs(busy) do if ns.Required(c.def) then todo = todo + c.todo end end
        if todo > 0 then card.badge:Status(todo .. " to hand out", C.bad)
        elseif #busy > 0 then card.badge:Status("Running out", C.warn)
        else card.badge:Status("All done", C.good) end
        local cy = y - 62
        for i, c in ipairs(busy) do
            if i > 1 then
                local sp = seps:Acquire()
                sp:SetPoint("TOPLEFT", body, "TOPLEFT", 18, cy + 4)
                sp:SetWidth(LW - 36)
            end
            local d = c.def
            local l = lines:Acquire()
            l.castBtn:Hide(); if ns.Cast then ns.Cast.Bind(l.castBtn, nil) end
            l.right:ClearAllPoints(); l.right:SetPoint("TOPRIGHT", -8, -9)
            l.d = d
            l:SetPoint("TOPLEFT", body, "TOPLEFT", 12, cy)
            l:SetWidth(LW - 24)
            local col = c.todo > 0 and C.bad or (#c.soon > 0 and C.warn or C.sec)
            l.tile:SetIcon(d.icon, W.Mix(C.edge, col, 0.6))
            l.title:SetWidth(0)
            l.title:SetText(d.title)
            W.SetColor(l.title, C.text)
            l.tag:SetText(d.optional and "optional" or ((d.wants and d.wants ~= "all") and UI.WantsText(d):lower() or ""))
            l.bar:Hide()
            if c.todo > 0 then l.right:SetText(c.todo .. (c.todo == 1 and " needs it" or " need it")); W.SetColor(l.right, C.bad)
            elseif #c.soon > 0 then l.right:SetText(#c.soon .. " running out"); W.SetColor(l.right, C.warn)
            else l.right:SetText(#c.unknown .. " unreadable"); W.SetColor(l.right, C.sec) end
            local list = ChipsFor(c, "", false)
            -- your own class: a button for the group version (or the cast itself for shouts and auras)
            l.castBtn:Hide()
            if mine and ns.Cast then
                local SPd = ns.Spells.byDef[d.key]
                local target
                if SPd and SPd.self then
                    target = nil
                    if ns.Cast.Bind(l.castBtn, d, nil, { wheel = scroll }) then
                        l.castBtn:SetLabel("Cast"); l.castBtn:Show()
                    end
                elseif c.todo > 0 then
                    -- the player whose party is missing it most
                    local best, bestN = nil, 0
                    for _, m in ipairs(c.missing) do
                        local n = 0
                        for _, x in ipairs(c.missing) do
                            if not ns.snap.raid or (x.group or 1) == (m.group or 1) then n = n + 1 end
                        end
                        if n > bestN and m.online and not m.dead then best, bestN = m, n end
                    end
                    if best and ns.Cast.Bind(l.castBtn, d, best, { groupOnly = true, wheel = scroll }) then
                        local p = ns.Cast.Plan(d, best, { groupOnly = true })
                        if p and p.groupOnly then
                            l.castBtn:SetLabel(ns.snap.raid and ("Group " .. (best.group or 1)) or "Party")
                            l.castBtn:Show()
                        else
                            ns.Cast.Bind(l.castBtn, nil)
                        end
                    end
                end
                if l.castBtn:IsShown() then
                    l.right:ClearAllPoints(); l.right:SetPoint("RIGHT", l.castBtn, "LEFT", -10, 0)
                end
            end
            if not l.castBtn:IsShown() then
                l.right:ClearAllPoints(); l.right:SetPoint("TOPRIGHT", -8, -9)
            end
            local used = Flow(list, 54, cy - 32, LW - 54 - 20, mine and d or nil)
            local h = 32 + used * 27 + 6
            l:SetHeight(h)
            cy = cy - h - 4
        end
        if #done > 0 then
            local names = {}
            for _, c in ipairs(done) do names[#names + 1] = c.def.title end
            card.doneIcon:ClearAllPoints()
            card.doneIcon:SetPoint("TOPLEFT", card, "TOPLEFT", 20, -(y - cy) - 4)
            card.done:ClearAllPoints()
            card.done:SetPoint("LEFT", card.doneIcon, "RIGHT", 6, 0)
            card.done:SetWidth(LW - 60)
            card.done:SetWordWrap(false)
            card.done:SetText((#busy > 0 and "Also covered: " or "Everyone has ") .. table.concat(names, ", "))
            card.done:Show(); card.doneIcon:Show()
            cy = cy - 28
        else
            card.done:Hide(); card.doneIcon:Hide()
        end
        local h = y - cy + 10
        card:Resize(LW, h)
        return y - h - GAP
    end

    -- right column -------------------------------------------------------------
    local exp = W.Panel(body, RW, 100, 16)
    exp:SetFrameLevel(base + 1)
    exp.cap = UI.Caption(exp, "Running out")
    exp.cap:SetPoint("TOPLEFT", 18, -20)
    exp.count = UI.Pill(exp)
    exp.count:SetPoint("TOPRIGHT", -16, -14)
    exp.none = W.Text(exp, 11, "R", "", C.muted)
    exp.none:SetPoint("TOPLEFT", 18, -48)
    exp.none:SetWidth(RW - 36)
    exp.none:SetJustifyH("LEFT")

    local na = W.Panel(body, RW, 100, 16)
    na:SetFrameLevel(base + 1)
    na.cap = UI.Caption(na, "Nobody here can cast")
    na.cap:SetPoint("TOPLEFT", 18, -20)

    local cov = W.Panel(body, RW, 100, 16)
    cov:SetFrameLevel(base + 1)
    cov.cap = UI.Caption(cov, "Coverage")
    cov.cap:SetPoint("TOPLEFT", 18, -20)

    local function Right(y0, s)
        local x = LW + GAP
        local y = y0
        -- running out
        exp:ClearAllPoints(); exp:SetPoint("TOPLEFT", body, "TOPLEFT", x, y); exp:SetWidth(RW)
        local cy = y - 48
        if #s.expiring == 0 then
            exp.none:SetWidth(RW - 36)
            exp.none:SetText("Nothing runs out in the next " .. ns.Fmt(ns.db.expireSecs) .. ".")
            exp.none:Show(); exp.count:Hide()
            cy = cy - 24
        else
            exp.none:Hide()
            exp.count:Status(tostring(#s.expiring), C.warn); exp.count:Show()
            for i, it in ipairs(s.expiring) do
                if i > 10 then break end
                local r = rows:Acquire()
                r.m, r.d, r.left, r.st = it.m, it.d, it.left, "soon"
                r:SetPoint("TOPLEFT", body, "TOPLEFT", x + 18, cy)
                r:SetWidth(RW - 36)
                r.tile:SetIcon(it.d.icon, C.warn)
                r.name:SetText(it.m.name); W.SetColor(r.name, UI.ClassColor(it.m))
                r.what:SetText(it.d.title)
                r.time:Status(ns.Fmt(it.left), C.warn)
                cy = cy - 38
            end
        end
        local h = y - cy + 10
        exp:Resize(nil, h)
        y = y - h - GAP

        -- coverage bars
        cov:ClearAllPoints(); cov:SetPoint("TOPLEFT", body, "TOPLEFT", x, y); cov:SetWidth(RW)
        local cl = {}
        for _, c in ipairs(s.cards) do if c.provided and c.eligible > 0 and ns.Required(c.def) then cl[#cl + 1] = c end end
        table.sort(cl, function(a, b)
            local ra, rb = a.covered / a.eligible, b.covered / b.eligible
            if ra ~= rb then return ra < rb end
            return a.def.order < b.def.order
        end)
        cy = y - 46
        for _, c in ipairs(cl) do
            local l = lines:Acquire()
            l.castBtn:Hide(); if ns.Cast then ns.Cast.Bind(l.castBtn, nil) end
            l.right:ClearAllPoints(); l.right:SetPoint("TOPRIGHT", -8, -9)
            l.d = c.def
            l:SetPoint("TOPLEFT", body, "TOPLEFT", x + 10, cy)
            l:SetWidth(RW - 20)
            l:SetHeight(32)
            local ratio = c.covered / c.eligible
            local col = ratio >= 1 and C.good or (ratio >= 0.5 and C.warn or C.bad)
            l.tile:SetIcon(c.def.icon, W.Mix(C.edge, col, 0.5))
            l.title:SetText(c.def.title); W.SetColor(l.title, C.text2)
            l.title:SetWidth(RW - 20 - 42 - 120)
            l.tag:SetText("")
            l.right:SetText(c.covered .. "/" .. c.eligible); W.SetColor(l.right, col)
            l.bar:Show(); l.bar:SetValue(ratio, col)
            cy = cy - 32
        end
        if #cl == 0 then cy = cy - 20 end
        h = y - cy + 12
        cov:Resize(nil, h)
        y = y - h - GAP

        -- nobody can cast
        if #s.unavailable > 0 and not ns.db.hideIdle then
            na:Show()
            na:ClearAllPoints(); na:SetPoint("TOPLEFT", body, "TOPLEFT", x, y); na:SetWidth(RW); na:SetWidth(RW)
            cy = y - 46
            for _, c in ipairs(s.unavailable) do
                local l = lines:Acquire()
            l.castBtn:Hide(); if ns.Cast then ns.Cast.Bind(l.castBtn, nil) end
            l.right:ClearAllPoints(); l.right:SetPoint("TOPRIGHT", -8, -9)
                l.d = c.def
                l:SetPoint("TOPLEFT", body, "TOPLEFT", x + 10, cy)
                l:SetWidth(RW - 20)
                l:SetHeight(32)
                l.tile:SetIcon(c.def.icon, C.line, true)
                l.title:SetWidth(0)
                l.title:SetText(c.def.title); W.SetColor(l.title, C.sec)
                l.tag:SetText("")
                l.bar:Hide()
                l.right:SetText("no " .. UI.FromText(c.def)); W.SetColor(l.right, C.muted)
                cy = cy - 32
            end
            h = y - cy + 12
            na:Resize(nil, h)
            y = y - h - GAP
        else
            na:Hide()
        end
        return y
    end

    -----------------------------------------------------------------------
    function v:Layout()
        Dims()
        grid:Resize(GW, TOPH)
        scroll.viewH = UI.CH
        scroll:ScrollTo(scroll.offset)
    end

    function v:Refresh()
        local s, t = ns.snap, ns.snap.totals
        cards:ReleaseAll(); lines:ReleaseAll(); chips:ReleaseAll(); seps:ReleaseAll(); rows:ReleaseAll()

        -- hero
        local ratio = t.ratio or 1
        local col = (t.eligible or 0) == 0 and C.muted or (ratio >= 0.95 and C.good or (ratio >= 0.7 and C.warn or C.bad))
        -- the ring takes the status colour: green when ready, amber when close, red when far off
        local ringC = (t.eligible or 0) == 0 and C.track2 or col
        hero.ring:SetValue((t.eligible or 0) > 0 and ratio or 0, W.Mix(ringC, C.bg, 0.35), ringC)
        hero.pct:SetText((t.eligible or 0) > 0 and (math.floor(ratio * 100 + 0.5) .. "%") or "-")
        hero.glow:SetGlow(col == C.muted and C.track2 or col, 0.10)
        local away = (t.offline or 0) + (t.dead or 0) + (t.far or 0)
        local vals = { { t.missing or 0, C.bad }, { t.soon or 0, C.warn }, { away, C.sec } }
        for i, x in ipairs(vals) do
            local st = hero.stats[i]
            st.n:SetText(tostring(x[1]))
            local c = x[1] > 0 and x[2] or C.good
            W.SetColor(st.n, x[1] > 0 and C.text or C.sec)
            st.dot:SetVertexColor(c[1], c[2], c[3], 1)
        end
        hero.foot:SetText(string.format("%d of %d players fully buffed", t.ready or 0, t.active or 0))

        FillGrid(s)

        -- to-do column
        local y = -(TOPH + GAP)
        local any = false
        for _, p in ipairs(s.providers) do
            local names = {}
            for _, m in ipairs(p.casters) do names[#names + 1] = m.name end
            local y2 = Card(y, D.classNames[p.class] or p.class, table.concat(names, ", "), D.classIcons[p.class], nil,
                UI.ClassColor(p.class), p.items, ns.Cast and p.class == ns.Cast.MyClass())
            if y2 ~= y then any = true end
            y = y2
        end
        if #s.selfServe > 0 then
            local y2 = Card(y, "Bring your own", "Flasks, food, world buffs and your own buffs", nil, "bolt", C.accent2, s.selfServe)
            if y2 ~= y then any = true end
            y = y2
        end
        if not any then
            local card = cards:Acquire()
            card:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
            card.title:SetText("Nothing is being tracked")
            card.sub:SetText("Turn buffs on, or add your own, on the Tracking tab.")
            card.tile:SetIcon(nil, C.edge); card.tile.icon:Hide(); card.glyph:SetIcon("bolt")
            card.badge:Hide(); card.done:Hide(); card.doneIcon:Hide()
            card:Resize(LW, 64)
            y = y - 64 - GAP
        end
        local rightEnd = Right(-(TOPH + GAP), s)
        scroll:SetContentHeight(math.max(-y, -rightEnd) + 2)
    end
    return v
end
