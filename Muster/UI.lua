-- Muster - window shell: header with tabs, shared pieces, player drawer, status pill.
local ADDON_NAME, ns = ...
local W, D = ns.W, ns.Data
local C = W.C
local UI = {}
ns.UI = UI

UI.W, UI.H = 1000, 660            -- default size; the player can resize the window
UI.MINW, UI.MINH = 920, 600
UI.MAXW, UI.MAXH = 1600, 1100
UI.PAD = 20
UI.HEAD = 78
UI.CW = UI.W - UI.PAD * 2
UI.CH = UI.H - UI.HEAD - 10 - UI.PAD
UI.views = {}

local frame, pill
local tabs, head = {}, {}

---------------------------------------------------------------------------
-- Shared helpers
---------------------------------------------------------------------------
UI.STATE = {
    ok      = { ring = W.Mix(C.edge, C.good, 0.6), text = "Active" },
    soon    = { ring = C.warn, text = "Running out" },
    partial = { ring = C.warn, text = "Partly covered" },
    missing = { ring = W.Mix(C.edge, C.bad, 0.8), text = "Missing" },
    unknown = { ring = C.muted, text = "Can't be read" },
    off     = { ring = C.line, text = "Offline or dead" },
    na      = { ring = C.line, text = "Not needed" },
    nocast  = { ring = C.line, text = "Nobody here can cast it" },
}

function UI.Tint(c, t) return W.Mix(C.col, c, t) end
local lightCache = {}
function UI.ClassColor(m)
    local cl = (type(m) == "table" and m.class) or (type(m) == "string" and m) or ""
    local c = lightCache[cl]
    if not c then
        c = W.Mix(D.classColors[cl] or C.text, { 1, 1, 1 }, cl == "SHAMAN" and 0.35 or 0.12)
        lightCache[cl] = c
    end
    return c
end
UI.Fmt = ns.Fmt

function UI.Status(m)
    if not m.online then return "off", C.muted, "Offline" end
    if m.dead then return "off", C.muted, "Dead" end
    if m.unknown then return "unknown", C.sec, "Unreadable" end
    if m.missingN > 0 then return "bad", C.bad, m.missingN .. (m.missingN == 1 and " buff missing" or " buffs missing") end
    if #m.soonList > 0 then return "warn", C.warn, #m.soonList .. " running out" end
    return "good", C.good, "Ready"
end

-- Buff tile for one player: icon, coloured ring, timer or count badge, tooltip.
function UI.StateTile(parent, size)
    local t = W.IconTile(parent, size)
    t:EnableMouse(true)
    t.fill = W.Round(t, C.bad, math.max(4, math.floor(size / 4)), "BACKGROUND", 0, 1)
    t.fill:SetShown(false)
    t.badge = CreateFrame("Frame", nil, t)
    t.badge:SetHeight(12)
    t.badge:SetPoint("BOTTOMRIGHT", 4, -4)
    t.badge:SetFrameLevel((t:GetFrameLevel() or 1) + 2)
    t.badge.bg = W.Round(t.badge, C.bg, 5)
    t.badge.text = W.Text(t.badge, 9, "S", "", C.text, "CENTER")
    t.badge.text:SetPoint("CENTER", 0, 0)
    t.badge:Hide()
    t.q = W.Text(t, 12, "S", "?", C.sec, "CENTER")
    t.q:SetPoint("CENTER")
    t.q:Hide()
    t.dash = t:CreateTexture(nil, "ARTWORK")
    t.dash:SetSize(math.max(4, math.floor(size / 3)), 2)
    t.dash:SetPoint("CENTER")
    t.dash:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
    t.dash:Hide()
    local function Badge(text, col)
        if not text then t.badge:Hide(); return end
        t.badge.text:SetText(text)
        W.SetColor(t.badge.text, col or C.text)
        t.badge:SetWidth(math.max(14, t.badge.text:GetStringWidth() + 6))
        t.badge:Show()
    end
    function t:Set(m, d)
        self.m, self.d = m, d
        local s, a, left, have, need = ns.StateOf(m, d)
        -- missing, but nobody in the group can cast it: grey, not red (it isn't counted either)
        local card = ns.snap.byKey and ns.snap.byKey[d.key]
        if (s == "missing" or s == "partial") and card and not card.provided then s = "nocast" end
        self.s, self.a, self.left, self.haveN, self.needN = s, a, left, have, need
        self.q:Hide(); self.dash:Hide(); self.fill:SetShown(false); Badge(nil)
        if ns.Cast then ns.Cast.Bind(self, d, m) end
        if s == "na" then
            self.icon:Hide(); self.ring:SetShown(false); self.dash:Show()
            return
        end
        self.icon:Show(); self.ring:SetShown(true)
        local st = UI.STATE[s]
        if s == "ok" then
            self:SetIcon(d.icon, st.ring)
            if d.kind == "count" and need and need > 1 then Badge(tostring(have), C.good) end
        elseif s == "soon" then
            self:SetIcon(d.icon, st.ring); Badge(ns.Fmt(left), C.warn)
        elseif s == "partial" then
            self:SetIcon(d.icon, st.ring); Badge(have .. "/" .. need, C.warn)
        elseif s == "missing" then
            self:SetIcon(d.icon, st.ring, true)
            self.icon:SetAlpha(0.25)
            self.fill:SetShown(true); self.fill:SetColor(C.bad, 0.12)
        elseif s == "unknown" then
            self:SetIcon(d.icon, st.ring, true); self.icon:SetAlpha(0.18); self.q:Show()
        elseif s == "nocast" then
            self:SetIcon(d.icon, st.ring, true); self.icon:SetAlpha(0.22)
        else
            self:SetIcon(d.icon, st.ring, true); self.icon:SetAlpha(0.15)
        end
    end
    t:SetScript("OnEnter", function(self)
        if ns.Cast and ns.Cast.Hover(self) then return end
        if self.d then UI.BuffTooltip(self, self.d, self.m, self.s, self.a, self.left, self.haveN, self.needN) end
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return t
end

function UI.WantsText(d)
    if d.wants == "classes" and d.classes then
        local n = {}
        for _, cl in ipairs(D.classes) do if d.classes[cl] then n[#n + 1] = D.classNames[cl] end end
        return #n > 0 and table.concat(n, ", ") or "No classes picked"
    end
    return D.wantsText[d.wants or "all"] or "Everyone"
end

function UI.FromText(d)
    if not d.from then return d.consumable and "Bring your own" or (d.world and "World buff" or "Anyone") end
    local n = {}
    for _, cl in ipairs(d.from) do n[#n + 1] = D.classNames[cl] or cl end
    return table.concat(n, " or ")
end

function UI.BuffTooltip(owner, d, m, s, a, left, have, need)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(d.title, 1, 1, 1)
    GameTooltip:AddLine(d.sub, C.sec[1], C.sec[2], C.sec[3])
    if m then
        local st = UI.STATE[s or "na"]
        local col = (s == "ok") and C.good or (s == "soon" or s == "partial") and C.warn or (s == "missing") and C.bad or C.muted
        if s == "nocast" then col = C.sec end
        local line = st.text
        if s == "partial" then line = string.format("Has %d of %d", have or 0, need or 0) end
        if (s == "ok" or s == "soon") and left then line = line .. "  ·  " .. ns.Fmt(left) .. " left" end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(m.name, line, 1, 1, 1, col[1], col[2], col[3])
        if a and a.name and a.name:lower() ~= (d.sub or ""):lower() then
            GameTooltip:AddLine(a.name, C.text2[1], C.text2[2], C.text2[3])
        end
        if a and a.srcName then GameTooltip:AddLine("From " .. a.srcName, C.muted[1], C.muted[2], C.muted[3]) end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Cast by", UI.FromText(d), C.muted[1], C.muted[2], C.muted[3], C.text2[1], C.text2[2], C.text2[3])
    GameTooltip:AddDoubleLine("Needed by", UI.WantsText(d), C.muted[1], C.muted[2], C.muted[3], C.text2[1], C.text2[2], C.text2[3])
    if d.optional then GameTooltip:AddLine("Optional: not counted in readiness.", C.muted[1], C.muted[2], C.muted[3]) end
    GameTooltip:Show()
end

-- Name pill for a player, tinted by state.
function UI.NameChip(parent)
    local ch = W.Chip(parent, "", C.text, C.track)
    ch:SetHeight(22)
    return ch
end

-- Small rounded status pill (text on a tinted background).
function UI.Pill(parent)
    local p = W.Chip(parent, "", C.sec, C.track)
    p:SetHeight(22)
    function p:Status(text, col)
        self:SetText(text, col, UI.Tint(col, 0.28))
    end
    return p
end

-- Section caption: small uppercase label with an accent tick.
function UI.Caption(parent, text)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(200, 14)
    f.tick = f:CreateTexture(nil, "ARTWORK")
    f.tick:SetSize(3, 10)
    f.tick:SetPoint("LEFT", 0, 0)
    W.Gradient(f.tick, "VERTICAL", C.accent2, 1, C.accent, 1)
    f.t = W.Heading(f, text)
    f.t:SetPoint("LEFT", 9, 0)
    function f:SetText(x) self.t:SetText((x or ""):upper()) end
    return f
end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------
local TABS = {
    { key = "check",    text = "Check",    icon = "sparkles" },
    { key = "roster",   text = "Roster",   icon = "users" },
    { key = "tracking", text = "Tracking", icon = "bolt" },
    { key = "uptime",   text = "Uptime",   icon = "clock" },
    { key = "settings", text = "Settings", icon = "settings" },
}

function UI.SetView(v)
    if v == "overview" then v = "check" elseif v == "buffs" then v = "tracking" end
    if v == "uptime" and UI.views.uptime then UI.views.uptime.sel = nil end
    if not UI.views[v] then v = "check" end
    ns.db.view = v
    for k, f in pairs(UI.views) do
        if k == v and not f:IsShown() then f.a = 0; f:SetAlpha(0); UI.fadeView = f end
        f:SetShown(k == v)
    end
    for _, t in ipairs(tabs) do t:SetActive(t.key == v) end
    if W.HidePopovers then W.HidePopovers() end
    if ns.Cast then ns.Cast.Disarm() end
    UI.Refresh()
end

function UI.Open(v)
    UI.Build()
    if not frame:IsShown() then frame:Show() end
    UI.SetView(v)
end

local function BuildTabs(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(40)
    bar.edge = W.Round(bar, C.line, 12)
    bar.bg = W.Round(bar, C.input, 11, "BACKGROUND", 1, 1)
    local x, TW = 4, 96
    for i, t in ipairs(TABS) do
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(TW, 32)
        b:SetPoint("LEFT", x, 0)
        x = x + TW + 2
        b.key = t.key
        b.bg = W.Round(b, C.hover, 9)
        b.under = b:CreateTexture(nil, "ARTWORK")
        b.under:SetSize(22, 2)
        b.under:SetPoint("BOTTOM", 0, 3)
        b.under:SetColorTexture(1, 1, 1, 0.85)
        b.icon = W.Icon(b, t.icon, 15, C.sec)
        b.label = W.Text(b, 12, "S", t.text, C.sec)
        local w = 15 + 7 + b.label:GetStringWidth()
        b.icon:SetPoint("LEFT", math.floor((TW - w) / 2), 0)
        b.label:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
        b.count = W.Chip(b, "", { 1, 1, 1 }, C.bad)
        b.count:SetHeight(16)
        b.count:SetPoint("TOPRIGHT", 4, 6)
        b.count:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
        b.count:Hide()
        function b:SetActive(on)
            self.active = on
            if on then
                self.bg:SetShown(true)
                self.bg:SetVGradient({ 0.215, 0.220, 0.236 }, { 0.150, 0.154, 0.166 }, 32)
                self.under:Show()
                W.SetColor(self.icon, C.text); W.SetColor(self.label, C.text)
            else
                self.bg:SetShown(false)
                self.under:Hide()
                W.SetColor(self.icon, C.sec); W.SetColor(self.label, C.sec)
            end
        end
        function b:SetCount(n)
            if not n or n == 0 then self.count:Hide() return end
            self.count:SetText(tostring(n), { 1, 1, 1 }, { 0.85, 0.25, 0.35 })
            self.count:Show()
        end
        b:SetScript("OnEnter", function(self)
            if not self.active then self.bg:SetShown(true); self.bg:SetColor(C.hover, 0.55); W.SetColor(self.label, C.text) end
        end)
        b:SetScript("OnLeave", function(self) if not self.active then self.bg:SetShown(false); W.SetColor(self.label, C.sec) end end)
        b:SetScript("OnClick", function() UI.SetView(t.key) end)
        tabs[i] = b
    end
    bar:SetWidth(x + 2)
    return bar
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------
local function CanReadyCheck()
    if not (IsInGroup and IsInGroup()) then return false end
    if UnitIsGroupLeader and ns.Safe(UnitIsGroupLeader, "player") then return true end
    if UnitIsGroupAssistant and ns.Safe(UnitIsGroupAssistant, "player") then return true end
    return false
end

function UI.Refresh()
    if not frame or not frame:IsShown() then return end
    local s, t = ns.snap, ns.snap.totals
    local n = #s.members
    local where = GetInstanceInfo and select(1, GetInstanceInfo()) or nil
    local bits = {}
    bits[#bits + 1] = (n > 1) and (n .. " players") or "Solo"
    if where and where ~= "" then bits[#bits + 1] = where end
    if s.inCombat then bits[#bits + 1] = "|cffffbd47in combat, paused|r" end
    head.sub:SetText(table.concat(bits, "  ·  "))
    tabs[1]:SetCount(t.missing or 0)
    head.rc:SetDisabled(not CanReadyCheck())
    local v = UI.views[ns.db.view]
    if v and v.Refresh then v:Refresh() end
    if UI.RefreshDrawer then UI.RefreshDrawer() end
    if ns.Cast then ns.Cast.Revalidate() end
end

---------------------------------------------------------------------------
-- Positions and scale
---------------------------------------------------------------------------
function UI.ApplyScale()
    if frame then frame:SetScale(ns.db.scale or 1) end
end

local function SavePos(f, key)
    local p, _, rp, x, y = f:GetPoint()
    ns.db[key] = { p, rp, x, y }
end
local function LoadPos(f, key, dp, dx, dy)
    f:ClearAllPoints()
    local s = ns.db[key]
    if s then f:SetPoint(s[1], UIParent, s[2], s[3], s[4]) else f:SetPoint(dp, UIParent, dp, dx, dy) end
end

-- Recompute the content area after a resize and let every tab lay itself out again.
function UI.Reflow()
    if not frame then return end
    local w, h = frame:GetWidth() or UI.W, frame:GetHeight() or UI.H
    if w < 100 then w = UI.W end
    if h < 100 then h = UI.H end
    UI.FW, UI.FH = w, h
    UI.CW = w - UI.PAD * 2
    UI.CH = h - UI.HEAD - 10 - UI.PAD
    if UI.windowEdge then
        UI.windowEdge:SetVGradient(C.edgeTop, C.edge, h)
        UI.windowBody:SetVGradient(C.bgTop, C.bg, h - 2)
    end
    -- narrow window: shorter header buttons so the tabs never collide with them
    if head.post then
        local narrow = w < 1100
        head.post:SetLabel(narrow and "" or "Post")
        head.rc:SetLabel(narrow and "Ready" or "Ready check")
    end
    -- the line under the title stops before the tabs
    if head.sub and head.bar then
        local tabsLeft = (w - (head.bar:GetWidth() or 500)) / 2
        head.sub:SetWidth(math.max(80, tabsLeft - (UI.PAD + 52) - 14))
    end
    for _, v in pairs(UI.views) do if v.Layout then v:Layout() end end
    UI.Refresh()
end

function UI.ResetPositions()
    ns.db.pos, ns.db.pillPos, ns.db.size = nil, nil, nil
    if frame then
        frame:SetSize(UI.W, UI.H)
        LoadPos(frame, "pos", "CENTER", 0, 0)
        UI.Reflow()
    end
    if pill then LoadPos(pill, "pillPos", "TOP", 0, -140) end
end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function UI.Build()
    if frame then return end
    frame = CreateFrame("Frame", "MusterFrame", UIParent)
    UI.frame = frame
    frame:SetSize(UI.W, UI.H)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:Hide()
    W.EscClose(frame)
    LoadPos(frame, "pos", "CENTER", 0, 0)
    local sz = ns.db.size
    if sz and sz[1] and sz[2] then
        frame:SetSize(math.max(UI.MINW, math.min(UI.MAXW, sz[1])), math.max(UI.MINH, math.min(UI.MAXH, sz[2])))
    end
    frame:SetResizable(true)
    if frame.SetResizeBounds then pcall(frame.SetResizeBounds, frame, UI.MINW, UI.MINH, UI.MAXW, UI.MAXH)
    else
        if frame.SetMinResize then pcall(frame.SetMinResize, frame, UI.MINW, UI.MINH) end
        if frame.SetMaxResize then pcall(frame.SetMaxResize, frame, UI.MAXW, UI.MAXH) end
    end

    W.Shadow(frame, 20, 28, 0.7)
    local edge = W.Round(frame, C.edge, 20)
    local body = W.Round(frame, C.bg, 19, "BACKGROUND", 1, 1)
    UI.windowEdge, UI.windowBody = edge, body

    -- coloured light, clipped to the window
    local clip = CreateFrame("Frame", nil, frame)
    clip:SetPoint("TOPLEFT", 1, -1)
    clip:SetPoint("BOTTOMRIGHT", -1, 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    -- a faint overhead light, no colour
    local g1 = W.Glow(clip, { 1, 1, 1 }, 900, 260, 0.035)
    g1:SetPoint("CENTER", clip, "TOP", 0, -10)

    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos(self, "pos") end)

    -- header ------------------------------------------------------------------
    local logo = CreateFrame("Frame", nil, frame)
    logo:SetSize(40, 40)
    logo:SetPoint("TOPLEFT", UI.PAD, -19)
    local lt = logo:CreateTexture(nil, "ARTWORK")
    lt:SetAllPoints()
    lt:SetTexture(W.MEDIA .. "logo")
    head.title = W.Text(frame, 18, "S", "Muster", C.text)
    head.title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -2)
    head.sub = W.Cell(frame, 11, "R", 200, C.sec)
    head.sub:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -4)

    local bar = BuildTabs(frame)
    bar:SetPoint("TOP", frame, "TOP", 0, -19)
    head.bar = bar

    local close = W.Button(frame, { icon = "x", w = 34, h = 34, style = "ghost", onClick = function() frame:Hide() end,
        tip = { "Close", "Esc closes it too." } })
    close:SetPoint("TOPRIGHT", -UI.PAD + 4, -22)
    head.rc = W.Button(frame, { text = "Ready check", icon = "check", h = 34, style = "primary",
        onClick = function() if DoReadyCheck then pcall(DoReadyCheck) end end,
        tip = { "Ready check", "Starts a ready check. You need to be leader or assistant." } })
    head.rc:SetPoint("RIGHT", close, "LEFT", -8, 0)
    head.post = W.Button(frame, { text = "Post", icon = "volume", h = 34,
        onClick = function() ns.PostMissing() end,
        tip = { "Post to chat", "Tells the group who still needs which buff. Pick where it goes in Settings." } })
    head.post:SetPoint("RIGHT", head.rc, "LEFT", -8, 0)

    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", UI.PAD, -UI.HEAD)
    line:SetPoint("TOPRIGHT", -UI.PAD, -UI.HEAD)
    W.Gradient(line, "HORIZONTAL", { 1, 1, 1 }, 0.10, { 1, 1, 1 }, 0.03)

    -- content -------------------------------------------------------------------
    local area = CreateFrame("Frame", nil, frame)
    area:SetPoint("TOPLEFT", UI.PAD, -(UI.HEAD + 12))
    area:SetPoint("BOTTOMRIGHT", -UI.PAD, UI.PAD)
    UI.area = area

    -- resize grip (bottom-right corner)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(22, 22)
    grip:SetPoint("BOTTOMRIGHT", -5, 5)
    grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 30)
    grip.dots = {}
    for _, p in ipairs({ { 0, 0 }, { -5, 0 }, { -10, 0 }, { 0, 5 }, { -5, 5 }, { 0, 10 } }) do
        local d = grip:CreateTexture(nil, "OVERLAY")
        d:SetTexture(W.MEDIA .. "circle")
        d:SetSize(3, 3)
        d:SetPoint("BOTTOMRIGHT", p[1] - 5, p[2] + 5)
        d:SetVertexColor(C.muted[1], C.muted[2], C.muted[3], 1)
        grip.dots[#grip.dots + 1] = d
    end
    local function GripColor(c) for _, d in ipairs(grip.dots) do d:SetVertexColor(c[1], c[2], c[3], 1) end end
    grip:SetScript("OnEnter", function() GripColor(C.text) end)
    grip:SetScript("OnLeave", function() GripColor(C.muted) end)
    grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        frame:StopMovingOrSizing()
        ns.db.size = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
        SavePos(frame, "pos")
        UI.Reflow()
    end)
    W.Tip(grip, "Resize", "Drag to make the window bigger or smaller.")

    UI.views.check = UI.BuildCheck(area)
    UI.views.roster = UI.BuildRoster(area)
    UI.views.tracking = UI.BuildTracking(area)
    UI.views.uptime = UI.BuildUptime(area)
    UI.views.settings = UI.BuildSettings(area)

    frame:HookScript("OnShow", function(self)
        self.fade = 0
        self:SetAlpha(0)
        ns.Request()
    end)
    frame:SetScript("OnUpdate", function(self, dt)
        if self.fade and self.fade < 1 then
            self.fade = math.min(1, self.fade + dt * 7)
            self:SetAlpha(self.fade)
        end
        local v = UI.fadeView
        if v then
            v.a = math.min(1, (v.a or 0) + dt * 9)
            v:SetAlpha(v.a)
            if v.a >= 1 then UI.fadeView = nil end
        end
        if UI.reflowPending then UI.reflowPending = nil; UI.Reflow() end
    end)
    frame:SetScript("OnSizeChanged", function() UI.reflowPending = true end)
    -- Esc closes the dialog, then the player drawer, then the window
    frame.onEscape = function()
        if UI.dialog and UI.dialog:IsShown() then UI.dialog:Hide(); return true end
        if UI.drawer and UI.drawer:IsShown() then UI.CloseDrawer(); return true end
        if MusterDropdown and MusterDropdown:IsShown() then MusterDropdown:Hide(); return true end
        return false
    end
    UI.Reflow()
    frame:HookScript("OnHide", function()
        if ns.Cast then ns.Cast.Disarm() end
        if W.HidePopovers then W.HidePopovers() end
        if UI.CloseDrawer then UI.CloseDrawer(true) end
    end)
    UI.ApplyScale()
end

function UI.Toggle()
    UI.Build()
    if frame:IsShown() then frame:Hide() return end
    frame:Show()
    ns.Scan()
    UI.SetView(ns.db.view or "check")
end

---------------------------------------------------------------------------
-- Player drawer: slides in from the right, over the content
---------------------------------------------------------------------------
local drawer
local DW = 380

local function BuildDrawer()
    local o = CreateFrame("Button", nil, frame)
    o:SetAllPoints(frame)
    o:SetFrameLevel((frame:GetFrameLevel() or 1) + 40)
    local dim = W.Round(o, { 0, 0, 0 }, 20)
    dim:SetColor({ 0, 0, 0 }, 0.45)
    o:SetScript("OnClick", function() UI.CloseDrawer() end)
    o:Hide()

    local P = W.Panel(o, DW, UI.H - 24, 16)
    P:EnableMouse(true)
    P:SetPoint("TOPRIGHT", -12, -12)
    P:SetPoint("BOTTOMRIGHT", -12, 12)
    W.Shadow(P, 16, 18, 0.5)
    o.panel = P
    o.slide = 1

    P.glow = W.Glow(P, C.accent, 300, 200, 0.22)
    P.glow:SetPoint("CENTER", P, "TOPLEFT", 60, -40)
    P.tile = W.IconTile(P, 48)
    P.tile:SetPoint("TOPLEFT", 22, -22)
    P.name = W.Text(P, 19, "S", "", C.text)
    P.name:SetPoint("TOPLEFT", P.tile, "TOPRIGHT", 14, -3)
    P.sub = W.Text(P, 11, "R", "", C.sec)
    P.sub:SetPoint("TOPLEFT", P.name, "BOTTOMLEFT", 0, -5)
    local x = W.Button(P, { icon = "x", w = 30, h = 30, style = "ghost", onClick = function() UI.CloseDrawer() end })
    x:SetPoint("TOPRIGHT", -14, -16)
    P.state = UI.Pill(P)
    P.state:SetPoint("TOPRIGHT", -18, -62)

    P.needC = UI.Caption(P, "Needs")
    P.needText = W.Text(P, 12, "M", "", C.good)
    P.chips = W.Pool(function() local c = W.Chip(P, "", C.bad, C.track); c:SetHeight(24); return c end)
    P.trackC = UI.Caption(P, "Tracked buffs")
    P.tiles = {}
    P.allC = UI.Caption(P, "All buffs")
    P.listBg = W.Round(P, C.input, 10, "BACKGROUND", 0, 2)
    P.list = W.List(P, 520, 34, function(p)
        local r = CreateFrame("Frame", nil, p)
        r:EnableMouse(true)
        r.bg = W.Round(r, C.hover, 8)
        r.bg:SetShown(false)
        r.tile = W.IconTile(r, 24)
        r.tile:SetPoint("LEFT", 6, 0)
        r.name = W.Cell(r, 12, "M", 200, C.text2)
        r.src = W.Cell(r, 10, "R", 200, C.muted)
        r.src:SetPoint("LEFT", 40, -7)
        r.time = W.Text(r, 11, "M", "", C.sec, "RIGHT")
        r.time:SetPoint("RIGHT", -42, 0)
        r.add = W.Button(r, { icon = "plus", w = 28, h = 26, style = "accent",
            tip = { "Track this buff", "Muster will check it on everyone who needs it." },
            onClick = function(self) local a = self.row and self.row.a; if a then UI.OpenAddBuff({ query = a.name or tostring(a.id), icon = a.icon }) end end })
        r.add:SetPoint("RIGHT", -6, 0)
        r.add.row = r
        r.tracked = W.Icon(r, "check", 13, C.good)
        r.tracked:SetPoint("RIGHT", -14, 0)
        r:SetScript("OnEnter", function(self)
            self.bg:SetShown(true)
            if not self.a then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if self.a.id and GameTooltip.SetSpellByID then pcall(GameTooltip.SetSpellByID, GameTooltip, self.a.id)
            else GameTooltip:SetText(self.a.name or "?", 1, 1, 1) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(self) self.bg:SetShown(false); GameTooltip:Hide() end)
        return r
    end, function(r, it)
        local a = it.a
        r.a = a
        local tracked = #it.defs > 0
        r.tile:SetIcon(a.icon or D.QUESTION, tracked and W.Mix(C.edge, C.good, 0.5) or C.edge)
        r.name:SetText((a.name or "?") .. ((a.count and a.count > 1) and ("  x" .. a.count) or ""))
        local note = ""
        if tracked and it.defs[1].title:lower() ~= (a.name or ""):lower() then note = "counts as " .. it.defs[1].title end
        if a.srcName then note = (note ~= "" and (note .. "  ·  ") or "") .. "from " .. a.srcName end
        r.src:SetText(note)
        r.name:ClearAllPoints()
        r.name:SetPoint("LEFT", 40, note ~= "" and 6 or 0)
        local left = ns.Left(a)
        r.time:SetText(left and ns.Fmt(left) or "")
        W.SetColor(r.time, (left and left < 120) and C.warn or C.sec)
        r.add:SetShown(not tracked)
        r.tracked:SetShown(tracked)
    end, 2)
    o:SetScript("OnUpdate", function(self, dt)
        if self.slide > 0 then
            self.slide = math.max(0, self.slide - dt * 6)
            local e = self.slide * self.slide
            P:ClearAllPoints()
            P:SetPoint("TOPRIGHT", -12 + e * 60, -12)
            P:SetPoint("BOTTOMRIGHT", -12 + e * 60, 12)
            P:SetAlpha(1 - e)
        end
    end)
    return o
end

local function FillDrawer(m)
    local P = drawer.panel
    drawer.m = m
    local cc = UI.ClassColor(m)
    P.tile:SetIcon(D.classIcons[m.class or ""] or D.QUESTION, cc)
    P.glow:SetGlow(cc, 0.20)
    P.name:SetText(m.name)
    W.SetColor(P.name, cc)
    local bits = { D.classNames[m.class or ""] or "Unknown" }
    if m.role and m.role ~= "NONE" then bits[#bits + 1] = D.roleText[m.role] end
    if ns.snap.raid then bits[#bits + 1] = "Group " .. (m.group or 1) end
    if type(m.level) == "number" and m.level > 0 then bits[#bits + 1] = "Level " .. m.level end
    if m.online and not m.dead and not m.range then bits[#bits + 1] = "out of range" end
    P.sub:SetText(table.concat(bits, "  ·  "))
    local _, col, txt = UI.Status(m)
    P.state:Status(txt, col)

    local y = -96
    P.needC:ClearAllPoints(); P.needC:SetPoint("TOPLEFT", 22, y)
    y = y - 24
    P.chips:ReleaseAll()
    P.needText:Hide()
    if m.unknown then
        P.needText:SetText("The game isn't showing this player's buffs right now."); W.SetColor(P.needText, C.sec)
    elseif #m.need == 0 and #m.soonList == 0 then
        P.needText:SetText("Has everything Muster checks."); W.SetColor(P.needText, C.good)
    end
    if m.unknown or (#m.need == 0 and #m.soonList == 0) then
        P.needText:Show(); P.needText:ClearAllPoints(); P.needText:SetPoint("TOPLEFT", 22, y - 2); y = y - 24
    else
        local x = 22
        local items = {}
        for _, d in ipairs(m.need) do items[#items + 1] = { d.title, C.bad, UI.Tint(C.bad, 0.28) } end
        for _, s in ipairs(m.soonList) do items[#items + 1] = { s.d.title .. "  " .. ns.Fmt(s.left), C.warn, UI.Tint(C.warn, 0.24) } end
        for _, it in ipairs(items) do
            local ch = P.chips:Acquire()
            ch:SetText(it[1], it[2], it[3])
            if x > 22 and x + ch:GetWidth() > DW - 22 then x = 22; y = y - 29 end
            ch:SetPoint("TOPLEFT", P, "TOPLEFT", x, y)
            x = x + ch:GetWidth() + 6
        end
        y = y - 32
    end

    y = y - 12
    P.trackC:ClearAllPoints(); P.trackC:SetPoint("TOPLEFT", 22, y)
    y = y - 24
    local per, size, gap = 9, 30, 7
    local n = 0
    for _, d in ipairs(ns.defs) do
        if d.enabled and D.Wants(m, d) then
            n = n + 1
            local t = P.tiles[n]
            if not t then t = UI.StateTile(P, size); P.tiles[n] = t end
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", P, "TOPLEFT", 22 + ((n - 1) % per) * (size + gap), y - math.floor((n - 1) / per) * (size + gap))
            t:Show()
            t:Set(m, d)
        end
    end
    for i = n + 1, #P.tiles do P.tiles[i]:Hide() end
    y = y - math.max(1, math.ceil(n / per)) * (size + gap) - 12

    local data = {}
    for _, a in ipairs(m.auras or {}) do data[#data + 1] = { a = a, defs = ns.DefsFor(a) } end
    table.sort(data, function(a, b)
        local ta, tb = #a.defs > 0, #b.defs > 0
        if ta ~= tb then return ta end
        return (a.a.name or "") < (b.a.name or "")
    end)
    P.allC:SetText("All buffs  (" .. #data .. ")")
    P.allC:ClearAllPoints(); P.allC:SetPoint("TOPLEFT", 22, y)
    y = y - 22
    local listH = math.max(60, ((UI.FH or UI.H) - 24) + y - 22)
    P.list:ClearAllPoints()
    P.list:SetPoint("TOPLEFT", 18, y - 4)
    P.list:SetPoint("TOPRIGHT", -18, y - 4)
    P.list:SetData(data, "No buffs at all.")
    P.list:Fit(listH - 8)
    P.listBg:SetShown(false)
end

function UI.ShowPlayer(m)
    UI.Build()
    if ns.Cast then ns.Cast.Disarm() end
    if not drawer then drawer = BuildDrawer(); UI.drawer = drawer end
    FillDrawer(m)
    if not drawer:IsShown() then drawer.slide = 1; drawer:Show() end
end

function UI.CloseDrawer() if drawer then drawer:Hide() end end

function UI.RefreshDrawer()
    if drawer and drawer:IsShown() and drawer.m then
        for _, m in ipairs(ns.snap.members) do
            if m.name == drawer.m.name then FillDrawer(m); return end
        end
    end
end

---------------------------------------------------------------------------
-- Buff next key: press a key to bind it
---------------------------------------------------------------------------
function UI.CaptureNextKey()
    if InCombatLockdown and InCombatLockdown() then UI.Toast("Set the key out of combat.", C.warn); return end
    if ns.Cast then ns.Cast.Build() end
    local cap = UI.capture
    if not cap then
        cap = CreateFrame("Frame", nil, UIParent)
        cap:SetAllPoints(UIParent)
        cap:SetFrameStrata("FULLSCREEN_DIALOG")
        cap:EnableKeyboard(true)
        cap:EnableMouse(true)
        cap.shade = cap:CreateTexture(nil, "BACKGROUND")
        cap.shade:SetAllPoints()
        cap.shade:SetColorTexture(0, 0, 0, 0.6)
        cap.text = W.Text(cap, 18, "S", "Press a key for Buff next", C.text, "CENTER")
        cap.text:SetPoint("CENTER", 0, 30)
        cap.sub = W.Text(cap, 12, "R", "Modifiers work too, like Shift+F. Esc cancels.", C.sec, "CENTER")
        cap.sub:SetPoint("TOP", cap.text, "BOTTOM", 0, -10)
        cap:Hide()
        cap:SetScript("OnKeyDown", function(self, key)
            if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then return end
            self:Hide()
            if key == "ESCAPE" or (InCombatLockdown and InCombatLockdown()) then return end
            local combo = key
            if IsAltKeyDown and IsAltKeyDown() then combo = "ALT-" .. combo end
            if IsControlKeyDown and IsControlKeyDown() then combo = "CTRL-" .. combo end
            if IsShiftKeyDown and IsShiftKeyDown() then combo = "SHIFT-" .. combo end
            local old = ns.Cast.NextKey()
            if old and SetBinding then SetBinding(old) end
            if SetBindingClick then SetBindingClick(combo, "MusterNextButton", "LeftButton") end
            if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
            UI.Toast("Buff next is on " .. combo, C.good)
            ns.Request()
            UI.Refresh()
        end)
        cap:SetScript("OnMouseDown", function(self) self:Hide() end)
        UI.capture = cap
    end
    cap:Show()
end

function UI.ClearNextKey()
    if InCombatLockdown and InCombatLockdown() then return end
    local k = ns.Cast and ns.Cast.NextKey()
    if k and SetBinding then SetBinding(k) end
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
    UI.Toast("Buff next key cleared.", C.sec)
    UI.Refresh()
end

---------------------------------------------------------------------------
-- Toast: a short message near the bottom of the window (or the top of the screen when it's closed)
---------------------------------------------------------------------------
local toast
function UI.Toast(text, col)
    col = col or C.text2
    if not toast then
        toast = CreateFrame("Frame", "MusterToast", UIParent)
        toast:SetHeight(34)
        toast:SetFrameStrata("DIALOG")
        toast:SetFrameLevel(60)
        W.Shadow(toast, 17, 12, 0.5)
        toast.edge = W.Round(toast, C.edge, 17)
        toast.body = W.Round(toast, C.pop, 16, "BACKGROUND", 1, 1)
        toast.dot = W.Dot(toast, 8, C.good)
        toast.dot:SetPoint("LEFT", 14, 0)
        toast.text = W.Text(toast, 12, "M", "", C.text)
        toast.text:SetPoint("LEFT", 30, 0)
        toast:Hide()
        toast:SetScript("OnUpdate", function(self, dt)
            self.t = self.t + dt
            local a
            if self.t < 0.15 then a = self.t / 0.15
            elseif self.t < 2.6 then a = 1
            elseif self.t < 3.0 then a = 1 - (self.t - 2.6) / 0.4
            else self:Hide(); return end
            self:SetAlpha(a)
        end)
    end
    toast.text:SetText(text)
    W.SetColor(toast.text, C.text)
    toast.dot:SetVertexColor(col[1], col[2], col[3], 1)
    toast.edge:SetColor(W.Mix(C.edge, col, 0.4))
    toast:SetWidth(math.floor(toast.text:GetStringWidth() + 46))
    toast:ClearAllPoints()
    if frame and frame:IsShown() then
        toast:SetScale(frame:GetScale() or 1)
        toast:SetPoint("BOTTOM", frame, "BOTTOM", 0, 22)
    else
        toast:SetScale(1)
        toast:SetPoint("TOP", UIParent, "TOP", 0, -190)
    end
    toast.t = 0
    toast:SetAlpha(0)
    toast:Show()
end

---------------------------------------------------------------------------
-- Status pill
---------------------------------------------------------------------------
local function PillWanted()
    if not ns.db or not ns.db.pill then return false end
    local w = ns.db.pillWhere or "group"
    if w == "never" then return false end
    if not (IsInGroup and IsInGroup()) then return false end
    if w == "instance" then return (IsInInstance and IsInInstance()) and true or false end
    return true
end
UI.PillWanted = PillWanted

function UI.RefreshPill()
    if not pill then
        pill = CreateFrame("Button", "MusterPill", UIParent)
        pill:SetSize(178, 34)
        pill:SetFrameStrata("MEDIUM")
        pill:SetMovable(true)
        pill:SetClampedToScreen(true)
        pill:RegisterForDrag("LeftButton")
        W.Shadow(pill, 17, 12, 0.5)
        pill.edge = W.Round(pill, C.edge, 17)
        pill.body = W.Round(pill, C.pop, 16, "BACKGROUND", 1, 1)
        pill.body:SetVGradient(C.colTop, C.col, 32)
        pill.glow = W.Glow(pill, C.good, 40, 40, 0.5, "ARTWORK")
        pill.glow:SetPoint("CENTER", pill, "LEFT", 17, 0)
        pill.dot = W.Dot(pill, 8, C.good)
        pill.dot:SetPoint("LEFT", 13, 0)
        pill.text = W.Text(pill, 12, "S", "Muster", C.text)
        pill.text:SetPoint("LEFT", 30, 0)
        pill.pct = W.Text(pill, 11, "S", "", C.sec, "RIGHT")
        pill.pct:SetPoint("RIGHT", -15, 0)
        pill:SetScript("OnClick", function() UI.Toggle() end)
        pill:SetScript("OnDragStart", function(self) self:StartMoving() end)
        pill:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos(self, "pillPos") end)
        pill:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Muster", 1, 1, 1)
            local lines = ns.ReportLines()
            if #lines == 0 then GameTooltip:AddLine("Everyone has their buffs.", C.good[1], C.good[2], C.good[3]) end
            for i, l in ipairs(lines) do
                if i > 8 then GameTooltip:AddLine("...", C.muted[1], C.muted[2], C.muted[3]); break end
                GameTooltip:AddLine(l, C.text2[1], C.text2[2], C.text2[3], true)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click to open, drag to move.", C.muted[1], C.muted[2], C.muted[3])
            GameTooltip:Show()
        end)
        pill:SetScript("OnLeave", function() GameTooltip:Hide() end)
        LoadPos(pill, "pillPos", "TOP", 0, -140)
    end
    local want = PillWanted()
    pill:SetShown(want and true or false)
    if not want then return end
    local t = ns.snap.totals
    local col, txt = C.good, "All buffed"
    if (t.eligible or 0) == 0 then col, txt = C.muted, "Muster"
    elseif ns.snap.inCombat then col, txt = C.warn, "In combat"
    elseif (t.missing or 0) > 0 then col, txt = C.bad, t.missing .. (t.missing == 1 and " buff missing" or " buffs missing")
    elseif (t.soon or 0) > 0 then col, txt = C.warn, t.soon .. " running out" end
    pill.text:SetText(txt)
    pill.pct:SetText((t.eligible or 0) > 0 and (math.floor((t.ratio or 1) * 100 + 0.5) .. "%") or "")
    pill.dot:SetVertexColor(col[1], col[2], col[3], 1)
    pill.glow:SetGlow(col, 0.45)
    pill.edge:SetVGradient(W.Mix(C.edgeTop, col, 0.35), W.Mix(C.edge, col, 0.2), 34)
end

function ns.Init()
    ns.SetWanted(function()
        return (frame and frame:IsShown()) or PillWanted() or (ns.Cast and ns.Cast.NextKey() ~= nil)
    end)
    if ns.Cast then ns.Cast.Init() end
    ns.Listen(function() UI.Refresh(); UI.RefreshPill() end)
    UI.RefreshPill()
    local f = CreateFrame("Frame")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", function() UI.RefreshPill() end)
    ns.Print(ns.VERSION .. " loaded. Type /muster to open.")
end
