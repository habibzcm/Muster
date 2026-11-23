-- Muster - Settings.
local ADDON_NAME, ns = ...
local W, D, UI = ns.W, ns.Data, ns.UI
local C = W.C

local GAP = 12

function UI.BuildSettings(parent)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v:Hide()
    local scroll = W.Scroll(v)
    scroll:SetAllPoints()
    scroll.viewH = UI.CH
    local body = scroll.body
    local BW = UI.CW - 12
    local CW = math.floor((BW - GAP) / 2)
    local colY = { 0, 0 }
    local placed, fit = {}, {}   -- cards and text widths, re-applied after a resize
    local refreshers = {}

    -- card with rows: rows = { {label, desc, widget}, ... }
    local function Card(col, title, sub, build)
        local c = W.Panel(body, CW, 60, 16)
        c:SetPoint("TOPLEFT", (col - 1) * (CW + GAP), colY[col])
        placed[#placed + 1] = { c = c, col = col, y = colY[col] }
        local t = W.Text(c, 14, "S", title, C.text)
        t:SetPoint("TOPLEFT", 20, -18)
        local s = W.Text(c, 11, "R", sub or "", C.muted)
        s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
        s:SetWidth(CW - 36)
        fit[#fit + 1] = { s, 36 }
        s:SetJustifyH("LEFT")
        local y = -50
        if sub and sub ~= "" then
            local lines = math.max(1, math.ceil((s:GetStringWidth() or 0) / (CW - 40)))
            y = -42 - lines * 15 - 12
        end
        local function Row(label, desc, widget, below)
            local l = W.Text(c, 12, "M", label, C.text2)
            l:SetPoint("TOPLEFT", 18, y)
            if desc then
                local d = W.Text(c, 10, "R", desc, C.muted)
                d:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 0, -3)
                local reserve = below and 36 or (36 + (widget and widget:GetWidth() or 0) + 12)
                d:SetWidth(CW - reserve)
                fit[#fit + 1] = { d, reserve }
                d:SetJustifyH("LEFT")
            end
            if widget then
                widget:ClearAllPoints()
                if below then
                    widget:SetPoint("TOPLEFT", 18, y - (desc and 38 or 22))
                else
                    local rowH = desc and 30 or 16
                    local wh = widget:GetHeight() or 20
                    widget:SetPoint("TOPRIGHT", -18, y - math.floor((rowH - wh) / 2))
                end
                if widget.Refresh then refreshers[#refreshers + 1] = widget end
            end
            y = y - (desc and 40 or 28) - (below and 38 or 0)
            local line = W.Line(c, C.line, 0.6)
            line:SetPoint("TOPLEFT", 20, y + 6)
            line:SetPoint("TOPRIGHT", -20, y + 6)
            y = y - 6
        end
        build(c, Row, function(h) y = y - h end, function() return y end)
        local h = -y + 10
        c:Resize(nil, h)
        colY[col] = colY[col] - h - GAP
        return c
    end

    local function Dur(x) if x % 60 == 0 then return math.floor(x / 60) .. " min" end return math.floor(x) .. " s" end

    -- Casting ---------------------------------------------------------------
    local SP = ns.Spells
    local myClass = ns.Cast and ns.Cast.MyClass() or select(2, UnitClass("player"))
    local myLevel = UnitLevel("player") or 60

    Card(1, "Casting", "Click a name or buff tile to cast your buff on that player. Paused during combat.", function(c, Row)
        Row("Click to cast", "Left-click casts on the player, Shift-click on their party.",
            W.Switch(c, function() return ns.db.castEnabled end, function(x) ns.db.castEnabled = x; ns.Request(); UI.Refresh() end))
        local keyBtn = W.Button(c, { text = "Set key", icon = "bolt", h = 28, w = 120,
            onClick = function(_, button) if button == "RightButton" then UI.ClearNextKey() else UI.CaptureNextKey() end end,
            tip = { "Buff next", "Click to set a key, right-click to clear it. Each press buffs the next player who needs one of your buffs, tanks first. Works with the window closed." } })
        keyBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        function keyBtn:Refresh()
            local k = ns.Cast and ns.Cast.NextKey()
            self:SetLabel(k or "Set key")
        end
        Row("Buff next key", "Each press buffs the next player who needs one of your buffs.", keyBtn)
        Row("Group version for 3 or more", "Buff next casts the party-wide buff when 3+ in a party need it.",
            W.Switch(c, function() return ns.db.preferGroup end, function(x) ns.db.preferGroup = x; ns.Request() end))
    end)

    -- ranks, only for your own class's buffs that have more than one rank
    local rankRows = {}
    for key, info in pairs(SP.byDef) do
        if info.class == myClass and info.single and info.single.ranks and #info.single.ranks > 1 then
            rankRows[#rankRows + 1] = { key = key, single = info.single, title = ns.defByKey[key] and ns.defByKey[key].title or info.single.name }
        end
        if info.class == myClass and info.blessing then
            for _, b in ipairs(SP.BLESSINGS) do
                if #b.single.ranks > 1 then rankRows[#rankRows + 1] = { key = "bless:" .. b.key, single = b.single, title = b.single.name } end
            end
        end
    end
    table.sort(rankRows, function(a, b) return a.title < b.title end)
    if #rankRows == 0 then
        local cname = (ns.Data.classNames[myClass] or "Your class")
        Card(2, "Ranks", "Which rank of each buff you cast.", function(c, Row, Skip, Y)
            local t = W.Text(c, 11, "R", cname .. "s always cast their best rank, so there is nothing to choose here. "
                .. "Priests, Mages, Druids and Paladins can pick a rank for each of their buffs.", C.sec)
            t:SetPoint("TOPLEFT", 18, Y())
            t:SetWidth(CW - 36)
            fit[#fit + 1] = { t, 36 }
            t:SetJustifyH("LEFT")
            if t.SetSpacing then t:SetSpacing(3) end
            Skip(40)
        end)
    else
        Card(2, "Ranks", "Which rank you cast. Highest is best for most players.", function(c, Row)
            Row("Lower rank for low-level players", "Uses the best rank they can receive.",
                W.Switch(c, function() return ns.db.autoRank end, function(x) ns.db.autoRank = x; ns.Request() end))
            for _, r in ipairs(rankRows) do
                local opts = { { key = 0, text = "Highest" } }
                for i, rk in ipairs(r.single.ranks) do
                    if rk[2] <= myLevel then opts[#opts + 1] = { key = i, text = "Rank " .. i .. "  (level " .. rk[2] .. ")" } end
                end
                local key = r.key
                Row(r.title, nil, W.Dropdown(c, 170, opts, function() return ns.db.ranks[key] or 0 end,
                    function(v) ns.db.ranks[key] = (v ~= 0) and v or nil; ns.Request() end, 28))
            end
        end)
    end

    if myClass == "PALADIN" then
        local bopts = {}
        for _, b in ipairs(SP.BLESSINGS) do bopts[#bopts + 1] = { key = b.key, text = "Blessing of " .. b.text } end
        Card(2, "Blessings", "Which blessing each kind of player gets from you. If someone already has it, you give your next one.", function(c, Row)
            for _, role in ipairs(SP.BLESS_ROLES) do
                local rk = role.key
                Row(role.text, nil, W.Dropdown(c, 190, bopts, function() return ns.db.blessPref[rk] or role.default end,
                    function(v) ns.db.blessPref[rk] = v; ns.Request() end, 28))
            end
        end)
    end

    Card(1, "Timers", "When a buff counts as running out.", function(c, Row)
        Row("Class buffs", "Fortitude, Mark, Intellect and the rest.",
            W.Stepper(c, function() return ns.db.expireSecs end, function(x) ns.db.expireSecs = x; ns.Request() end, 30, 900, 30, Dur))
        Row("Consumables", "Flasks, elixirs and food.",
            W.Stepper(c, function() return ns.db.consumableSecs end, function(x) ns.db.consumableSecs = x; ns.Request() end, 60, 1800, 60, Dur))
    end)

    Card(1, "Readiness", "What counts toward the readiness score. Muster updates between pulls and pauses during fights.", function(c, Row)
        Row("Count optional buffs", "Thorns, Trueshot Aura, protection and world buffs.",
            W.Switch(c, function() return ns.db.optionalCount end, function(x) ns.db.optionalCount = x; ns.Request() end))
        Row("Hide buffs nobody can cast", "Leaves out the \"Nobody here can cast\" card on the Check tab.",
            W.Switch(c, function() return ns.db.hideIdle end, function(x) ns.db.hideIdle = x; UI.Refresh() end))
    end)

    Card(1, "Uptime", "How well buffs stay up over a dungeon or raid. See the Uptime tab.", function(c, Row)
        Row("Record in dungeons and raids", "Starts by itself when you go in, and carries on if you come back within 30 minutes.",
            W.Switch(c, function() return ns.db.uptimeAuto end, function(x) ns.db.uptimeAuto = x; if ns.Uptime then ns.Uptime.CheckZone() end end))
        Row("Include consumables", "Flasks, elixirs and food count toward uptime.",
            W.Switch(c, function() return ns.db.uptimeCons end, function(x) ns.db.uptimeCons = x; UI.Refresh() end))
        Row("Runs to keep", "Older runs are removed as new ones finish.",
            W.Stepper(c, function() return ns.db.uptimeKeep end, function(x) ns.db.uptimeKeep = x end, 5, 30, 5, function(x) return tostring(x) end))
        local clear = W.ConfirmButton(c, { text = "Clear", icon = "trash", h = 28, confirmText = "Sure?" }, function()
            if ns.Uptime then ns.Uptime.ClearHistory(); ns.Print("uptime history cleared.") end
        end)
        Row("Clear history", "Removes every finished run. The one being recorded stays.", clear)
    end)

    Card(2, "Posting to chat", "What the Post button in the header sends.", function(c, Row)
        local dd = W.Dropdown(c, 150, { { key = "auto", text = "Raid or party" }, { key = "party", text = "Party" }, { key = "raid", text = "Raid" },
            { key = "say", text = "Say" }, { key = "self", text = "Only me" } }, function() return ns.db.reportTo end,
            function(k) ns.db.reportTo = k end, 30)
        Row("Send to", "Where the Post button sends.", dd)
        Row("Include buffs running out", nil,
            W.Switch(c, function() return ns.db.reportExpiring end, function(x) ns.db.reportExpiring = x end))
        local prev = W.Button(c, { text = "Preview", icon = "eye", h = 28, onClick = function()
            local lines = ns.ReportLines()
            if #lines == 0 then ns.Print("would post: everyone has their buffs.") end
            for _, l in ipairs(lines) do ns.Print("would post: " .. l) end
        end, tip = { "Preview", "Prints what would be posted, only to you." } })
        Row("Try it", "Shows the lines in your own chat.", prev)
    end)

    Card(2, "Status pill", "A small floating badge with the group's state. Click it to open Muster.", function(c, Row)
        Row("Show the pill", nil, W.Switch(c, function() return ns.db.pill end, function(x) ns.db.pill = x; UI.RefreshPill() end))
        local dd = W.Dropdown(c, 170, { { key = "group", text = "In any group" }, { key = "instance", text = "Dungeons and raids" } },
            function() return ns.db.pillWhere end, function(k) ns.db.pillWhere = k; UI.RefreshPill() end, 30)
        Row("When", "Hidden when you're solo either way.", dd)
    end)

    Card(2, "Window", nil, function(c, Row)
        Row("Size", nil, W.Stepper(c, function() return ns.db.scale end, function(x) ns.db.scale = x; UI.ApplyScale() end,
            0.7, 1.5, 0.05, function(x) return math.floor(x * 100 + 0.5) .. "%" end))
        Row("Positions", "Puts the window and the pill back in the middle.",
            W.Button(c, { text = "Reset", icon = "refresh", h = 28, onClick = function() UI.ResetPositions() end }))
    end)

    Card(1, "Commands", nil, function(c, Row, Skip, Y)
        local t = W.Text(c, 11, "R",
            "/muster  open or close\n/muster check, roster, tracking, uptime, settings  open a tab\n/muster add <buff>  track a buff by name or ID\n/muster post  post who needs what\n/muster uptime start | stop | post  record by hand, end a run, post uptime\n/muster pill  show or hide the pill\n/muster reset  move windows back",
            C.sec)
        t:SetPoint("TOPLEFT", 18, Y())
        t:SetWidth(CW - 36)
        fit[#fit + 1] = { t, 36 }
        t:SetJustifyH("LEFT")
        if t.SetSpacing then t:SetSpacing(4) end
        Skip(130)
    end)

    scroll:SetContentHeight(math.max(-colY[1], -colY[2]))

    function v:Layout()
        BW = UI.CW - 12
        CW = math.floor((BW - GAP) / 2)
        for _, p in ipairs(placed) do
            p.c:ClearAllPoints()
            p.c:SetPoint("TOPLEFT", body, "TOPLEFT", (p.col - 1) * (CW + GAP), p.y)
            p.c:Resize(CW, nil)
        end
        for _, f in ipairs(fit) do f[1]:SetWidth(CW - f[2]) end
        scroll.viewH = UI.CH
        scroll:ScrollTo(scroll.offset)
    end

    function v:Refresh()
        for _, w in ipairs(refreshers) do w:Refresh() end
        if self.diag then self.diag:SetText(table.concat(ns.DiagText(), "\n")) end
    end
    return v
end
