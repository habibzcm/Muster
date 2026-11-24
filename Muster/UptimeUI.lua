-- Muster - Uptime tab: group uptime ring, buffs, a heat map of players against buffs, and the buffers.
local ADDON_NAME, ns = ...
local W, D, UI = ns.W, ns.Data, ns.UI
local C = W.C
local Hex = W.Hex
local U = ns.Uptime

local LW = 296            -- left column
local GAP = 12
local TOOL = 46           -- toolbar height incl. gap
local NAME_W, OVERALL_W = 196, 74
local ROW_H = 34

local SEGS = {
    { key = "boss", text = "Boss fights", tip = "Only while a boss was being fought." },
    { key = "combat", text = "All fights", tip = "Every fight, bosses and trash." },
    { key = "all", text = "Whole run", tip = "From entering to leaving, between pulls too." },
}

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------
local function Pct(p) return p and (math.floor(p * 100 + 0.5) .. "%") or "-" end

-- 95%+ green, 80%+ amber, below red; blended so 94% and 81% don't look identical
local function Heat(p)
    if not p then return C.muted end
    if p >= 0.95 then return C.good end
    if p >= 0.80 then return W.Mix(C.warn, C.good, (p - 0.80) / 0.15 * 0.55) end
    return W.Mix(C.bad, C.warn, math.max(0, (p - 0.5) / 0.3) * 0.5)
end
UI.Heat = Heat

local function Dur(s)
    s = math.floor((s or 0) + 0.5)
    if s >= 3600 then return string.format("%dh %02dm", math.floor(s / 3600), math.floor(s % 3600 / 60)) end
    if s >= 60 then return string.format("%dm %02ds", math.floor(s / 60), s % 60) end
    return s .. "s"
end
UI.UptimeDur = Dur

local function Short(s)
    s = math.floor((s or 0) + 0.5)
    if s >= 3600 then return string.format("%dh%02d", math.floor(s / 3600), math.floor(s % 3600 / 60)) end
    if s >= 60 then return math.floor(s / 60) .. "m" end
    return s .. "s"
end

-- "33s", "1m 05s", "1h 02m": precise enough to tell 65 s from 110 s
local function Mid(s)
    s = math.floor((s or 0) + 0.5)
    if s >= 3600 then return string.format("%dh %02dm", math.floor(s / 3600), math.floor(s % 3600 / 60)) end
    if s >= 60 then return string.format("%dm %02ds", math.floor(s / 60), s % 60) end
    return s .. "s"
end

local function When(t)
    if not t then return "" end
    local today = date("%Y%m%d")
    local day = date("%Y%m%d", t)
    if day == today then return "Today " .. date("%H:%M", t) end
    local ago = (time() - t) / 86400
    if ago < 2 and date("%Y%m%d", time() - 86400) == day then return "Yesterday " .. date("%H:%M", t) end
    if ago < 6 then return date("%a %H:%M", t) end
    return (date("%d %b", t):gsub("^0", ""))
end

local SHORT = { fort = "Stamina", spirit = "Spirit", motw = "Mark", int = "Int", bless = "Bless", bshout = "Shout",
                tsa = "Trueshot", shadow = "Shadow", flask = "Flask", food = "Food" }
local function ShortTitle(dd)
    if SHORT[dd.key] then return SHORT[dd.key] end
    local w = (dd.title or ""):match("^[%w'%-]+") or dd.title or ""
    return #w > 10 and (w:sub(1, 9) .. ".") or w
end

local function Plural(n, one, many) return n .. " " .. (n == 1 and one or (many or (one .. "s"))) end

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------
function UI.BuildUptime(parent)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v:Hide()
    v.sel = nil          -- "cur" or a history index
    v.boss = 0

    local function Run()
        if v.sel == "cur" then return U.Current() end
        return U.History()[v.sel or 0]
    end

    -----------------------------------------------------------------------
    -- Toolbar
    -----------------------------------------------------------------------
    v.runDD = W.Dropdown(v, 262, {}, function() return v.sel end, function(k) v.sel = k; v.boss = 0; UI.Refresh() end, 34)
    v.runDD:SetPoint("TOPLEFT", 0, 0)
    v.seg = W.Segment(v, SEGS, function() return ns.db.uptimeSeg end,
        function(k) ns.db.uptimeSeg = k; v.boss = 0; UI.Refresh() end, 34)
    v.seg:SetPoint("LEFT", v.runDD, "RIGHT", 8, 0)
    v.bossDD = W.Dropdown(v, 176, {}, function() return v.boss end, function(k) v.boss = k; UI.Refresh() end, 34)
    v.bossDD:SetPoint("LEFT", v.seg, "RIGHT", 8, 0)

    v.post = W.Button(v, { text = "Post uptime", icon = "volume", h = 34,
        onClick = function() local r = Run(); if r then U.PostSummary(r, ns.db.uptimeSeg, v.boss > 0 and v.boss or nil) end end,
        tip = { "Post to chat", "Posts this view's numbers: each buff, the lowest players and the top buffer. Where it goes is set under Settings, Posting to chat." } })
    v.post:SetPoint("TOPRIGHT", 0, 0)
    v.action = W.Button(v, { text = "End run", icon = "check", h = 34, onClick = function()
        if U.Current() then U.Stop(); v.sel = 1 else U.StartManual(); v.sel = "cur" end
        v.boss = 0
        UI.Refresh()
    end })
    v.action:SetPoint("RIGHT", v.post, "LEFT", -8, 0)
    v.action:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        if U.Current() then
            GameTooltip:SetText("End this run", 1, 1, 1)
            GameTooltip:AddLine("Keeps it in history. Inside a dungeon a new run starts straight away - useful after a reset.", 0.75, 0.77, 0.8, true)
        else
            GameTooltip:SetText("Start recording", 1, 1, 1)
            GameTooltip:AddLine("Runs start by themselves in dungeons and raids. Start one by hand for a world boss or an open-world event.", 0.75, 0.77, 0.8, true)
        end
        GameTooltip:Show()
    end)
    v.action:HookScript("OnLeave", function() GameTooltip:Hide() end)
    v.del = W.ConfirmButton(v, { icon = "trash", h = 34, w = 34, style = "ghost", confirmText = "",
        tip = { "Delete this run", "Click twice to remove it from history." } }, function()
        local r = Run()
        if r and v.sel ~= "cur" then U.DeleteRun(r); v.sel = nil; UI.Refresh() end
    end)
    v.del:SetPoint("RIGHT", v.action, "LEFT", -8, 0)

    -----------------------------------------------------------------------
    -- Left column: group ring and buffs
    -----------------------------------------------------------------------
    local L = W.Panel(v, LW, 400, 16)
    L:SetPoint("TOPLEFT", 0, -TOOL)
    L:SetPoint("BOTTOMLEFT", 0, 0)
    v.left = L
    L.cap = UI.Caption(L, "Group uptime")
    L.cap:SetPoint("TOPLEFT", 20, -20)
    L.state = CreateFrame("Frame", nil, L)
    L.state:SetSize(120, 16)
    L.state:SetPoint("TOPRIGHT", -18, -19)
    L.state.dot = W.Dot(L.state, 7, C.good)
    L.state.text = W.Text(L.state, 10, "S", "", C.good, "RIGHT")
    L.state.text:SetPoint("RIGHT", 0, 0)
    L.state.dot:SetPoint("RIGHT", L.state.text, "LEFT", -6, 0)
    L.state:SetScript("OnUpdate", function(self, el)
        if not self.pulse then self.dot:SetAlpha(1) return end
        self.t = (self.t or 0) + el
        self.dot:SetAlpha(0.45 + 0.55 * (0.5 + 0.5 * math.cos(self.t * 3.2)))
    end)

    L.ring = W.Ring(L, 122, 40, 7)
    L.ring:SetPoint("TOPLEFT", 18, -42)
    L.pct = W.Text(L, 28, "S", "-", C.text, "CENTER")
    L.pct:SetPoint("CENTER", L.ring, "CENTER", 0, 6)
    L.pctL = W.Text(L, 9, "M", "", C.muted, "CENTER")
    L.pctL:SetPoint("TOP", L.pct, "BOTTOM", 0, -3)
    L.say = W.Text(L, 13, "S", "", C.text)
    L.say:SetPoint("TOPLEFT", 156, -54)
    L.say:SetWidth(LW - 156 - 18)
    L.say:SetJustifyH("LEFT")
    if L.say.SetSpacing then L.say:SetSpacing(3) end
    L.saySub = W.Text(L, 10, "R", "", C.muted)
    L.saySub:SetPoint("TOPLEFT", L.say, "BOTTOMLEFT", 0, -8)
    L.saySub:SetWidth(LW - 156 - 18)
    L.saySub:SetJustifyH("LEFT")
    L.footIcon = W.Icon(L, "info", 11, C.muted)
    L.footIcon:SetPoint("TOPLEFT", 20, -176)
    L.foot = W.Text(L, 10, "R", "", C.sec)
    L.foot:SetPoint("TOPLEFT", 36, -177)
    L.footHit = CreateFrame("Frame", nil, L)
    L.footHit:SetPoint("TOPLEFT", 18, -172)
    L.footHit:SetSize(LW - 36, 20)
    L.footHit:EnableMouse(true)
    L.footHit:SetScript("OnEnter", function(self)
        local vis, src = U.Visibility()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Buffs during fights", 1, 1, 1)
        local t = {
            unknown = "Muster hasn't seen a fight in a group yet. After a pull or two it knows whether the game shows buffs during fights.",
            ok = "The game shows buffs during fights, so fights are measured directly.",
            mixed = "During fights the game hides some buffs. A buff that was up before stays counted as up until it runs out (or the player dies), so fight numbers are a close estimate. Between pulls everything is read directly.",
            hidden = "During fights the game hides buffs. A buff that was up before stays counted as up until it runs out (or the player dies), so fight numbers are a close estimate. Between pulls everything is read directly.",
        }
        GameTooltip:AddLine(t[vis], 0.75, 0.77, 0.8, true)
        if vis ~= "unknown" and src ~= "unknown" then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(src == "ok" and "Who cast a buff can be seen during fights too." or "Who cast a buff can't be seen during fights; buffers are credited from between pulls.", 0.6, 0.62, 0.66, true)
        end
        GameTooltip:Show()
    end)
    L.footHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local ldiv = L:CreateTexture(nil, "ARTWORK")
    ldiv:SetHeight(1)
    ldiv:SetPoint("TOPLEFT", 18, -200)
    ldiv:SetPoint("TOPRIGHT", -18, -200)
    ldiv:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.8)
    L.bcap = UI.Caption(L, "Buffs")
    L.bcap:SetPoint("TOPLEFT", 20, -216)
    L.bhint = W.Text(L, 10, "R", "", C.muted, "RIGHT")
    L.bhint:SetPoint("TOPRIGHT", -20, -215)

    local function BuffTip(self)
        local dd = self.dd
        if not dd then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(dd.title, 1, 1, 1)
        if dd.never then
            GameTooltip:AddLine("Nobody had it at any point, so it isn't counted.", C.sec[1], C.sec[2], C.sec[3], true)
        else
            local col = Heat(dd.pct)
            GameTooltip:AddDoubleLine("Kept up", Pct(dd.pct), C.muted[1], C.muted[2], C.muted[3], col[1], col[2], col[3])
            GameTooltip:AddDoubleLine("Missing, all players", Dur(dd.e - dd.u), C.muted[1], C.muted[2], C.muted[3], 1, 1, 1)
            GameTooltip:AddDoubleLine("Players measured", tostring(dd.members), C.muted[1], C.muted[2], C.muted[3], 1, 1, 1)
            if dd.d > 0 then
                GameTooltip:AddDoubleLine("Fell off", Plural(dd.d, "time"), C.muted[1], C.muted[2], C.muted[3], 1, 1, 1)
            end
            if dd.r > 0 then
                GameTooltip:AddDoubleLine("Back after", Mid(dd.rs / dd.r) .. " on average", C.muted[1], C.muted[2], C.muted[3], 1, 1, 1)
                GameTooltip:AddDoubleLine("Slowest", Dur(dd.rm), C.muted[1], C.muted[2], C.muted[3], 1, 1, 1)
            end
        end
        if dd.optional then GameTooltip:AddLine("Optional: not in the group number.", C.muted[1], C.muted[2], C.muted[3]) end
        GameTooltip:Show()
    end

    v.buffs = W.List(L, UI.MAXH, 48, function(p)
        local r = CreateFrame("Button", nil, p)
        r.bg = W.Round(r, C.hover, 10)
        r.bg:SetShown(false)
        r.icon = W.IconTile(r, 28)
        r.icon:SetPoint("TOPLEFT", 8, -8)
        r.title = W.Cell(r, 12, "S", 150, C.text)
        r.title:SetPoint("TOPLEFT", 46, -8)
        r.pct = W.Text(r, 13, "S", "", C.text, "RIGHT")
        r.pct:SetPoint("TOPRIGHT", -10, -7)
        r.bar = W.Bar(r, 180, 5)
        r.bar:SetPoint("TOPLEFT", 46, -26)
        r.sub = W.Cell(r, 10, "R", 200, C.muted)
        r.sub:SetPoint("TOPLEFT", 46, -34)
        r:SetScript("OnEnter", function(self) self.bg:SetShown(true); self.bg:SetColor(C.hover, 0.5); BuffTip(self) end)
        r:SetScript("OnLeave", function(self) self.bg:SetShown(false); GameTooltip:Hide() end)
        return r
    end, function(r, dd)
        r.dd = dd
        local w = (r:GetWidth() or (LW - 40))
        if w < 50 then w = LW - 40 end
        r.bar.w = w - 46 - 10
        r.bar:SetWidth(r.bar.w)
        r.title:SetWidth(w - 46 - 60)
        r.sub:SetWidth(w - 46 - 10)
        r.title:SetText(dd.title)
        if dd.never then
            r.icon:SetIcon(dd.icon, C.line, true)
            r.pct:SetText("")
            W.SetColor(r.title, C.muted)
            r.bar:SetValue(0, C.track, true)
            r.sub:SetText("Nobody had it, so it isn't counted")
            return
        end
        local col = Heat(dd.pct)
        r.icon:SetIcon(dd.icon, W.Mix(C.edge, col, 0.55))
        W.SetColor(r.title, dd.optional and C.text2 or C.text)
        r.pct:SetText(Pct(dd.pct))
        W.SetColor(r.pct, col)
        r.bar:SetValue(dd.pct, col)
        local bits = {}
        if dd.d > 0 then bits[#bits + 1] = "Fell off " .. Plural(dd.d, "time")
        elseif dd.pct < 0.995 then bits[#bits + 1] = "Some players never had it"
        else bits[#bits + 1] = "Never fell off" end
        if dd.r > 0 then bits[#bits + 1] = "back after " .. Mid(dd.rs / dd.r) end
        if dd.optional then bits[#bits + 1] = "optional" end
        r.sub:SetText(table.concat(bits, "  ·  "))
    end, 2)
    v.buffs:SetPoint("TOPLEFT", 12, -232)
    v.buffs:SetPoint("TOPRIGHT", -12, -232)

    -----------------------------------------------------------------------
    -- Right: players heat map, or buffers
    -----------------------------------------------------------------------
    local R = W.Panel(v, 400, 400, 16)
    R:SetPoint("TOPLEFT", LW + GAP, -TOOL)
    R:SetPoint("BOTTOMRIGHT", 0, 0)
    v.right = R
    R.cap = UI.Caption(R, "Players")
    R.cap:SetPoint("TOPLEFT", 20, -20)
    R.hint = W.Text(R, 10, "R", "", C.muted)
    R.hint:SetPoint("LEFT", R.cap.t, "RIGHT", 10, 0)
    R.tab = W.Segment(R, { { key = "players", text = "Players" }, { key = "buffers", text = "Buffers" } },
        function() return ns.db.uptimeTab end, function(k) ns.db.uptimeTab = k; UI.Refresh() end, 28)
    R.tab:SetPoint("TOPRIGHT", -16, -12)

    -- banner: the game hides buffs in combat (only when it matters for the slice on screen)
    R.banner = CreateFrame("Frame", nil, R)
    R.banner:SetHeight(32)
    R.banner:SetPoint("TOPLEFT", 14, -48)
    R.banner:SetPoint("TOPRIGHT", -14, -48)
    R.banner.bg = W.Round(R.banner, UI.Tint(C.warn, 0.16), 8)
    R.banner.icon = W.Icon(R.banner, "info", 13, C.warn)
    R.banner.icon:SetPoint("LEFT", 12, 0)
    R.banner.text = W.Cell(R.banner, 11, "R", 500, C.text2)
    R.banner.text:SetPoint("LEFT", 32, 0)
    R.banner:Hide()

    -- column header for the heat map
    local head = CreateFrame("Frame", nil, R)
    head:SetHeight(46)
    v.head = head
    head.name = W.Heading(head, "Player")
    head.name:SetPoint("BOTTOMLEFT", 12, 6)
    head.overall = CreateFrame("Button", nil, head)
    head.overall:SetSize(OVERALL_W, 22)
    head.overall:SetPoint("BOTTOMRIGHT", -8, 2)
    head.overall.t = W.Heading(head.overall, "All buffs")
    head.overall.t:SetPoint("RIGHT", 0, 0)
    head.overall.s = W.Icon(head.overall, "chevron", 11, C.accent)
    head.overall.s:SetPoint("RIGHT", head.overall.t, "LEFT", -4, 0)
    head.overall:SetScript("OnClick", function() v.sortName = not v.sortName; UI.Refresh() end)
    W.Tip(head.overall, "All buffs", "Each player's number across every counted buff. Click to sort lowest first or by name.")
    head.tiles = {}
    local hdiv = R:CreateTexture(nil, "ARTWORK")
    hdiv:SetHeight(1)
    hdiv:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.8)
    v.hdiv = hdiv

    local cols = { list = {}, x = {}, step = 40 }

    local function CellTip(self)
        local cell, dd, row = self.cell, self.dd, self.row
        if not (dd and row) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local cc = UI.ClassColor(row)
        GameTooltip:SetText(dd.title, 1, 1, 1)
        GameTooltip:AddLine(row.name, cc[1], cc[2], cc[3])
        if not cell then
            GameTooltip:AddLine("Not needed, or never measured.", C.muted[1], C.muted[2], C.muted[3])
            GameTooltip:Show()
            return
        end
        local p = cell.u / cell.e
        local col = Heat(p)
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Kept up", Pct(p), C.muted[1], C.muted[2], C.muted[3], col[1], col[2], col[3])
        GameTooltip:AddDoubleLine("Up", Dur(cell.u) .. " of " .. Dur(cell.e), C.muted[1], C.muted[2], C.muted[3], 1, 1, 1)
        if cell.e - cell.u >= 1 then
            GameTooltip:AddDoubleLine("Missing", Dur(cell.e - cell.u), C.muted[1], C.muted[2], C.muted[3], C.bad[1], C.bad[2], C.bad[3])
        end
        if cell.d > 0 then GameTooltip:AddDoubleLine("Fell off", Plural(cell.d, "time"), C.muted[1], C.muted[2], C.muted[3], 1, 1, 1) end
        if cell.r > 0 then
            GameTooltip:AddDoubleLine("Back after", Dur(cell.rs / cell.r) .. (cell.r > 1 and (" avg, slowest " .. Dur(cell.rm)) or ""),
                C.muted[1], C.muted[2], C.muted[3], 1, 1, 1)
        end
        if cell.src then GameTooltip:AddDoubleLine("Last cast by", cell.src, C.muted[1], C.muted[2], C.muted[3], 1, 1, 1) end
        GameTooltip:Show()
    end

    local function MakeCell(parent)
        local c = CreateFrame("Frame", nil, parent)
        c:SetSize(36, 22)
        c.bg = W.Round(c, C.track, 6)
        c.t = W.Text(c, 10, "S", "", C.text, "CENTER")
        c.t:SetPoint("CENTER", 0, 0)
        c.dash = c:CreateTexture(nil, "ARTWORK")
        c.dash:SetSize(8, 2)
        c.dash:SetPoint("CENTER")
        c.dash:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
        c:EnableMouse(true)
        c:SetScript("OnEnter", CellTip)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return c
    end

    -- the colour key and a line on how to read the view, at the bottom of the panel
    R.key = CreateFrame("Frame", nil, R)
    R.key:SetHeight(18)
    R.key:SetPoint("BOTTOMLEFT", 20, 14)
    R.key:SetPoint("BOTTOMRIGHT", -20, 14)
    local kx = 0
    R.key.items = {}
    for _, k in ipairs({ { C.good, "95% or more" }, { C.warn, "80 to 94%" }, { C.bad, "under 80%" } }) do
        local sw = CreateFrame("Frame", nil, R.key)
        sw:SetSize(12, 12)
        sw:SetPoint("LEFT", kx, 0)
        W.Round(sw, W.Mix(C.card, k[1], 0.45), 3)
        local t = W.Text(R.key, 10, "R", k[2], C.sec)
        t:SetPoint("LEFT", sw, "RIGHT", 6, 0)
        kx = kx + 18 + (t:GetStringWidth() or 60) + 18
        R.key.items[#R.key.items + 1] = sw
        R.key.items[#R.key.items + 1] = t
    end
    local dash = R.key:CreateTexture(nil, "ARTWORK")
    dash:SetSize(8, 2); dash:SetPoint("LEFT", kx + 2, 0)
    dash:SetColorTexture(C.line[1], C.line[2], C.line[3], 1)
    local dt = W.Text(R.key, 10, "R", "not needed", C.sec)
    dt:SetPoint("LEFT", dash, "RIGHT", 8, 0)
    R.key.hover = W.Text(R.key, 10, "R", "Hover a box for details", C.muted, "RIGHT")
    R.key.hover:SetPoint("RIGHT", 0, 0)
    R.key.grid = { dash, dt }
    R.explain = W.Cell(R, 10, "R", 600, C.muted)
    R.explain:SetPoint("BOTTOMLEFT", 20, 16)
    R.explain:SetText("Kept up: how much of the time their buffs stayed up  ·  Avg rebuff: how fast they put one back")

    v.players = W.List(R, UI.MAXH, ROW_H, function(p)
        local r = CreateFrame("Frame", nil, p)
        r.bg = W.Round(r, C.card, 9)
        r.stripF = CreateFrame("Frame", nil, r)
        r.stripF:SetPoint("TOPLEFT", 0, -8); r.stripF:SetPoint("BOTTOMLEFT", 0, 8); r.stripF:SetWidth(3)
        r.strip = W.Round(r.stripF, C.text, 1, "ARTWORK")
        r.cls = W.IconTile(r, 22)
        r.cls:SetPoint("LEFT", 12, 0)
        r.name = W.Cell(r, 12, "S", NAME_W - 42 - 62, C.text)
        r.name:SetPoint("LEFT", 42, 0)
        r.role = W.Text(r, 9, "M", "", C.muted, "RIGHT")
        r.role:SetPoint("RIGHT", r, "LEFT", NAME_W - 6, 0)
        r.cells = {}
        r.overall = UI.Pill(r)
        r.overall:SetPoint("RIGHT", -10, 0)
        return r
    end, function(r, row)
        local cc = UI.ClassColor(row)
        r.bg:SetColor(row.me and UI.Tint(C.accent, 0.10) or C.card, 0.85)
        r.strip:SetColor(cc)
        r.cls:SetIcon(D.classIcons[row.class or ""] or D.QUESTION, W.Mix(C.edge, cc, 0.4))
        r.name:SetText(row.name .. (row.me and "  (you)" or ""))
        W.SetColor(r.name, cc)
        local rt = row.role and D.roleText[row.role] or ""
        if v.lastRun and v.lastRun.raid and row.group then rt = (rt ~= "" and (rt .. " · ") or "") .. "G" .. row.group end
        r.role:SetText(rt:upper())
        for i, dd in ipairs(cols.list) do
            local c = r.cells[i]
            if not c then c = MakeCell(r); r.cells[i] = c end
            c:ClearAllPoints()
            c:SetSize(cols.cw, 22)
            c:SetPoint("LEFT", r, "LEFT", cols.x[i], 0)
            c:Show()
            local cell = row.cells[dd.key]
            c.cell, c.dd, c.row = cell, dd, row
            if cell and not dd.never then
                local p = cell.u / cell.e
                local col = Heat(p)
                c.bg:SetShown(true)
                c.bg:SetColor(W.Mix(C.card, col, p >= 0.995 and 0.18 or 0.30))
                c.t:SetText(Pct(p >= 0.995 and 1 or p))
                W.SetColor(c.t, W.Mix(col, C.text, 0.25))
                c.dash:Hide()
            else
                c.bg:SetShown(cell ~= nil)
                c.bg:SetColor(C.track, 0.35)
                c.t:SetText("")
                c.dash:Show()
            end
        end
        for i = #cols.list + 1, #r.cells do r.cells[i]:Hide() end
        if row.pct then r.overall:Status(Pct(row.pct), Heat(row.pct)) else r.overall:Status("-", C.muted) end
    end, 4)

    -- buffers ----------------------------------------------------------------
    local function BufferTip(self)
        local cr = self.cr
        if not cr then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local cc = UI.ClassColor(cr)
        GameTooltip:SetText(cr.name, cc[1], cc[2], cc[3])
        if self.top then GameTooltip:AddLine("Top buffer of this view", C.warn[1], C.warn[2], C.warn[3]) end
        GameTooltip:AddLine("How well their buffs stayed up on the players they buffed.", C.muted[1], C.muted[2], C.muted[3], true)
        for _, k in ipairs(cr.keys) do
            GameTooltip:AddLine(" ")
            local col = Heat(k.pct)
            GameTooltip:AddDoubleLine(k.title, Pct(k.pct), 1, 1, 1, col[1], col[2], col[3])
            local bits = {}
            if k.d > 0 then bits[#bits + 1] = Plural(k.d, "drop") end
            if k.r > 0 then bits[#bits + 1] = Plural(k.r, "rebuff") .. ", " .. Mid(k.rs / k.r) .. " on average" end
            if #bits > 0 then GameTooltip:AddLine(table.concat(bits, "  ·  "), C.sec[1], C.sec[2], C.sec[3]) end
        end
        GameTooltip:Show()
    end

    v.buffers = W.List(R, UI.MAXH, 58, function(p)
        local r = CreateFrame("Frame", nil, p)
        r:EnableMouse(true)
        r.bg = W.Round(r, C.card, 10)
        r.glow = W.Glow(r, C.warn, 260, 58, 0)
        r.glow:SetPoint("LEFT", -40, 0)
        r.cls = W.IconTile(r, 32)
        r.cls:SetPoint("LEFT", 12, 0)
        r.name = W.Cell(r, 13, "S", 170, C.text)
        r.name:SetPoint("TOPLEFT", 54, -12)
        r.crown = W.Chip(r, "", C.warn, UI.Tint(C.warn, 0.25))
        r.crown:SetHeight(18)
        r.crownIcon = W.Icon(r.crown, "crown", 10, C.warn)
        r.crownIcon:SetPoint("LEFT", 7, 0)
        r.crown.text:ClearAllPoints()
        r.crown.text:SetPoint("LEFT", 21, 0)
        r.what = W.Cell(r, 10, "R", 220, C.muted)
        r.what:SetPoint("TOPLEFT", 54, -31)
        r.stats = {}
        for i = 1, 4 do
            local n = W.Text(r, 14, "S", "", C.text, "RIGHT")
            local l = W.Text(r, 9, "M", "", C.muted, "RIGHT")
            l:SetPoint("TOPRIGHT", n, "BOTTOMRIGHT", 0, -2)
            r.stats[i] = { n = n, l = l }
        end
        r:SetScript("OnEnter", function(self) self.bg:SetColor(C.hover, 0.9); BufferTip(self) end)
        r:SetScript("OnLeave", function(self) self.bg:SetColor(C.card, 0.85); GameTooltip:Hide() end)
        return r
    end, function(r, cr)
        r.cr = cr
        r.top = v.summary and v.summary.top == cr
        local cc = UI.ClassColor(cr)
        r.bg:SetColor(C.card, 0.85)
        r.cls:SetIcon(D.classIcons[cr.class or ""] or D.QUESTION, W.Mix(C.edge, r.top and C.warn or cc, r.top and 0.7 or 0.4))
        r.name:SetText(cr.name)
        W.SetColor(r.name, cc)
        r.glow:SetGlow(C.warn, r.top and 0.10 or 0)
        if r.top then
            r.crown:SetText("Top buffer")
            r.crown:SetWidth(r.crown:GetWidth() + 14)
            r.crown:ClearAllPoints()
            r.crown:SetPoint("LEFT", r.name, "LEFT", math.min(r.name:GetStringWidth() + 10, 180), 0)
            r.crown:Show()
        else
            r.crown:Hide()
        end
        local titles = {}
        for _, k in ipairs(cr.keys) do titles[#titles + 1] = k.title end
        r.what:SetText(table.concat(titles, "  ·  "))
        local w = r:GetWidth() or 500
        if w < 100 then w = 500 end
        local vals = {
            { Pct(cr.pct), "kept up", Heat(cr.pct) },
            { tostring(cr.covered), "players", C.text },
            { tostring(cr.d), "drops", cr.d > 0 and C.warn or C.text },
            { cr.r > 0 and Mid(cr.rs / cr.r) or "-", "avg rebuff", C.text },
        }
        local colW = w > 640 and 92 or 76
        r.what:SetWidth(math.max(80, w - 54 - colW * 4 - 20))
        r.name:SetWidth(math.max(80, w - 54 - colW * 4 - 20 - (r.top and 96 or 0)))
        for i = 1, 4 do
            local s = r.stats[5 - i]
            s.n:ClearAllPoints()
            s.n:SetPoint("TOPRIGHT", -(16 + (i - 1) * colW), -12)
            local val = vals[5 - i]
            s.n:SetText(val[1]); W.SetColor(s.n, val[3])
            s.l:SetText(val[2]:upper())
        end
    end, 6)

    -----------------------------------------------------------------------
    -- Empty state: nothing recorded yet
    -----------------------------------------------------------------------
    local E = W.Panel(v, 520, 300, 18)
    E:SetPoint("CENTER", 0, -10)
    v.empty = E
    E.glow = W.Glow(E, C.accent, 300, 160, 0.06)
    E.glow:SetPoint("CENTER", E, "TOP", 0, -40)
    E.ring = W.Ring(E, 84, 30, 6)
    E.ring:SetPoint("TOP", 0, -30)
    E.ring:SetValue(0.72, C.good, C.warn)
    E.icon = W.Icon(E, "clock", 26, C.text)
    E.icon:SetPoint("CENTER", E.ring, "CENTER", 0, 0)
    E.title = W.Text(E, 17, "S", "No runs yet", C.text, "CENTER")
    E.title:SetPoint("TOP", E.ring, "BOTTOM", 0, -18)
    E.desc = W.Text(E, 12, "R", "", C.sec, "CENTER")
    E.desc:SetPoint("TOP", E.title, "BOTTOM", 0, -10)
    E.desc:SetWidth(440)
    if E.desc.SetSpacing then E.desc:SetSpacing(3) end
    E.desc:SetText("Muster starts recording by itself when you enter a dungeon or raid with a group. You'll see how well every buff "
        .. "stayed up, for each player, and which buffers kept theirs going - per boss, in combat or for the whole run.")
    E.start = W.Button(E, { text = "Start recording now", icon = "bolt", h = 34, style = "primary",
        onClick = function() U.StartManual(); v.sel = "cur"; UI.Refresh() end,
        tip = { "Start recording", "For a world boss or an open-world event. Dungeons and raids start by themselves." } })
    E.start:SetPoint("BOTTOM", 0, 26)

    -- a run with nothing to show for the chosen slice
    local N = CreateFrame("Frame", nil, R)
    N:SetSize(360, 120)
    N:SetPoint("CENTER", 0, -14)
    N.icon = W.Icon(N, "hourglass", 22, C.muted)
    N.icon:SetPoint("TOP", 0, 0)
    N.title = W.Text(N, 13, "S", "", C.text2, "CENTER")
    N.title:SetPoint("TOP", N.icon, "BOTTOM", 0, -10)
    N.body = W.Text(N, 11, "R", "", C.muted, "CENTER")
    N.body:SetPoint("TOP", N.title, "BOTTOM", 0, -6)
    N.body:SetWidth(340)
    v.none = N

    -----------------------------------------------------------------------
    -- Layout
    -----------------------------------------------------------------------
    local function Columns(defs)
        local list = {}
        for _, dd in ipairs(defs) do if not dd.never then list[#list + 1] = dd end end
        local rw = (UI.CW - LW - GAP) - 28 - 8
        local avail = rw - NAME_W - OVERALL_W - 12
        local n = math.max(1, #list)
        local step = math.max(38, math.min(104, math.floor(avail / n)))
        local cw = math.max(34, math.min(56, step - 8))
        local x = {}
        for i = 1, #list do x[i] = NAME_W + (i - 1) * step + math.floor((step - cw) / 2) end
        cols = { list = list, x = x, step = step, cw = cw }
    end

    function v:Layout()
        local h = UI.CH
        self:FitToolbar()
        self.left:SetHeight(h - TOOL)
        self.left:Paint()
        self.right:Paint()
        self.buffs:Fit(h - TOOL - 232 - 12)
        local top = self.right.banner:IsShown() and 88 or 50
        self.head:ClearAllPoints()
        self.head:SetPoint("TOPLEFT", 14, -top)
        self.head:SetPoint("TOPRIGHT", -22, -top)
        self.hdiv:ClearAllPoints()
        self.hdiv:SetPoint("TOPLEFT", 14, -(top + 48))
        self.hdiv:SetPoint("TOPRIGHT", -14, -(top + 48))
        self.players:ClearAllPoints()
        self.players:SetPoint("TOPLEFT", 14, -(top + 54))
        self.players:SetPoint("TOPRIGHT", -14, -(top + 54))
        self.players:Fit(h - TOOL - top - 54 - 44)
        self.buffers:ClearAllPoints()
        self.buffers:SetPoint("TOPLEFT", 14, -top)
        self.buffers:SetPoint("TOPRIGHT", -14, -top)
        self.buffers:Fit(h - TOOL - top - 44)
        self.right.explain:SetWidth(UI.CW - LW - GAP - 40)
        self.right.banner.text:SetWidth(UI.CW - LW - GAP - 28 - 44)
    end

    -- Measure what's on the toolbar; slim the run picker, then the post button, only when it wouldn't fit.
    function v:FitToolbar()
        local function width(ddw, label)
            self.post:SetLabel(label)
            local w = ddw + 8 + self.seg:GetWidth()
            if self.bossDD:IsShown() then w = w + 8 + self.bossDD:GetWidth() end
            w = w + 16 + self.post:GetWidth()
            if self.action:IsShown() then w = w + 8 + self.action:GetWidth() end
            if self.del:IsShown() then w = w + 8 + self.del:GetWidth() end
            return w
        end
        self.del:ClearAllPoints()
        self.del:SetPoint("RIGHT", self.action:IsShown() and self.action or self.post, "LEFT", -8, 0)
        local ddw, label = 262, "Post uptime"
        if width(ddw, label) > UI.CW then ddw = 228 end
        if width(ddw, label) > UI.CW then label = "" end
        width(ddw, label)
        self.runDD:SetWidth(ddw)
        self.runDD.label:SetWidth(ddw - 40)
    end

    -----------------------------------------------------------------------
    -- Refresh
    -----------------------------------------------------------------------
    local function RunOptions()
        local opts = {}
        local curRun = U.Current()
        if curRun then
            local tag = U.IsRecording() and "Now" or "Paused"
            opts[#opts + 1] = { key = "cur", text = tag .. "  ·  " .. U.RunTitle(curRun) .. "  ·  " .. Short(curRun.secs.all) }
        end
        for i, r in ipairs(U.History()) do
            opts[#opts + 1] = { key = i, text = U.RunTitle(r) .. "  ·  " .. When(r.started) .. "  ·  " .. Short(r.secs.all) }
        end
        return opts
    end

    function v:Refresh()
        local curRun = U.Current()
        local hist = U.History()
        -- keep the selection valid: the live run when there is one, else the newest
        if v.sel == "cur" and not curRun then v.sel = nil end
        if type(v.sel) == "number" and not hist[v.sel] then v.sel = nil end
        if v.sel == nil then
            -- the live run, unless it's a near-empty paused one (you just ended a run and walked out): then the last run
            local liveWorth = curRun and (U.IsRecording() or (curRun.secs.all or 0) >= 60)
            v.sel = (liveWorth and "cur") or (hist[1] and 1) or (curRun and "cur") or nil
        end
        local run = Run()
        local has = run ~= nil
        self.empty:SetShown(not has)
        self.left:SetShown(has); self.right:SetShown(has)
        self.runDD:SetShown(has); self.seg:SetShown(has); self.post:SetShown(has)
        self.action:SetShown(has and (v.sel == "cur" or not curRun))
        self.del:SetShown(has and v.sel ~= "cur")
        self.action:SetLabel(curRun and "End run" or "Start")
        self.action:SetIcon(curRun and "check" or "bolt")
        if not has then self.bossDD:Hide(); return end
        self.lastRun = run

        self.runDD.options = RunOptions()
        self.runDD:Refresh()
        self.seg:Refresh()
        local seg = ns.db.uptimeSeg
        -- boss picker
        local bopts = { { key = 0, text = "All boss fights" } }
        local tries = {}
        for i, b in ipairs(run.bosses) do
            tries[b.n] = (tries[b.n] or 0) + 1
            local name = b.n
            local total = 0
            for _, x in ipairs(run.bosses) do if x.n == b.n then total = total + 1 end end
            if total > 1 then name = name .. " (" .. tries[b.n] .. ")" end
            local res = b.ok == true and "  ·  kill" or (b.ok == false and "  ·  wipe" or "")
            bopts[#bopts + 1] = { key = i, text = name .. res }
        end
        if v.boss > #run.bosses then v.boss = 0 end
        self.bossDD.options = bopts
        self.bossDD:SetShown(seg == "boss" and #run.bosses > 0)
        self.bossDD:Refresh()

        self:FitToolbar()
        local S = U.Summary(run, seg, (seg == "boss" and v.boss > 0) and v.boss or nil)
        self.summary = S

        -- left: ring and numbers
        local L = self.left
        local live = v.sel == "cur" and U.IsRecording()
        L.state.pulse = live
        if live then
            L.state.text:SetText("RECORDING"); W.SetColor(L.state.text, C.good); L.state.dot:SetVertexColor(C.good[1], C.good[2], C.good[3], 1)
        elseif v.sel == "cur" then
            L.state.text:SetText("PAUSED"); W.SetColor(L.state.text, C.warn); L.state.dot:SetVertexColor(C.warn[1], C.warn[2], C.warn[3], 1)
        else
            L.state.text:SetText(When(run.started):upper()); W.SetColor(L.state.text, C.muted); L.state.dot:SetVertexColor(C.muted[1], C.muted[2], C.muted[3], 1)
        end
        local col = Heat(S.pct)
        L.ring:SetValue(S.pct or 0, W.Mix(col, C.text, 0.15), col)
        L.pct:SetText(Pct(S.pct))
        W.SetColor(L.pct, S.pct and C.text or C.muted)
        L.pctL:SetText("UP")
        local when = S.boss and ("against " .. S.boss.n) or ({ boss = "during boss fights", combat = "during fights", all = "over the whole run" })[seg]
        if S.pct then
            L.say:SetText("Buffs were up " .. Hex(col) .. Pct(S.pct) .. "|r of the time " .. when .. ".")
        else
            L.say:SetText("Nothing measured " .. when .. " yet.")
        end
        local sub = { Mid(S.secs) .. " measured" }
        if S.drops > 0 then
            sub[#sub + 1] = "Buffs fell off " .. Plural(S.drops, "time") .. (S.rebuffs > 0 and (", back after " .. Mid(S.rs / S.rebuffs) .. " on average") or "")
        elseif S.pct then
            sub[#sub + 1] = "Nothing fell off"
        end
        L.saySub:SetText(table.concat(sub, "\n"))
        local vis = U.Visibility()
        local VIS = { unknown = { "Fights: not checked yet", C.muted }, ok = { "Fights: buffs read directly", C.good },
                      mixed = { "Fights: hidden buffs counted until they run out", C.warn }, hidden = { "Fights: hidden buffs counted until they run out", C.warn } }
        L.foot:SetText(VIS[vis][1]); W.SetColor(L.foot, VIS[vis][2]); W.SetColor(L.footIcon, VIS[vis][2])
        L.bhint:SetText(#S.defs > 0 and Plural(#S.defs, "buff") or "")
        local nodata = S.secs < 1 or #S.defs == 0
        self.buffs:SetData(S.defs, seg == "boss" and "No boss fights yet." or (seg == "combat" and "No fights yet." or "Nothing measured yet."))

        -- banner: buffs hidden in combat matters for combat and boss slices
        local R = self.right
        local showBanner = false
        if showBanner ~= R.banner:IsShown() then R.banner:SetShown(showBanner); self:Layout() end
        if showBanner then
            R.banner.text:SetText(vis == "hidden" and "The game hides other players' buffs in combat here, so this only counts your own. Whole run measures everyone."
                or "The game hides some buffs in combat here. Hidden moments are skipped, never counted as missing.")
        end

        local tab = ns.db.uptimeTab
        R.cap:SetText(tab == "buffers" and "Buffers" or "Players")
        R.tab:Refresh()
        R.tab:SetShown(not S.boss)
        if S.boss then tab = "players" end
        self.none:Hide()
        R.key:SetShown(not nodata and tab == "players")
        R.explain:SetShown(not nodata and tab == "buffers")
        if nodata then
            self.head:Hide(); self.hdiv:Hide(); self.players:Hide(); self.buffers:Hide()
            self.none:Show()
            local t = {
                boss = { "No boss fights yet", "Boss pulls show up here as they happen, each one on its own in the list at the top." },
                combat = { "No fights yet", "Numbers appear from the first pull." },
                all = { "Nothing measured yet", "Give it a few seconds." },
            }
            self.none.title:SetText(t[seg][1]); self.none.body:SetText(t[seg][2])
            R.hint:SetText("")
            return
        end
        if tab == "players" then
            self.buffers:Hide()
            self.head:Show(); self.hdiv:Show(); self.players:Show()
            Columns(S.defs)
            for _, t in ipairs(self.head.tiles) do t:Hide(); if t.lab then t.lab:Hide() end end
            for i, dd in ipairs(cols.list) do
                local t = self.head.tiles[i]
                if not t then
                    t = W.IconTile(self.head, 22)
                    t:EnableMouse(true)
                    t:SetScript("OnEnter", function(s) BuffTip(s) end)
                    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    self.head.tiles[i] = t
                end
                t.dd = dd
                t:ClearAllPoints()
                t:SetPoint("BOTTOMLEFT", self.head, "BOTTOMLEFT", cols.x[i] + math.floor((cols.cw - 22) / 2), 18)
                t:SetIcon(dd.icon, dd.never and C.line or W.Mix(C.edge, Heat(dd.pct), 0.5), dd.never)
                t:Show()
                if not t.lab then t.lab = W.Cell(self.head, 9, "M", 60, C.muted, "CENTER") end
                t.lab:ClearAllPoints()
                t.lab:SetPoint("TOP", t, "BOTTOM", 0, -4)
                t.lab:SetWidth(cols.step - 2)
                t.lab:SetText(ShortTitle(dd):upper())
                t.lab:SetShown(cols.step >= 40)
            end
            local rows = {}
            for _, row in ipairs(S.members) do rows[#rows + 1] = row end
            table.sort(rows, function(a, b)
                if v.sortName then return a.name < b.name end
                local pa, pb = a.pct or 2, b.pct or 2
                if math.abs(pa - pb) > 0.0005 then return pa < pb end
                return a.name < b.name
            end)
            self.head.overall.s:SetShown(not v.sortName)
            W.SetColor(self.head.overall.t, v.sortName and C.muted or C.accent)
            self.players:SetData(rows, "Nobody measured yet.")
            local below = 0
            for _, row in ipairs(rows) do if row.pct and row.pct < 0.9 then below = below + 1 end end
            R.hint:SetText(below > 0 and (Plural(below, "player") .. " under 90%") or (#rows > 0 and "Everyone at 90% or more" or ""))
            W.SetColor(R.hint, below > 0 and C.warn or C.good)
        else
            self.head:Hide(); self.hdiv:Hide(); self.players:Hide()
            self.buffers:Show()
            local _, src = U.Visibility()
            local empty = "No buffs cast by group members yet."
            if src == "hidden" and seg ~= "all" then empty = "The game hides who cast a buff in combat here. Switch to Whole run to see the buffers." end
            self.buffers:SetData(S.casters, empty)
            R.hint:SetText(S.top and ("Top: " .. S.top.name) or "")
            W.SetColor(R.hint, C.warn)
        end
    end

    -- live: refresh once a second while recording and on screen
    v:SetScript("OnUpdate", function(self, el)
        self.acc = (self.acc or 0) + el
        if self.acc < 1 then return end
        self.acc = 0
        if self.sel == "cur" and U.IsRecording() then self:Refresh() end
    end)
    U.Listen(function() if v:IsShown() then v:Refresh() end end)

    v:Layout()
    return v
end
