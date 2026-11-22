-- Muster - Roster: every player against every tracked buff.
local ADDON_NAME, ns = ...
local W, D, UI = ns.W, ns.Data, ns.UI
local C = W.C

UI.filterKey = nil

local ROLE_FILTERS = {
    { key = "all", text = "All" }, { key = "TANK", text = "Tanks" },
    { key = "HEALER", text = "Healers" }, { key = "DAMAGER", text = "Damage" },
}
local CAT_SHORT = { class = "Class buffs", prot = "Prot", cons = "Consumes", world = "World", custom = "Yours" }

local INSET = 12
local function RowW() return UI.CW - INSET * 2 - 8 end
local NAME_W, NEEDS_W = 232, 112
local ROW_H = 42

local cols = { list = {}, x = {}, step = 28, tile = 24, sig = "" }
local function Columns()
    local list = {}
    for _, d in ipairs(ns.defs) do if d.enabled then list[#list + 1] = d end end
    local sig = {}
    for _, d in ipairs(list) do sig[#sig + 1] = d.key end
    local ROW_W = RowW()
    sig = table.concat(sig, ",") .. "@" .. ROW_W
    if sig == cols.sig then return cols end
    local cats, last = 0, nil
    for _, d in ipairs(list) do if d.cat ~= last then cats = cats + 1; last = d.cat end end
    local avail = ROW_W - NAME_W - NEEDS_W - 16
    local gapCat = 18
    local n = math.max(1, #list)
    local step = math.min(34, math.floor((avail - gapCat * math.max(0, cats - 1)) / n))
    if step < 20 then gapCat = 6; step = math.max(16, math.floor((avail - gapCat * math.max(0, cats - 1)) / n)) end
    local tile = math.max(14, math.min(28, step - 6))
    local x, groups = {}, {}
    local cx = NAME_W
    last = nil
    for i, d in ipairs(list) do
        if last and d.cat ~= last then cx = cx + gapCat end
        if d.cat ~= last then groups[#groups + 1] = { cat = d.cat, x = cx } end
        x[i] = cx + math.floor((step - tile) / 2)
        cx = cx + step
        groups[#groups].w = cx - groups[#groups].x
        last = d.cat
    end
    cols = { list = list, x = x, step = step, tile = tile, sig = sig, groups = groups }
    return cols
end

local function SubLine(m)
    local bits = {}
    if m.role and m.role ~= "NONE" then bits[#bits + 1] = D.roleText[m.role] end
    if ns.snap.raid then bits[#bits + 1] = "G" .. (m.group or 1) end
    if type(m.level) == "number" and m.level > 0 then bits[#bits + 1] = "Lv " .. m.level end
    if not m.online then bits[#bits + 1] = "offline"
    elseif m.dead then bits[#bits + 1] = "dead"
    elseif not m.range then bits[#bits + 1] = "out of range" end
    if m.stale then bits[#bits + 1] = "last seen" end
    if #bits == 0 then bits[1] = D.classNames[m.class or ""] or "" end
    return table.concat(bits, "  ·  ")
end

function UI.RosterFilter(key)
    UI.filterKey = key
    UI.SetView("roster")
end

function UI.BuildRoster(parent)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v:Hide()

    -- toolbar ------------------------------------------------------------------
    v.search = W.Edit(v, 220, 34, "Find a player or class", "search")
    v.search:SetPoint("TOPLEFT", 0, 0)
    v.search.onChange = function() UI.Refresh() end
    v.role = W.Segment(v, ROLE_FILTERS, function() return ns.db.roleFilter end,
        function(k) ns.db.roleFilter = k; UI.Refresh() end, 34)
    v.role:SetPoint("LEFT", v.search, "RIGHT", 10, 0)
    v.only = W.ToggleChip(v, "Needs something", function() return ns.db.missingOnly end,
        function(x) ns.db.missingOnly = x; UI.Refresh() end)
    v.only:SetHeight(34)
    v.only:SetPoint("LEFT", v.role, "RIGHT", 8, 0)
    v.parties = W.ToggleChip(v, "By party", function() return ns.db.raidGroups end,
        function(x) ns.db.raidGroups = x; UI.Refresh() end)
    v.parties:SetHeight(34)
    v.parties:SetPoint("LEFT", v.only, "RIGHT", 8, 0)
    v.filter = W.Button(v, { text = "", icon = "x", h = 34, style = "accent", size = 11,
        onClick = function() UI.filterKey = nil; UI.Refresh() end, tip = { "Clear filter", "Show everyone again." } })
    v.count = W.Text(v, 11, "M", "", C.sec, "RIGHT")
    v.count:SetPoint("TOPRIGHT", -4, -11)

    -- table panel ----------------------------------------------------------------
    local P = W.Panel(v, UI.CW, UI.CH - 46, 16)
    P:SetPoint("TOPLEFT", 0, -46)
    P:SetPoint("BOTTOMRIGHT", 0, 0)
    v.panel = P
    local head = CreateFrame("Frame", nil, P)
    head:SetHeight(52)
    head:SetPoint("TOPLEFT", INSET, -8)
    head:SetPoint("TOPRIGHT", -INSET - 8, -8)
    v.head = head
    local SORT_NEXT = { name = "class", class = "role", role = "group", group = "name", missing = "name" }
    local SORT_TEXT = { name = "name", class = "class", role = "role", group = "group", missing = "needs" }
    v.hName = CreateFrame("Button", nil, head)
    v.hName:SetSize(170, 22)
    v.hName:SetPoint("BOTTOMLEFT", 12, 6)
    v.hName.t = W.Heading(v.hName, "Player")
    v.hName.t:SetPoint("LEFT", 0, 0)
    v.hName.s = W.Text(v.hName, 10, "M", "", C.accent)
    v.hName.s:SetPoint("LEFT", v.hName.t, "RIGHT", 6, 0)
    v.hName:SetScript("OnClick", function() ns.db.sort = SORT_NEXT[ns.db.sort] or "name"; UI.Refresh() end)
    W.Tip(v.hName, "Sort", "Click to cycle: name, class, role, group.")
    v.hNeeds = CreateFrame("Button", nil, head)
    v.hNeeds:SetSize(90, 22)
    v.hNeeds:SetPoint("BOTTOMRIGHT", -8, 6)
    v.hNeeds.t = W.Heading(v.hNeeds, "Needs")
    v.hNeeds.t:SetPoint("RIGHT", 0, 0)
    v.hNeeds.s = W.Icon(v.hNeeds, "chevron", 11, C.accent)
    v.hNeeds.s:SetPoint("RIGHT", v.hNeeds.t, "LEFT", -4, 0)
    v.hNeeds:SetScript("OnClick", function() ns.db.sort = "missing"; UI.Refresh() end)
    W.Tip(v.hNeeds, "Sort by needs", "Players missing the most go first.")
    v.hTiles = {}
    v.hCats = W.Pool(function()
        local f = CreateFrame("Frame", nil, head)
        f:SetHeight(14)
        f.t = W.Text(f, 9, "S", "", C.muted)
        f.t:SetPoint("LEFT", 0, 0)
        f.line = f:CreateTexture(nil, "ARTWORK")
        f.line:SetHeight(1)
        f.line:SetPoint("LEFT", f.t, "RIGHT", 6, 0)
        f.line:SetPoint("RIGHT", -4, 0)
        f.line:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
        return f
    end)
    local div = P:CreateTexture(nil, "ARTWORK")
    div:SetHeight(1)
    div:SetPoint("TOPLEFT", INSET, -62)
    div:SetPoint("TOPRIGHT", -INSET, -62)
    div:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.8)

    v.list = W.List(P, UI.MAXH - 46 - 72, ROW_H, function(p)
        local r = CreateFrame("Button", nil, p)
        r.bg = W.Round(r, C.card, 10)
        r.stripF = CreateFrame("Frame", nil, r)
        r.stripF:SetPoint("TOPLEFT", 0, -9); r.stripF:SetPoint("BOTTOMLEFT", 0, 9); r.stripF:SetWidth(3)
        r.strip = W.Round(r.stripF, C.text, 1, "ARTWORK")
        r.cls = W.IconTile(r, 28)
        r.cls:SetPoint("LEFT", 12, 0)
        r.name = W.Cell(r, 13, "S", NAME_W - 60, C.text)
        r.name:SetPoint("TOPLEFT", 50, -7)
        r.sub = W.Cell(r, 10, "R", NAME_W - 60, C.muted)
        r.sub:SetPoint("TOPLEFT", 50, -25)
        r.hdr = UI.Caption(r, "")
        r.hdr:SetPoint("LEFT", 6, -4)
        r.hdrSub = W.Text(r, 10, "M", "", C.sec)
        r.hdrSub:SetPoint("LEFT", r.hdr.t, "RIGHT", 10, 0)
        r.tiles = {}
        r.need = UI.Pill(r)
        r.need:SetPoint("RIGHT", -12, 0)
        r:SetScript("OnEnter", function(self) if not self.isHeader then self.bg:SetColor(C.hover, 0.9) end end)
        r:SetScript("OnLeave", function(self) self.bg:SetColor(self.base or C.card, self.baseA) end)
        r:SetScript("OnClick", function(self) if self.m then UI.ShowPlayer(self.m) end end)
        return r
    end, function(r, it, idx)
        local cl = cols
        if it.header then
            r.isHeader, r.m = true, nil
            r.base, r.baseA = C.card, 0
            r.bg:SetColor(C.card, 0)
            r.stripF:Hide(); r.cls:Hide(); r.name:SetText(""); r.sub:SetText("")
            for _, t in ipairs(r.tiles) do t:Hide() end
            r.hdr:Show()
            r.hdr:SetText("Party " .. it.group)
            r.hdrSub:SetText(it.ready .. " of " .. it.count .. " ready")
            W.SetColor(r.hdrSub, it.ready == it.count and C.good or C.sec)
            r.need:Hide()
            return
        end
        r.isHeader = false
        r.hdr:Hide(); r.hdrSub:SetText("")
        local m = it
        r.m = m
        r.base, r.baseA = m.me and UI.Tint(C.accent, 0.10) or C.card, 0.85
        r.bg:SetColor(r.base, r.baseA)
        local cc = UI.ClassColor(m)
        local key, col, txt = UI.Status(m)
        r.stripF:Show()
        r.strip:SetColor(key == "off" and C.muted or cc)
        r.cls:Show()
        r.cls:SetIcon(D.classIcons[m.class or ""] or D.QUESTION, W.Mix(C.edge, cc, 0.4), key == "off")
        r.name:SetText(m.name .. (m.me and "  (you)" or ""))
        local dim = key == "off" or not m.range
        W.SetColor(r.name, dim and W.Mix(cc, C.muted, 0.55) or cc)
        r.sub:SetText(SubLine(m))
        W.SetColor(r.sub, (m.online and not m.dead and not m.range) and C.warn or C.muted)
        for i, d in ipairs(cl.list) do
            local t = r.tiles[i]
            if not t or t.size ~= cl.tile then
                if t then t:Hide() end
                t = UI.StateTile(r, cl.tile)
                t.size = cl.tile
                t:SetScript("OnMouseUp", function(self) if self.m then UI.ShowPlayer(self.m) end end)
                r.tiles[i] = t
            end
            t:ClearAllPoints()
            t:SetPoint("LEFT", r, "LEFT", cl.x[i], 0)
            t:Show()
            t:Set(m, d)
        end
        for i = #cl.list + 1, #r.tiles do r.tiles[i]:Hide() end
        r.need:Show()
        if key == "bad" then r.need:Status(m.missingN .. (m.missingN == 1 and " buff" or " buffs"), C.bad)
        elseif key == "warn" then r.need:Status(#m.soonList .. " expiring", C.warn)
        elseif key == "good" then r.need:Status("Ready", C.good)
        else r.need:Status(txt, C.muted) end
    end, 4)
    v.list:SetPoint("TOPLEFT", INSET, -70)
    v.list:SetPoint("TOPRIGHT", -INSET, -70)

    function v:Layout()
        self.list:Fit(UI.CH - 46 - 72 - 8)
        self.panel:Paint()
    end
    v:Layout()

    function v:Columns()
        local cl = Columns()
        for _, t in ipairs(self.hTiles) do t:Hide() end
        self.hCats:ReleaseAll()
        for _, g in ipairs(cl.groups or {}) do
            local f = self.hCats:Acquire()
            f:SetPoint("TOPLEFT", head, "TOPLEFT", g.x, -2)
            f:SetWidth(g.w)
            f.t:SetText((CAT_SHORT[g.cat] or g.cat):upper())
            local tw = f.t:GetStringWidth()
            f.line:SetShown(g.w - tw > 20)
            if g.w < tw + 4 then f.t:SetText("") end
        end
        for i, d in ipairs(cl.list) do
            local t = self.hTiles[i]
            if not t or t.size ~= cl.tile then
                if t then t:Hide() end
                t = W.IconTile(head, cl.tile)
                t.size = cl.tile
                t:EnableMouse(true)
                t:SetScript("OnEnter", function(s)
                    UI.BuffTooltip(s, s.d)
                    GameTooltip:AddLine("Click to show who lacks it.", C.muted[1], C.muted[2], C.muted[3])
                    GameTooltip:Show()
                end)
                t:SetScript("OnLeave", function() GameTooltip:Hide() end)
                t:SetScript("OnMouseUp", function(s) UI.filterKey = (UI.filterKey ~= s.d.key) and s.d.key or nil; UI.Refresh() end)
                self.hTiles[i] = t
            end
            t.d = d
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", cl.x[i], 4)
            t:Show()
            local on = UI.filterKey == d.key
            t:SetIcon(d.icon, on and C.accent or C.edge)
            t.icon:SetAlpha((UI.filterKey and not on) and 0.4 or 1)
        end
    end

    function v:Refresh()
        self:Columns()
        local raid = ns.snap.raid
        self.parties:SetShown(raid and true or false)
        self.only:Refresh(); self.parties:Refresh(); self.role:Refresh()
        local s = ns.db.sort
        self.hName.s:SetText(s ~= "missing" and ("by " .. SORT_TEXT[s]) or "")
        self.hNeeds.s:SetShown(s == "missing")
        W.SetColor(self.hNeeds.t, s == "missing" and C.accent or C.muted)
        local fd = UI.filterKey and ns.defByKey[UI.filterKey]
        if UI.filterKey and not fd then UI.filterKey = nil end
        if fd then
            self.filter:SetLabel("Lacking " .. fd.title)
            self.filter:ClearAllPoints()
            self.filter:SetPoint("LEFT", raid and self.parties or self.only, "RIGHT", 8, 0)
            self.filter:Show()
        else
            self.filter:Hide()
        end
        local q = (self.search:GetText() or ""):lower()
        local data = {}
        for _, m in ipairs(ns.snap.members) do
            local ok = true
            if q ~= "" and not (m.name:lower():find(q, 1, true) or (D.classNames[m.class or ""] or ""):lower():find(q, 1, true)) then ok = false end
            if ok and ns.db.roleFilter ~= "all" and m.role ~= ns.db.roleFilter then ok = false end
            if ok and ns.db.missingOnly and m.missingN == 0 and #m.soonList == 0 then ok = false end
            if ok and fd then
                local st = ns.StateOf(m, fd)
                if st ~= "missing" and st ~= "partial" and st ~= "soon" and st ~= "unknown" then ok = false end
            end
            if ok then data[#data + 1] = m end
        end
        local function cmp(a, b)
            if s == "name" then return a.name < b.name end
            if s == "class" then
                local ca, cb = D.classNames[a.class or ""] or "z", D.classNames[b.class or ""] or "z"
                if ca ~= cb then return ca < cb end
                return a.name < b.name
            end
            if s == "role" then
                local ra, rb = D.roleOrder[a.role] or 4, D.roleOrder[b.role] or 4
                if ra ~= rb then return ra < rb end
                return a.name < b.name
            end
            if s == "group" then
                if (a.group or 1) ~= (b.group or 1) then return (a.group or 1) < (b.group or 1) end
                return a.name < b.name
            end
            if a.missingN ~= b.missingN then return a.missingN > b.missingN end
            if #a.soonList ~= #b.soonList then return #a.soonList > #b.soonList end
            return a.name < b.name
        end
        local out = data
        if raid and ns.db.raidGroups then
            table.sort(data, function(a, b)
                if (a.group or 1) ~= (b.group or 1) then return (a.group or 1) < (b.group or 1) end
                return cmp(a, b)
            end)
            out = {}
            local cur
            for _, m in ipairs(data) do
                if not cur or cur.group ~= (m.group or 1) then
                    cur = { header = true, group = m.group or 1, count = 0, ready = 0 }
                    out[#out + 1] = cur
                end
                cur.count = cur.count + 1
                if m.online and not m.dead and m.missingN == 0 then cur.ready = cur.ready + 1 end
                out[#out + 1] = m
            end
        else
            table.sort(data, cmp)
        end
        local emptyText = fd and ("Everyone has " .. fd.title .. ".") or
            (ns.db.missingOnly and "Nobody needs anything right now." or (q ~= "" and "No players match." or "Nobody to show."))
        self.list:SetData(out, emptyText)
        local total = #ns.snap.members
        self.count:SetText(#data == total and (total .. (total == 1 and " player" or " players")) or (#data .. " of " .. total .. " players"))
    end
    return v
end
