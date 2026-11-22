-- Muster - Tracking: which buffs Muster checks, and your own buffs.
local ADDON_NAME, ns = ...
local W, D, UI = ns.W, ns.Data, ns.UI
local C = W.C

local GAP = 12
local form = {}
local dialog

local function ResetForm(pre)
    pre = pre or {}
    form.key = pre.key
    form.query = pre.query or ""
    form.title = pre.title or ""
    form.wants = pre.wants or "all"
    form.classes = {}
    for k, v in pairs(pre.classes or {}) do form.classes[k] = v end
    form.cat = pre.cat or "custom"
    form.optional = pre.optional and true or false
    form.partial = pre.partial and true or false
    form.icon = pre.icon
    form.err = nil
    form.more = (pre.partial or (pre.title and pre.title ~= "")) and true or false
end

---------------------------------------------------------------------------
-- Add / edit dialog
---------------------------------------------------------------------------
local DLG_W = 470

local function BuildDialog()
    local o = CreateFrame("Button", nil, UI.frame)
    o:SetAllPoints(UI.frame)
    o:SetFrameLevel((UI.frame:GetFrameLevel() or 1) + 50)
    local dim = W.Round(o, { 0, 0, 0 }, 20)
    dim:SetColor({ 0, 0, 0 }, 0.55)
    o:SetScript("OnClick", function() o:Hide() end)
    o:Hide()

    local P = W.Panel(o, DLG_W, 400, 18)
    P:EnableMouse(true)
    P:SetPoint("CENTER", 0, 10)
    P:SetTint(nil, 0, nil)
    W.Shadow(P, 18, 22, 0.6)
    o.P = P
    local glow = W.Glow(P, { 1, 1, 1 }, 320, 160, 0.04)
    glow:SetPoint("CENTER", P, "TOPLEFT", 90, -30)
    local IW = DLG_W - 48

    P.title = W.Text(P, 17, "S", "Add a buff", C.text)
    P.title:SetPoint("TOPLEFT", 24, -22)
    P.sub = W.Text(P, 11, "R", "Muster will check it on everyone who needs it.", C.sec)
    P.sub:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -5)
    local x = W.Button(P, { icon = "x", w = 30, h = 30, style = "ghost", onClick = function() o:Hide() end })
    x:SetPoint("TOPRIGHT", -16, -16)

    local parts = {}
    local function Part(f, h, key) parts[#parts + 1] = { f = f, h = h, key = key }; return f end
    local function Row(label, widget, h, key)
        local f = CreateFrame("Frame", nil, P)
        f:SetSize(IW, h or 36)
        f.l = W.Text(f, 12, "M", label, C.text2)
        f.l:SetPoint("LEFT", 0, 0)
        widget:SetParent(f)
        widget:ClearAllPoints()
        widget:SetPoint("RIGHT", 0, 0)
        f.w = widget
        return Part(f, (h or 36) + 6, key)
    end

    local cap = UI.Caption(P, "Buff name or spell ID")
    Part(cap, 22)
    P.query = Part(W.Edit(P, IW, 38, "e.g. Inner Fire, or a spell ID", "search"), 46)
    P.query.onChange = function(self) form.query = self:GetText(); P:Preview() end

    local pv = CreateFrame("Frame", nil, P)
    pv:SetSize(IW, 40)
    pv.tile = W.IconTile(pv, 30)
    pv.tile:SetPoint("LEFT", 2, 0)
    pv.name = W.Cell(pv, 12, "S", IW - 50, C.text)
    pv.name:SetPoint("TOPLEFT", 42, -5)
    pv.note = W.Cell(pv, 10, "R", IW - 50, C.muted)
    pv.note:SetPoint("TOPLEFT", 42, -22)
    Part(pv, 52)

    local sepF = CreateFrame("Frame", nil, P)
    sepF:SetSize(IW, 1)
    local sepT = sepF:CreateTexture(nil, "ARTWORK"); sepT:SetAllPoints()
    sepT:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.8)
    Part(sepF, 14)

    local wantOpts = {}
    for _, w in ipairs(D.wants) do wantOpts[#wantOpts + 1] = { key = w.key, text = w.text } end
    P.wants = W.Dropdown(P, 210, wantOpts, function() return form.wants end, function(k) form.wants = k; P:Layout() end)
    Row("Who needs it", P.wants)

    local classBox = CreateFrame("Frame", nil, P)
    classBox:SetSize(IW, 60)
    classBox.chips = {}
    local ccw = math.floor((IW - 16) / 5)
    for i, cl in ipairs(D.classes) do
        local b = W.Button(classBox, { text = D.classNames[cl], w = ccw, h = 26, size = 10, onClick = function()
            form.classes[cl] = not form.classes[cl] or nil; P:RefreshChips()
        end })
        b:SetPoint("TOPLEFT", ((i - 1) % 5) * (ccw + 4), -math.floor((i - 1) / 5) * 30)
        b.cl = cl
        classBox.chips[i] = b
    end
    Part(classBox, 66, "classes")

    P.cat = W.Dropdown(P, 210, { { key = "custom", text = "Your buffs" }, { key = "cons", text = "Consumables" },
        { key = "world", text = "World buffs" } }, function() return form.cat end, function(k) form.cat = k end)
    Row("Show it under", P.cat)

    P.ready = W.Switch(P, function() return not form.optional end, function(v) form.optional = not v end)
    Row("Counts toward readiness", P.ready)

    local more = CreateFrame("Button", nil, P)
    more:SetSize(IW, 26)
    more.t = W.Text(more, 11, "S", "More options", C.accent)
    more.t:SetPoint("LEFT", 0, 0)
    more.i = W.Icon(more, "chevron", 12, C.accent)
    more.i:SetPoint("LEFT", more.t, "RIGHT", 5, 0)
    more:SetScript("OnClick", function() form.more = not form.more; P:Layout() end)
    Part(more, 30)

    P.partial = W.Switch(P, function() return form.partial end, function(v) form.partial = v; P:Preview() end)
    Row("Match any buff that starts with this name", P.partial, 36, "more")
    P.label = W.Edit(P, 210, 32, "Short label")
    P.label.onChange = function(self) form.title = self:GetText() end
    Row("Label on cards", P.label, 36, "more")

    P.err = W.Text(P, 11, "M", "", C.bad)
    P.err:SetWidth(IW)
    P.err:SetJustifyH("LEFT")

    P.save = W.Button(P, { text = "Add buff", icon = "plus", w = 132, h = 38, style = "primary", onClick = function()
        local e, err = ns.SaveCustom(form, form.key)
        if not e then form.err = err; P:Load(true); return end
        ns.Print((form.key and "updated " or "now tracking ") .. (e.title or e.name or "buff") .. ".")
        o:Hide()
        ns.Scan()
        UI.Refresh()
    end })
    P.save:SetPoint("BOTTOMRIGHT", -24, 22)
    P.cancel = W.Button(P, { text = "Cancel", w = 90, h = 38, style = "ghost", onClick = function() o:Hide() end })
    P.cancel:SetPoint("RIGHT", P.save, "LEFT", -8, 0)
    P.del = W.ConfirmButton(P, { text = "Delete", icon = "trash", h = 38, style = "default", confirmText = "Click again",
        tip = { "Delete this buff", "Click twice." } }, function()
        if form.key then ns.DeleteCustom(form.key) end
        o:Hide(); ns.Scan(); UI.Refresh()
    end)
    P.del:SetPoint("BOTTOMLEFT", 24, 22)

    function P:Layout()
        local y = -78
        for _, p in ipairs(parts) do
            local show = true
            if p.key == "classes" then show = form.wants == "classes" end
            if p.key == "more" then show = form.more end
            p.f:SetShown(show)
            if show then
                p.f:ClearAllPoints()
                p.f:SetPoint("TOPLEFT", self, "TOPLEFT", 24, y)
                y = y - p.h
            end
        end
        more.t:SetText(form.more and "Fewer options" or "More options")
        self.err:ClearAllPoints()
        self.err:SetPoint("TOPLEFT", self, "TOPLEFT", 24, y - 2)
        if form.err then y = y - 22 end
        self:Resize(nil, -y + 84)
    end

    function P:RefreshChips()
        for _, b in ipairs(classBox.chips) do
            local on = form.classes[b.cl]
            b:SetStyle(on and "accent" or "default")
            if on then W.SetColor(b.label, UI.ClassColor(b.cl)) else W.SetColor(b.label, W.Mix(D.classColors[b.cl], C.sec, 0.55)) end
        end
    end

    function P:Preview()
        local q = form.query or ""
        if q == "" then
            pv.tile:SetIcon(D.QUESTION, C.edge, true)
            pv.name:SetText("Type a buff above"); W.SetColor(pv.name, C.muted)
            pv.note:SetText("Use the name exactly as it shows on the buff, or its spell ID.")
            return
        end
        local id = tonumber(q)
        local name, icon = ns.SpellInfo(id or q)
        local good = name or not id
        pv.tile:SetIcon(icon or form.icon or D.QUESTION, good and W.Mix(C.edge, C.good, 0.5) or C.bad, not (icon or form.icon))
        if id then
            if name then
                pv.name:SetText(name); W.SetColor(pv.name, C.text)
                pv.note:SetText("Spell ID " .. id .. ". Only this exact rank counts.")
            else
                pv.name:SetText("No spell with that ID"); W.SetColor(pv.name, C.bad)
                pv.note:SetText("Check the number, or type the buff name instead.")
            end
        else
            pv.name:SetText(name or q); W.SetColor(pv.name, C.text)
            pv.note:SetText(form.partial and ("Any buff whose name starts with \"" .. q .. "\".") or "Every rank with this name counts.")
        end
    end

    function P:Load(keepErr)
        if not keepErr then form.err = nil end
        local editing = form.key ~= nil
        self.title:SetText(editing and "Edit buff" or "Add a buff")
        self.save:SetLabel(editing and "Save" or "Add buff")
        self.save:SetIcon(editing and "check" or "plus")
        self.del:SetShown(editing)
        self.query:SetText(form.query or "")
        self.label:SetText(form.title or "")
        self.wants:Refresh(); self.cat:Refresh(); self.ready:Refresh(); self.partial:Refresh()
        self.err:SetText(form.err or "")
        self:RefreshChips()
        self:Layout()
        self:Preview()
    end
    return o
end

function UI.OpenAddBuff(pre)
    if ns.Cast then ns.Cast.Disarm() end
    UI.Open("tracking")
    if UI.CloseDrawer then UI.CloseDrawer() end
    ResetForm(pre)
    if not dialog then dialog = BuildDialog(); UI.dialog = dialog end
    dialog.P:Load()
    dialog:Show()
end

local function EditEntry(e)
    UI.OpenAddBuff({ key = e.key, query = e.query or e.name or tostring(e.id or ""), title = e.title or "", wants = e.wants,
        classes = e.classes, cat = e.cat, optional = e.optional, partial = e.partial, icon = e.icon })
end

---------------------------------------------------------------------------
-- Tracking view
---------------------------------------------------------------------------
function UI.BuildTracking(parent)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v:Hide()

    v.search = W.Edit(v, 260, 34, "Find a buff", "search")
    v.search:SetPoint("TOPLEFT", 0, 0)
    v.search.onChange = function() UI.Refresh() end
    v.summary = W.Text(v, 11, "M", "", C.sec)
    v.summary:SetPoint("LEFT", v.search, "RIGHT", 14, 0)
    v.add = W.Button(v, { text = "Add buff", icon = "plus", h = 34, style = "primary", onClick = function() UI.OpenAddBuff() end,
        tip = { "Add a buff", "Track any buff by name or spell ID." } })
    v.add:SetPoint("TOPRIGHT", 0, 0)

    local scroll = W.Scroll(v)
    scroll:SetPoint("TOPLEFT", 0, -48)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    scroll.viewH = UI.CH - 48
    local body = scroll.body
    local base = body:GetFrameLevel() or 1
    local TH = 78
    local BW, NC, TW
    local function Dims()
        BW = UI.CW - 12
        NC = BW >= 1180 and 4 or 3
        TW = math.floor((BW - GAP * (NC - 1)) / NC)
    end
    Dims()

    local heads = W.Pool(function()
        local h = CreateFrame("Frame", nil, body)
        h:SetSize(800, 40)
        h.cap = UI.Caption(h, "")
        h.cap:SetPoint("TOPLEFT", 2, -12)
        h.s = W.Text(h, 11, "R", "", C.muted)
        h.s:SetPoint("LEFT", h.cap.t, "RIGHT", 10, 0)
        h.all = W.Button(h, { text = "Turn all on", h = 26, size = 10, style = "ghost" })
        h.all:SetPoint("TOPRIGHT", 0, -6)
        h.count = W.Text(h, 10, "M", "", C.muted, "RIGHT")
        h.count:SetPoint("RIGHT", h.all, "LEFT", -8, 0)
        return h
    end)
    local tiles = W.Pool(function()
        local t = W.Panel(body, TW, TH, 14)
        t:SetFrameLevel(base + 2)
        t:EnableMouse(true)
        t.glow = W.Glow(t, C.accent, 90, 90, 0.3)
        t.glow:SetPoint("CENTER", t, "LEFT", 36, 0)
        t.icon = W.IconTile(t, 42)
        t.icon:SetPoint("LEFT", 16, 0)
        t.title = W.Cell(t, 13, "S", 160, C.text)
        t.title:SetPoint("TOPLEFT", 70, -17)
        t.line = W.Cell(t, 10, "R", 200, C.sec)
        t.line:SetPoint("TOPLEFT", 70, -36)
        t.tag = W.Chip(t, "", C.muted, C.track)
        t.tag:SetHeight(18)
        t.tag:SetPoint("TOPLEFT", 70, -52)
        t.sw = W.Switch(t, function() return t.d and t.d.enabled end, function(x) if t.d then ns.SetEnabled(t.d, x); ns.Scan(); UI.Refresh() end end)
        t.sw:SetPoint("TOPRIGHT", -14, -16)
        t.edit = W.Button(t, { icon = "pencil", w = 28, h = 26, style = "ghost", tip = { "Edit", "Change or delete this buff." },
            onClick = function() if t.d and t.d.entry then EditEntry(t.d.entry) end end })
        t.edit:SetPoint("BOTTOMRIGHT", -10, 10)
        t:SetScript("OnEnter", function(self) if self.d then UI.BuffTooltip(self, self.d) end end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return t
    end)
    local addTile = CreateFrame("Button", nil, body)
    addTile:SetSize(TW, TH)
    addTile:SetFrameLevel(base + 2)
    addTile.edge = W.Round(addTile, C.line, 14)
    addTile.bg = W.Round(addTile, C.bg, 13, "BACKGROUND", 1, 1)
    addTile.icon = W.Icon(addTile, "plus", 18, C.accent)
    addTile.icon:SetPoint("LEFT", 26, 0)
    addTile.t = W.Text(addTile, 13, "S", "Add your own buff", C.text2)
    addTile.t:SetPoint("TOPLEFT", 60, -22)
    addTile.s = W.Text(addTile, 10, "R", "Track anything by name or spell ID", C.muted)
    addTile.s:SetPoint("TOPLEFT", 60, -42)
    addTile:SetScript("OnClick", function() UI.OpenAddBuff() end)
    addTile:SetScript("OnEnter", function(self) self.edge:SetColor(C.accent, 0.8) end)
    addTile:SetScript("OnLeave", function(self) self.edge:SetColor(C.line) end)

    function v:Layout()
        Dims()
        scroll.viewH = UI.CH - 48
        scroll:ScrollTo(scroll.offset)
    end

    function v:Refresh()
        heads:ReleaseAll(); tiles:ReleaseAll()
        addTile:Hide()
        local q = (self.search:GetText() or ""):lower()
        local on, total = 0, 0
        for _, d in ipairs(ns.defs) do total = total + 1; if d.enabled then on = on + 1 end end
        self.summary:SetText(on .. " of " .. total .. " buffs tracked")
        local y = 0
        for _, cat in ipairs(D.cats) do
            local list, catOn, catTotal = {}, 0, 0
            for _, d in ipairs(ns.defs) do
                if d.cat == cat.key then
                    catTotal = catTotal + 1
                    if d.enabled then catOn = catOn + 1 end
                    if q == "" or d.title:lower():find(q, 1, true) or (d.sub or ""):lower():find(q, 1, true) then list[#list + 1] = d end
                end
            end
            local showAdd = cat.key == "custom" and q == ""
            if #list > 0 or showAdd then
                local h = heads:Acquire()
                h:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
                h:SetWidth(BW)
                h.cap:SetText(cat.title)
                h.s:SetText(cat.sub)
                h.count:SetText(catTotal > 0 and (catOn .. " of " .. catTotal .. " on") or "")
                local allOn = catOn == catTotal
                h.all:SetShown(catTotal > 1)
                h.all:SetLabel(allOn and "Turn all off" or "Turn all on")
                h.all:SetScript("OnClick", function()
                    for _, d in ipairs(ns.defs) do
                        if d.cat == cat.key then
                            if d.custom then d.entry.enabled = not allOn else ns.db.tracked[d.key] = not allOn end
                        end
                    end
                    ns.RebuildDefs(); ns.Scan(); UI.Refresh()
                end)
                y = y - 42
                local n = 0
                for _, d in ipairs(list) do
                    local t = tiles:Acquire()
                    t.d = d
                    t:Resize(TW, TH)
                    t.title:SetWidth(TW - 140)
                    t.line:SetWidth(TW - 90)
                    local cx, cy = n % NC, math.floor(n / NC)
                    t:SetPoint("TOPLEFT", body, "TOPLEFT", cx * (TW + GAP), y - cy * (TH + GAP))
                    local en = d.enabled
                    t:SetTint(nil, 0, en and C.edgeTop or nil)
                    t:SetAlpha(en and 1 or 0.62)
                    t.glow:SetGlow({ 1, 1, 1 }, en and 0.05 or 0)
                    t.icon:SetIcon(d.icon, en and W.Mix(C.edge, C.good, 0.45) or C.line, not en)
                    t.title:SetText(d.title)
                    W.SetColor(t.title, en and C.text or C.sec)
                    local who = UI.WantsText(d)
                    t.line:SetText((d.from and (UI.FromText(d) .. "  ·  ") or "") .. who)
                    local tag = d.optional and "optional" or (d.custom and (d.entry.partial and "name starts with" or "your buff") or nil)
                    if d.kind == "count" then tag = "one per Paladin" end
                    if tag then t.tag:SetText(tag, C.muted, C.track); t.tag:Show() else t.tag:Hide() end
                    t.edit:SetShown(d.custom and true or false)
                    t.sw:Refresh()
                    n = n + 1
                end
                if showAdd then
                    local cx, cy = n % NC, math.floor(n / NC)
                    addTile:SetSize(TW, TH)
                    addTile:ClearAllPoints()
                    addTile:SetPoint("TOPLEFT", body, "TOPLEFT", cx * (TW + GAP), y - cy * (TH + GAP))
                    addTile:Show()
                    n = n + 1
                end
                local rowsN = math.ceil(n / NC)
                y = y - rowsN * (TH + GAP) - 10
            end
        end
        scroll:SetContentHeight(-y)
    end
    return v
end
