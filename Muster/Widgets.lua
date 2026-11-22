-- Muster - widgets: rounded, layered, self-drawn controls (no Blizzard templates).
local ADDON_NAME, ns = ...
local W = {}
ns.W = W

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\media\\"
W.MEDIA = MEDIA

---------------------------------------------------------------------------
-- Palette
---------------------------------------------------------------------------
W.C = {
    -- neutral charcoal; colour is reserved for status and class colours
    bg      = { 0.047, 0.049, 0.054 },  -- window (bottom)
    bgTop   = { 0.074, 0.076, 0.083 },  -- window (top)
    side    = { 0.050, 0.052, 0.057 },
    col     = { 0.086, 0.088, 0.096 },  -- panel (bottom)
    colTop  = { 0.112, 0.115, 0.125 },  -- panel (top)
    card    = { 0.102, 0.105, 0.114 },
    chip    = { 0.128, 0.131, 0.142 },
    hover   = { 0.165, 0.169, 0.182 },
    input   = { 0.036, 0.038, 0.042 },
    track   = { 0.150, 0.154, 0.166 },
    track2  = { 0.235, 0.240, 0.256 },
    line    = { 0.140, 0.144, 0.156 },
    edge    = { 0.150, 0.154, 0.166 },
    edgeTop = { 0.255, 0.260, 0.278 },
    pop     = { 0.096, 0.099, 0.108 },
    popEdge = { 0.230, 0.235, 0.252 },
    text    = { 0.955, 0.955, 0.965 },
    text2   = { 0.815, 0.820, 0.840 },
    sec     = { 0.600, 0.608, 0.635 },
    muted   = { 0.420, 0.428, 0.455 },
    accent  = { 0.900, 0.905, 0.925 },  -- selection and focus: soft white
    accent2 = { 0.560, 0.570, 0.600 },
    primary = { 0.900, 0.905, 0.925 },
    ink     = { 0.060, 0.062, 0.068 },  -- text on light buttons
    green   = { 0.340, 0.850, 0.560 },
    good    = { 0.340, 0.850, 0.560 },
    warn    = { 1.000, 0.735, 0.300 },
    bad     = { 1.000, 0.400, 0.440 },
    stale   = { 0.620, 0.760, 0.560 },
    yellow  = { 1.000, 0.735, 0.300 },
    orange  = { 0.960, 0.560, 0.300 },
    red     = { 1.000, 0.400, 0.440 },
    blue    = { 0.490, 0.640, 0.960 },
}
local C = W.C

function W.Hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
local Hex = W.Hex

function W.Mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

---------------------------------------------------------------------------
-- Fonts (Inter + Tabler icon font, with fallback to the game font)
---------------------------------------------------------------------------
local FONT_FILES = { R = "Inter-Regular.ttf", M = "Inter-Medium.ttf", S = "Inter-SemiBold.ttf" }
local fontCache, iconCache = {}, {}
local fallback = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function SetFontSafe(obj, file, size)
    local custom = not (ns.opt and ns.opt.plainFont)
    if custom then
        obj:SetFont(file, size, "")
        if obj:GetFont() then return true end
    end
    obj:SetFont(fallback, size, "")
    return false
end

function W.Font(size, weight)
    weight = weight or "R"
    local key = weight .. size
    local obj = fontCache[key]
    if not obj then
        obj = CreateFont("MusterFont" .. key)
        SetFontSafe(obj, MEDIA .. FONT_FILES[weight], size)
        obj:SetTextColor(C.text[1], C.text[2], C.text[3])
        fontCache[key] = obj
    end
    return obj
end

W.ICON = {
    paw = 61433, clock = 60016, search = 60188, history = 60394, settings = 60192, x = 60245,
    pin = 60136, plus = 60171, check = 59998, refresh = 60179, bell = 59957, crown = 60690,
    sparkles = 63191, skull = 62098, target = 62746, eye = 60058, chevron = 60001, trash = 60225,
    pencil = 60164, users = 60402, bolt = 59960, volume = 60241, info = 60101, hourglass = 61331,
}

local function U8(cp)
    if cp < 0x80 then return string.char(cp) end
    if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
    return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

W.iconsOK = true
local function IconFont(size)
    local obj = iconCache[size]
    if not obj then
        obj = CreateFont("MusterIcon" .. size)
        obj:SetFont(MEDIA .. "icons.ttf", size, "")
        if not obj:GetFont() then
            W.iconsOK = false
            obj:SetFont(fallback, size, "")
        end
        iconCache[size] = obj
    end
    return obj
end

-- Fontstring helper. weight: "R" | "M" | "S"
function W.Text(parent, size, weight, text, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(W.Font(size or 12, weight or "R"))
    fs:SetJustifyH(justify or "LEFT")
    local c = color or C.text
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetText(text or "")
    return fs
end

-- Single-line truncating text of fixed width.
function W.Cell(parent, size, weight, width, color, justify)
    local fs = W.Text(parent, size, weight, "", color, justify)
    fs:SetWidth(width)
    fs:SetWordWrap(false)
    return fs
end

function W.Icon(parent, name, size, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(IconFont(size or 16))
    local c = color or C.sec
    fs:SetTextColor(c[1], c[2], c[3])
    function fs:SetIcon(n)
        local cp = W.ICON[n]
        if W.iconsOK and cp then self:SetText(U8(cp)) else self:SetText("") end
    end
    fs:SetIcon(name)
    return fs
end

function W.SetColor(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

---------------------------------------------------------------------------
-- Shapes
---------------------------------------------------------------------------
function W.Rect(frame, c, layer, a)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    return t
end

-- 9-slice rounded rectangle from media\round.tga. Returns a handle with :SetColor(c, a), :SetShown().
function W.Round(frame, c, r, layer, inset, sublevel, texName)
    r = r or 6
    inset = inset or 0
    local tex = {}
    local function piece(l, rgt, t, b)
        local x = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
        x:SetTexture(MEDIA .. (texName or "round"))
        x:SetTexCoord(l, rgt, t, b)
        tex[#tex + 1] = x
        return x
    end
    local i = inset
    local tl = piece(0, 0.25, 0, 0.25); tl:SetPoint("TOPLEFT", i, -i); tl:SetSize(r, r)
    local tr = piece(0.75, 1, 0, 0.25); tr:SetPoint("TOPRIGHT", -i, -i); tr:SetSize(r, r)
    local bl = piece(0, 0.25, 0.75, 1); bl:SetPoint("BOTTOMLEFT", i, i); bl:SetSize(r, r)
    local br = piece(0.75, 1, 0.75, 1); br:SetPoint("BOTTOMRIGHT", -i, i); br:SetSize(r, r)
    local t = piece(0.25, 0.75, 0, 0.25); t:SetPoint("TOPLEFT", i + r, -i); t:SetPoint("TOPRIGHT", -i - r, -i); t:SetHeight(r)
    local b = piece(0.25, 0.75, 0.75, 1); b:SetPoint("BOTTOMLEFT", i + r, i); b:SetPoint("BOTTOMRIGHT", -i - r, i); b:SetHeight(r)
    local lft = piece(0, 0.25, 0.25, 0.75); lft:SetPoint("TOPLEFT", i, -i - r); lft:SetPoint("BOTTOMLEFT", i, i + r); lft:SetWidth(r)
    local rgt = piece(0.75, 1, 0.25, 0.75); rgt:SetPoint("TOPRIGHT", -i, -i - r); rgt:SetPoint("BOTTOMRIGHT", -i, i + r); rgt:SetWidth(r)
    local ctr = piece(0.25, 0.75, 0.25, 0.75); ctr:SetPoint("TOPLEFT", i + r, -i - r); ctr:SetPoint("BOTTOMRIGHT", -i - r, i + r)
    local h = { tex = tex, r = r }
    local ROWS = { "T", "T", "B", "B", "T", "B", "M", "M", "M" }
    -- Vertical gradient across the whole rounded shape. height: the frame's height.
    function h:SetVGradient(top, bot, height, aT, aB)
        aT, aB = aT or 1, aB or 1
        local f = math.min(0.5, self.r / math.max(1, height or 40))
        local c1, a1 = W.Mix(top, bot, f), aT + (aB - aT) * f
        local c2, a2 = W.Mix(top, bot, 1 - f), aT + (aB - aT) * (1 - f)
        for i, x in ipairs(self.tex) do
            local row = ROWS[i]
            local ct, at, cb, ab
            if row == "T" then ct, at, cb, ab = top, aT, c1, a1
            elseif row == "M" then ct, at, cb, ab = c1, a1, c2, a2
            else ct, at, cb, ab = c2, a2, bot, aB end
            if not W.TexGradient(x, ct, at, cb, ab) then
                local m = W.Mix(ct, cb, 0.5)
                x:SetVertexColor(m[1], m[2], m[3], (at + ab) / 2)
            end
        end
    end
    function h:SetColor(col, a)
        for _, x in ipairs(self.tex) do x:SetVertexColor(col[1], col[2], col[3], a or col[4] or 1) end
    end
    function h:SetShown(v) for _, x in ipairs(self.tex) do x:SetShown(v) end end
    h:SetColor(c or C.chip)
    return h
end

function W.Dot(parent, size, c)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(MEDIA .. "circle")
    t:SetSize(size or 7, size or 7)
    c = c or C.muted
    t:SetVertexColor(c[1], c[2], c[3], 1)
    return t
end

function W.Line(parent, c, a)
    local t = parent:CreateTexture(nil, "ARTWORK")
    c = c or C.line
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    t:SetHeight(1)
    return t
end

function W.Tip(frame, title, body)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if body then GameTooltip:AddLine(body, 0.75, 0.77, 0.8, true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local STYLES = {
    default = { bg = C.chip, hover = C.hover, text = C.text2 },
    primary = { bg = { 0.88, 0.885, 0.90 }, hover = { 0.96, 0.96, 0.97 }, text = C.ink,
                grad = { { 0.975, 0.975, 0.985 }, { 0.780, 0.785, 0.805 } } },
    ghost   = { bg = C.chip, bgA = 0, hover = C.chip, text = C.sec },
    danger  = { bg = { 0.250, 0.100, 0.110 }, hover = { 0.330, 0.130, 0.140 }, text = C.red },
    accent  = { bg = W.Mix(C.chip, C.accent, 0.14), hover = W.Mix(C.chip, C.accent, 0.22), text = C.text },
}
W.STYLES = STYLES

-- opts: text, icon, w, h, style, onClick, tip, iconSize, size
function W.Button(parent, opts)
    local b = CreateFrame("Button", nil, parent)
    local h = opts.h or 28
    b:SetHeight(h)
    b.style = STYLES[opts.style or "default"]
    b.bg = W.Round(b, b.style.bg, math.min(8, math.floor(h / 2)))
    function b:Paint(hover)
        local st = self.style
        if st.grad then
            local t, bt = st.grad[1], st.grad[2]
            if hover then t, bt = W.Mix(t, { 1, 1, 1 }, 0.12), W.Mix(bt, { 1, 1, 1 }, 0.12) end
            self.bg:SetVGradient(t, bt, self:GetHeight() or h)
        else
            self.bg:SetColor(hover and st.hover or st.bg, hover and 1 or st.bgA)
        end
    end
    b:Paint()
    b.icon = W.Icon(b, opts.icon, opts.iconSize or 14, b.style.text)
    b.label = W.Text(b, opts.size or 12, "M", opts.text or "", b.style.text, "CENTER")
    b.fixedW = opts.w

    function b:Layout()
        local hasIcon = self.icon:GetText() ~= nil and self.icon:GetText() ~= ""
        local hasText = self.label:GetText() ~= nil and self.label:GetText() ~= ""
        local iw = hasIcon and self.icon:GetStringWidth() or 0
        local lw = hasText and self.label:GetStringWidth() or 0
        local gap = (hasIcon and hasText) and 6 or 0
        local total = iw + gap + lw
        local w = self.fixedW or math.floor(total + 24 + 0.5)
        self:SetWidth(w)
        local x = (w - total) / 2
        self.icon:ClearAllPoints()
        self.icon:SetPoint("LEFT", x, 0)
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT", x + iw + gap, 0)
    end
    function b:SetLabel(t) self.label:SetText(t or ""); self:Layout() end
    function b:SetIcon(n) self.icon:SetIcon(n); self:Layout() end
    function b:SetStyle(name)
        self.style = STYLES[name] or STYLES.default
        self:Paint()
        W.SetColor(self.icon, self.style.text)
        W.SetColor(self.label, self.style.text)
    end
    function b:SetDisabled(d)
        self.disabled = d
        self:SetAlpha(d and 0.4 or 1)
    end
    b:SetScript("OnEnter", function(self)
        if not self.disabled then self:Paint(true) end
    end)
    b:SetScript("OnLeave", function(self) self:Paint(false); if not self.disabled then self:SetAlpha(1) end end)
    -- a small press: dims while the mouse is held down
    b:SetScript("OnMouseDown", function(self) if not self.disabled then self:SetAlpha(0.78) end end)
    b:SetScript("OnMouseUp", function(self) if not self.disabled then self:SetAlpha(1) end end)
    b:SetScript("OnClick", function(self, ...)
        if self.disabled then return end
        if opts.onClick then opts.onClick(self, ...) end
    end)
    if opts.tip then W.Tip(b, opts.tip[1], opts.tip[2]) end
    b:Layout()
    return b
end

-- Two-step button: first click arms it ("Sure?"), second click confirms.
function W.ConfirmButton(parent, opts, onConfirm)
    local base = { text = opts.text, icon = opts.icon, style = opts.style }
    local b
    opts.onClick = function(self)
        if self.armed then
            self.armed = false
            self:SetStyle(base.style or "default")
            self:SetLabel(base.text)
            onConfirm(self)
        else
            self.armed = true
            self:SetStyle("danger")
            self:SetLabel(opts.confirmText or "Sure?")
            C_Timer.After(3, function()
                if b.armed then
                    b.armed = false
                    b:SetStyle(base.style or "default")
                    b:SetLabel(base.text)
                end
            end)
        end
    end
    b = W.Button(parent, opts)
    return b
end

-- Pill chip (static).
function W.Chip(parent, text, textColor, bgColor)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(22)
    f.bg = W.Round(f, bgColor or C.chip, 6)
    f.text = W.Text(f, 11, "R", text, textColor or C.sec)
    f.text:SetPoint("LEFT", 8, 0)
    function f:SetText(t, c, bgc)
        self.text:SetText(t or "")
        if c then W.SetColor(self.text, c) end
        if bgc then self.bg:SetColor(bgc) end
        self:SetWidth(math.floor(self.text:GetStringWidth() + 16.5))
    end
    f:SetText(text)
    return f
end

-- Toggle chip (filters).
function W.ToggleChip(parent, text, get, set)
    local b = W.Button(parent, { text = text, h = 26, size = 11 })
    function b:Refresh()
        self:SetStyle(get() and "accent" or "default")
    end
    b:SetScript("OnClick", function(self) set(not get()); self:Refresh() end)
    b:Refresh()
    return b
end

-- iOS-style switch.
function W.Switch(parent, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(32, 18)
    b.track = W.Round(b, C.track, 9)
    b.knob = b:CreateTexture(nil, "ARTWORK")
    b.knob:SetTexture(MEDIA .. "circle")
    b.knob:SetSize(14, 14)
    function b:Refresh()
        local on = get() and true or false
        self.track:SetColor(on and C.good or C.track2)
        self.knob:ClearAllPoints()
        self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
        local k = on and { 0.04, 0.10, 0.06 } or C.text2
        self.knob:SetVertexColor(k[1], k[2], k[3], 1)
    end
    b:SetScript("OnClick", function(self) set(not get()); self:Refresh() end)
    b:Refresh()
    return b
end

---------------------------------------------------------------------------
-- Inputs
---------------------------------------------------------------------------
function W.Edit(parent, w, h, placeholder, icon)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, h or 30)
    e:SetAutoFocus(false)
    e:SetFontObject(W.Font(12, "R"))
    e:SetTextColor(C.text[1], C.text[2], C.text[3])
    local pad = icon and 30 or 11
    e:SetTextInsets(pad, 10, 0, 0)
    e:SetMaxLetters(60)
    local r = math.min(8, math.floor((h or 30) / 2))
    e.edge = W.Round(e, C.line, r)
    e.bg = W.Round(e, C.input, r - 1, "BACKGROUND", 1, 1)
    if icon then
        e.icon = W.Icon(e, icon, 14, C.muted)
        e.icon:SetPoint("LEFT", 10, 0)
    end
    e.ph = W.Text(e, 12, "R", placeholder or "", C.muted)
    e.ph:SetPoint("LEFT", pad, 0)
    local function upd()
        local f = e:HasFocus()
        e.ph:SetShown(e:GetText() == "" and not f)
        e.edge:SetColor(f and C.accent or C.line, f and 0.45 or 1)
        if e.icon then W.SetColor(e.icon, f and C.accent or C.muted) end
    end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if self.onEnter then self.onEnter(self) end
    end)
    e:SetScript("OnEditFocusGained", upd)
    e:SetScript("OnEditFocusLost", upd)
    e:SetScript("OnTextChanged", function(self, user)
        upd()
        if self.onChange then self.onChange(self, user) end
    end)
    function e:SetPlaceholder(t) self.ph:SetText(t or "") end
    upd()
    return e
end

-- Caption above an input.
function W.Field(parent, caption, w, placeholder)
    local e = W.Edit(parent, w, 28, placeholder)
    e.caption = W.Text(parent, 11, "R", caption, C.muted)
    e.caption:SetPoint("BOTTOMLEFT", e, "TOPLEFT", 2, 5)
    return e
end

function W.Stepper(parent, get, set, minV, maxV, step, fmt)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(110, 24)
    local value = W.Text(f, 12, "M", "", C.text, "CENTER")
    local function upd() value:SetText(fmt(get())) end
    local function change(d)
        local v = math.floor((get() + d) * 100 + 0.5) / 100
        set(math.max(minV, math.min(maxV, v)))
        upd()
    end
    local plus = W.Button(f, { text = "+", w = 24, h = 24, style = "default" , onClick = function() change(step) end })
    plus:SetPoint("RIGHT", 0, 0)
    value:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    value:SetWidth(54)
    local minus = W.Button(f, { text = "-", w = 24, h = 24, style = "default", onClick = function() change(-step) end })
    minus:SetPoint("RIGHT", value, "LEFT", -4, 0)
    f.Refresh = upd
    upd()
    return f
end

---------------------------------------------------------------------------
-- Virtual list (give it an explicit height)
---------------------------------------------------------------------------
function W.List(parent, height, rowH, makeRow, fillRow, gap)
    local L = CreateFrame("Frame", nil, parent)
    L:SetHeight(height)
    gap = gap or 0
    L.rowH, L.rows, L.data, L.offset = rowH, {}, {}, 0
    L.visible = math.max(1, math.floor((height + gap) / (rowH + gap)))
    L:EnableMouseWheel(true)

    L.thumb = L:CreateTexture(nil, "OVERLAY")
    L.thumb:SetColorTexture(C.track2[1], C.track2[2], C.track2[3], 1)
    L.thumb:SetWidth(4)

    -- the scroll bar: click anywhere on it to jump, drag to scroll
    L.track = CreateFrame("Frame", nil, L)
    L.track:SetWidth(12)
    L.track:SetPoint("TOPRIGHT", 0, 0)
    L.track:SetPoint("BOTTOMRIGHT", 0, 0)
    L.track:EnableMouse(true)
    L.track:SetFrameLevel((L:GetFrameLevel() or 0) + 5)
    local function SetFromCursor()
        local n = #L.data
        local maxOff = math.max(0, n - L.visible)
        if maxOff == 0 then return end
        local _, cy = GetCursorPosition()
        local top, h = L:GetTop(), L:GetHeight()
        if not (cy and top and h) then return end
        cy = cy / L:GetEffectiveScale()
        local th = L.thumbH or 24
        local frac = (top - cy - th / 2) / math.max(1, h - th)
        frac = math.max(0, math.min(1, frac))
        local off = math.floor(frac * maxOff + 0.5)
        if off ~= L.offset then L.offset = off; L:Refresh() end
    end
    L.track:SetScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" then self.drag = true; SetFromCursor() end
    end)
    L.track:SetScript("OnMouseUp", function(self) self.drag = false end)
    L.track:SetScript("OnHide", function(self) self.drag = false end)
    L.track:SetScript("OnUpdate", function(self) if self.drag then SetFromCursor() end end)

    L.empty = W.Text(L, 12, "R", "", C.muted, "CENTER")
    L.empty:SetPoint("CENTER")
    L.empty:SetWidth(320)

    for i = 1, L.visible do
        local r = makeRow(L, i)
        r:SetHeight(rowH)
        local y = -(i - 1) * (rowH + gap)
        r:SetPoint("TOPLEFT", 0, y)
        r:SetPoint("TOPRIGHT", -8, y)
        L.rows[i] = r
    end

    -- Shrink or grow the visible area (up to the rows built at creation).
    function L:Fit(h)
        self:SetHeight(h)
        self.visible = math.max(1, math.min(#self.rows, math.floor((h + gap) / (rowH + gap))))
        self:Refresh()
    end

    function L:SetData(data, emptyText)
        self.data = data or {}
        self.empty:SetText(emptyText or "")
        self:Refresh()
    end

    function L:Refresh()
        local n = #self.data
        local maxOff = math.max(0, n - self.visible)
        if self.offset > maxOff then self.offset = maxOff end
        for i, r in ipairs(self.rows) do
            local idx = i + self.offset
            local item = (i <= self.visible) and self.data[idx] or nil
            if item then r:Show(); fillRow(r, item, idx) else r:Hide() end
        end
        self.empty:SetShown(n == 0)
        if maxOff > 0 then
            local h = self:GetHeight()
            local th = math.max(24, h * self.visible / n)
            self.thumb:SetHeight(th)
            self.thumbH = th
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", 0, -((h - th) * self.offset / maxOff))
            self.thumb:Show()
        else
            self.thumb:Hide()
        end
    end

    L:SetScript("OnMouseWheel", function(self, delta)
        self.offset = math.max(0, self.offset - delta)
        self:Refresh()
    end)
    L.track:EnableMouseWheel(true)
    L.track:SetScript("OnMouseWheel", function(_, delta)
        L.offset = math.max(0, L.offset - delta)
        L:Refresh()
    end)
    return L
end

---------------------------------------------------------------------------
-- Popover: a small floating panel anchored to a button.
---------------------------------------------------------------------------
-- Close on Escape without touching Blizzard's UISpecialFrames list (writing to it taints the UI).
function W.EscClose(f)
    -- Keys must keep reaching the game while a window is open. The game forbids changing the key-passing
    -- setting during combat (it logs a blocked action), so it is set once, out of combat, and left alone.
    local function Pass(v)
        if not (InCombatLockdown and InCombatLockdown()) then
            pcall(f.SetPropagateKeyboardInput, f, v)
        end
    end
    f:EnableKeyboard(true)
    Pass(true)
    f:HookScript("OnShow", function() Pass(true) end)
    f:SetScript("OnKeyDown", function(self, key)
        if key ~= "ESCAPE" then return end
        if self.onEscape and self.onEscape() then
            -- something on top was closed instead; keep the window and swallow the key
            if not (InCombatLockdown and InCombatLockdown()) then
                Pass(false)
                C_Timer.After(0, function() Pass(true) end)
            end
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            self:Hide()                       -- in combat: just close; the Esc menu may open too
        else
            Pass(false)                       -- swallow this Esc so the game menu stays shut
            self:Hide()
            C_Timer.After(0, function() Pass(true) end)
        end
    end)
end

local popovers = {}
function W.Popover(name, w, h)
    local p = CreateFrame("Frame", name, UIParent)
    p:SetSize(w, h)
    p:SetFrameStrata("DIALOG")
    p:SetToplevel(true)
    p:EnableMouse(true)
    p:SetClampedToScreen(true)
    W.Round(p, C.popEdge, 8)
    W.Round(p, C.pop, 7, "BACKGROUND", 1, 1)
    p:Hide()
    W.EscClose(p)
    table.insert(popovers, p)
    function p:Open(anchor, point, relPoint, x, y)
        for _, o in ipairs(popovers) do if o ~= self then o:Hide() end end
        self:SetScale((ns.opt and (ns.opt.scale or ns.opt.windowScale)) or 1)
        self:ClearAllPoints()
        self:SetPoint(point or "BOTTOMLEFT", anchor, relPoint or "TOPLEFT", x or 0, y or 6)
        self:Show()
        if self.onOpen then self.onOpen(self) end
    end
    return p
end

function W.HidePopovers()
    for _, o in ipairs(popovers) do o:Hide() end
end


---------------------------------------------------------------------------
-- Depth: gradients, sheens, cards and bars
---------------------------------------------------------------------------
-- Vertical or horizontal gradient on a texture, across the client's two SetGradient signatures.
function W.Gradient(tex, orientation, c1, a1, c2, a2)
    a1, a2 = a1 or 1, a2 or 1
    tex:SetColorTexture(1, 1, 1, 1)
    local ok = false
    if CreateColor then
        ok = pcall(tex.SetGradient, tex, orientation, CreateColor(c1[1], c1[2], c1[3], a1), CreateColor(c2[1], c2[2], c2[3], a2))
    end
    if not ok and tex.SetGradientAlpha then
        ok = pcall(tex.SetGradientAlpha, tex, orientation, c1[1], c1[2], c1[3], a1, c2[1], c2[2], c2[3], a2)
    end
    if not ok then
        -- no gradient support: a flat fill where both ends match, otherwise nothing, never a white block
        tex:SetColorTexture(c1[1], c1[2], c1[3], (a1 == a2) and a1 or 0)
    end
end

-- A raised, rounded card: an edge, a body and a soft sheen along the top. Returns the frame.
function W.Card(parent, w, h, radius)
    local f = CreateFrame("Frame", nil, parent)
    if w then f:SetSize(w, h) end
    radius = radius or 10
    f.edge = W.Round(f, C.edge, radius)
    f.body = W.Round(f, C.col, radius - 1, "BACKGROUND", 1, 1)
    function f:SetAccent(c, a)
        self.edge:SetColor(c or C.edge, a)
    end
    return f
end

-- Progress bar with a rounded track, a gradient fill and eased movement.
function W.Bar(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.track = W.Round(f, C.track, math.floor(h / 2))
    f.fillFrame = CreateFrame("Frame", nil, f)
    f.fillFrame:SetPoint("TOPLEFT", 0, 0)
    f.fillFrame:SetPoint("BOTTOMLEFT", 0, 0)
    f.fill = W.Round(f.fillFrame, C.accent, math.floor(h / 2), "ARTWORK")
    f.shine = f.fillFrame:CreateTexture(nil, "OVERLAY")
    f.shine:SetPoint("TOPLEFT", 3, -1)
    f.shine:SetPoint("TOPRIGHT", -3, -1)
    f.shine:SetHeight(math.max(2, math.floor(h / 2)))
    W.Gradient(f.shine, "VERTICAL", { 1, 1, 1 }, 0.28, { 1, 1, 1 }, 0)
    f.value, f.shown, f.w = 0, 0, w
    local minW = h
    local function Apply(v)
        local px = math.max(minW, math.floor(f.w * v + 0.5))
        f.fillFrame:SetWidth(px)
        f.fillFrame:SetShown(v > 0)
    end
    function f:SetValue(v, color, instant)
        self.value = math.max(0, math.min(1, v or 0))
        if color then self.fill:SetColor(color) end
        if instant then self.shown = self.value; Apply(self.shown) end
    end
    f:SetScript("OnUpdate", function(self)
        if self.shown == self.value then return end
        local d = self.value - self.shown
        if math.abs(d) < 0.004 then self.shown = self.value else self.shown = self.shown + d * 0.25 end
        Apply(self.shown)
    end)
    Apply(0)
    return f
end


---------------------------------------------------------------------------
-- Layout helpers
---------------------------------------------------------------------------
-- Soft drop shadow around a frame.
function W.Shadow(frame, r, spread, alpha)
    spread = spread or 10
    local h = W.Round(frame, { 0, 0, 0 }, spread, "BACKGROUND", -spread, -8, "shadow")
    h:SetColor({ 0, 0, 0 }, alpha or 0.6)
    return h
end

-- Frame pool: Acquire() reuses frames, ReleaseAll() hides them all.
function W.Pool(make)
    local P = { all = {}, used = 0 }
    function P:Acquire()
        self.used = self.used + 1
        local f = self.all[self.used]
        if not f then f = make(); self.all[self.used] = f end
        f:Show()
        return f
    end
    function P:ReleaseAll()
        for _, f in ipairs(self.all) do f:Hide(); f:ClearAllPoints() end
        self.used = 0
    end
    return P
end

-- Scroll area for variable-height content. Put children on .body, then call :SetContentHeight(h).
function W.Scroll(parent)
    local clip = CreateFrame("Frame", nil, parent)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    clip:EnableMouseWheel(true)
    local body = CreateFrame("Frame", nil, clip)
    body:SetPoint("TOPLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", -12, 0)
    body:SetHeight(10)
    clip.body, clip.offset, clip.contentH = body, 0, 0
    local thumb = CreateFrame("Frame", nil, clip)
    thumb:SetWidth(6)
    thumb:SetFrameLevel((clip:GetFrameLevel() or 1) + 30)
    thumb.bg = W.Round(thumb, C.track2, 3)
    thumb:EnableMouse(true)
    thumb:Hide()
    thumb:SetScript("OnEnter", function(self) self.bg:SetColor(C.sec) end)
    thumb:SetScript("OnLeave", function(self) if not self.drag then self.bg:SetColor(C.track2) end end)
    thumb:SetScript("OnMouseDown", function(self)
        local _, y = GetCursorPosition()
        self.drag = { y = y, off = clip.offset }
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self.drag = nil
        if not self:IsMouseOver() then self.bg:SetColor(C.track2) end
    end)
    thumb:SetScript("OnUpdate", function(self)
        local d = self.drag
        if not d then return end
        local _, y = GetCursorPosition()
        local scale = clip:GetEffectiveScale() or 1
        local viewH = clip:GetHeight() or 1
        local th = self:GetHeight() or 28
        local room = math.max(1, viewH - th)
        local maxOff = math.max(0, clip.contentH - viewH)
        clip:ScrollTo(d.off + (d.y - y) / scale * maxOff / room)
    end)
    local function View()
        local h = clip:GetHeight() or 0
        if h < 40 then h = clip.viewH or 400 end
        return h
    end
    function clip:ScrollTo(v)
        local viewH = View()
        local maxOff = math.max(0, self.contentH - viewH)
        v = math.max(0, math.min(maxOff, v or 0))
        self.offset = v
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT", 0, v)
        body:SetPoint("TOPRIGHT", -12, v)
        if maxOff > 0 then
            local th = math.max(28, viewH * viewH / self.contentH)
            thumb:SetHeight(th)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", -1, -((viewH - th) * (v / maxOff)))
            thumb:Show()
        else
            thumb:Hide()
        end
    end
    function clip:SetContentHeight(h)
        self.contentH = h
        body:SetHeight(math.max(1, h))
        self:ScrollTo(self.offset)
    end
    clip:SetScript("OnMouseWheel", function(self, d) self:ScrollTo(self.offset - d * 56) end)
    clip:SetScript("OnSizeChanged", function(self) self:ScrollTo(self.offset) end)
    return clip
end

-- Segmented control: options = { {key=, text=}, ... }
function W.Segment(parent, options, get, set, h, size)
    h = h or 28
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(h)
    f.bg = W.Round(f, C.input, math.floor(h / 2) > 8 and 8 or math.floor(h / 2))
    f.buttons = {}
    local x = 3
    for _, o in ipairs(options) do
        local b = CreateFrame("Button", nil, f)
        b:SetHeight(h - 6)
        b.sel = W.Round(b, C.hover, 6)
        b.label = W.Text(b, size or 11, "M", o.text, C.sec, "CENTER")
        b.label:SetPoint("CENTER", 0, 0)
        local w = math.floor(b.label:GetStringWidth() + 22.5)
        if o.w then w = o.w end
        b:SetWidth(w)
        b:SetPoint("LEFT", x, 0)
        x = x + w + 2
        b.key = o.key
        b:SetScript("OnClick", function() set(o.key); f:Refresh() end)
        b:SetScript("OnEnter", function(self) if get() ~= self.key then W.SetColor(self.label, C.text) end end)
        b:SetScript("OnLeave", function(self) if get() ~= self.key then W.SetColor(self.label, C.sec) end end)
        if o.tip then W.Tip(b, o.text, o.tip) end
        f.buttons[#f.buttons + 1] = b
    end
    f:SetWidth(x + 1)
    function f:Refresh()
        local v = get()
        for _, b in ipairs(self.buttons) do
            local on = b.key == v
            b.sel:SetShown(on)
            b.sel:SetColor(on and W.Mix(C.hover, C.accent, 0.12) or C.hover)
            W.SetColor(b.label, on and C.text or C.sec)
        end
    end
    f:Refresh()
    return f
end

-- Small uppercase section label with an optional count bubble.
function W.Heading(parent, text, size)
    local fs = W.Text(parent, size or 10, "S", (text or ""):upper(), C.muted)
    if fs.SetSpacing then fs:SetSpacing(0) end
    return fs
end

-- Rounds a texture's corners where the client supports masks.
function W.RoundMask(frame, tex)
    if not frame.CreateMaskTexture then return end
    local ok, m = pcall(frame.CreateMaskTexture, frame)
    if not ok or not m then return end
    m:SetTexture(MEDIA .. "mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(tex)
    pcall(tex.AddMaskTexture, tex, m)
end

-- Spell icon in a rounded frame with a thin state ring.
function W.IconTile(parent, size)
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(size, size)
    local r = math.max(4, math.floor(size / 4))
    t.ring = W.Round(t, C.edge, r)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetPoint("TOPLEFT", 2, -2)
    t.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    t.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    W.RoundMask(t, t.icon)
    function t:SetIcon(tex, ring, dim)
        self.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
        self.icon:SetDesaturated(dim and true or false)
        self.icon:SetAlpha(dim and 0.45 or 1)
        self.ring:SetColor(ring or C.edge)
    end
    return t
end


---------------------------------------------------------------------------
-- v0.3 look: gradients, glows, panels, ring, dropdown
---------------------------------------------------------------------------
-- Vertical gradient on a texture that already has an image (top colour, bottom colour).
function W.TexGradient(tex, top, aT, bot, aB)
    if not (tex.SetGradient and CreateColor) then return false end
    tex:SetVertexColor(1, 1, 1, 1)
    local ok = pcall(tex.SetGradient, tex, "VERTICAL",
        CreateColor(bot[1], bot[2], bot[3], aB or 1), CreateColor(top[1], top[2], top[3], aT or 1))
    return ok
end

-- Soft coloured light: a blurred blob behind something.
function W.Glow(parent, c, w, h, a, layer)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.blob = W.Round(f, c, math.floor(math.min(w, h) / 2), layer or "BACKGROUND", 0, -6, "shadow")
    f.blob:SetColor(c, a or 0.25)
    function f:SetGlow(col, alpha) self.blob:SetColor(col, alpha or a or 0.25) end
    return f
end

-- Glassy panel: lighter top edge, gradient body, a hairline of light along the top.
function W.Panel(parent, w, h, r)
    local f = CreateFrame("Frame", nil, parent)
    r = r or 14
    f.r = r
    f.edge = W.Round(f, C.edge, r)
    f.body = W.Round(f, C.col, r - 1, "BACKGROUND", 1, 1)
    f.hl = f:CreateTexture(nil, "BORDER")
    f.hl:SetHeight(1)
    f.hl:SetPoint("TOPLEFT", r, -1)
    f.hl:SetPoint("TOPRIGHT", -r, -1)
    f.hl:SetColorTexture(1, 1, 1, 0.07)
    f.top, f.bot, f.eTop, f.eBot = C.colTop, C.col, C.edgeTop, C.edge
    function f:Paint()
        local hh = self:GetHeight() or 60
        if hh < 2 then hh = 60 end
        self.edge:SetVGradient(self.eTop, self.eBot, hh)
        self.body:SetVGradient(self.top, self.bot, hh - 2)
    end
    function f:SetTint(c, t, edgeC)
        self.top = c and W.Mix(C.colTop, c, t or 0.15) or C.colTop
        self.bot = c and W.Mix(C.col, c, (t or 0.15) * 0.6) or C.col
        self.eTop = edgeC and W.Mix(C.edgeTop, edgeC, 0.6) or C.edgeTop
        self.eBot = edgeC and W.Mix(C.edge, edgeC, 0.45) or C.edge
        self:Paint()
    end
    function f:Resize(width, height)
        if width then self:SetWidth(width) end
        if height then self:SetHeight(height) end
        self:Paint()
    end
    f:SetSize(w or 100, h or 60)
    f:Paint()
    f:SetScript("OnSizeChanged", function(self) self:Paint() end)
    return f
end

-- Progress ring made of dots. :SetValue(0..1, colourFrom, colourTo)
function W.Ring(parent, size, count, dot)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    count, dot = count or 48, dot or 6
    f.dots = {}
    local rad = size / 2 - dot
    for i = 1, count do
        local a = (i - 1) / count * math.pi * 2
        local d = f:CreateTexture(nil, "ARTWORK")
        d:SetTexture(MEDIA .. "circle")
        d:SetSize(dot, dot)
        d:SetPoint("CENTER", f, "CENTER", math.sin(a) * rad, math.cos(a) * rad)
        d:SetVertexColor(C.track[1], C.track[2], C.track[3], 1)
        f.dots[i] = d
    end
    f.head = W.Glow(f, C.accent, dot * 5, dot * 5, 0.5, "ARTWORK")
    f.value, f.shown = 0, 0
    f.cA, f.cB = C.accent, C.accent2
    local function Paint(v)
        local lit = math.floor(v * count + 0.5)
        for i, d in ipairs(f.dots) do
            if i <= lit then
                local c = W.Mix(f.cA, f.cB, (i - 1) / math.max(1, count - 1))
                d:SetVertexColor(c[1], c[2], c[3], 1)
                d:SetSize(dot, dot)
            else
                d:SetVertexColor(C.track[1], C.track[2], C.track[3], 1)
                d:SetSize(dot - 1, dot - 1)
            end
        end
        if lit > 0 then
            local last = f.dots[lit]
            f.head:ClearAllPoints()
            f.head:SetPoint("CENTER", last, "CENTER", 0, 0)
            f.head:SetGlow(f.cB, 0.55)
            f.head:Show()
        else
            f.head:Hide()
        end
    end
    function f:SetValue(v, a, b)
        self.value = math.max(0, math.min(1, v or 0))
        self.cA, self.cB = a or self.cA, b or self.cB
        Paint(self.shown)
    end
    f:SetScript("OnUpdate", function(self)
        if math.abs(self.shown - self.value) < 0.002 then
            if self.shown ~= self.value then self.shown = self.value; Paint(self.shown) end
            return
        end
        self.shown = self.shown + (self.value - self.shown) * 0.18
        Paint(self.shown)
    end)
    Paint(0)
    return f
end

-- Dropdown: a button that opens a list. options = { {key=, text=}, ... }
local ddMenu
function W.Dropdown(parent, w, options, get, set, h)
    h = h or 32
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.edge = W.Round(b, C.line, 8)
    b.bg = W.Round(b, C.input, 7, "BACKGROUND", 1, 1)
    b.label = W.Cell(b, 12, "M", w - 40, C.text)
    b.label:SetPoint("LEFT", 12, 0)
    b.arrow = W.Icon(b, "chevron", 13, C.sec)
    b.arrow:SetPoint("RIGHT", -11, 0)
    b.options = options
    function b:Refresh()
        local v = get()
        for _, o in ipairs(self.options) do if o.key == v then self.label:SetText(o.text) end end
    end
    b:SetScript("OnEnter", function(self) self.edge:SetColor(C.track2) end)
    b:SetScript("OnLeave", function(self) self.edge:SetColor(C.line) end)
    b:SetScript("OnClick", function(self)
        if not ddMenu then
            ddMenu = W.Popover("MusterDropdown", 200, 100)
            ddMenu:SetFrameStrata("FULLSCREEN_DIALOG")
            ddMenu.rows = {}
        end
        local M = ddMenu
        if M:IsShown() and M.owner == self then M:Hide(); return end
        M.owner = self
        M:SetWidth(self:GetWidth())
        for _, r in ipairs(M.rows) do r:Hide() end
        for i, o in ipairs(self.options) do
            local r = M.rows[i]
            if not r then
                r = CreateFrame("Button", nil, M)
                r:SetHeight(28)
                r.bg = W.Round(r, C.hover, 6)
                r.t = W.Text(r, 12, "M", "", C.text2)
                r.t:SetPoint("LEFT", 10, 0)
                r.c = W.Icon(r, "check", 13, C.accent)
                r.c:SetPoint("RIGHT", -10, 0)
                r:SetScript("OnEnter", function(x) x.bg:SetShown(true) end)
                r:SetScript("OnLeave", function(x) x.bg:SetShown(x.sel) end)
                M.rows[i] = r
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 30)
            r:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 30)
            r.t:SetText(o.text)
            r.sel = get() == o.key
            r.bg:SetShown(r.sel)
            r.bg:SetColor(r.sel and W.Mix(C.hover, C.accent, 0.10) or C.hover)
            r.c:SetShown(r.sel)
            r:SetScript("OnClick", function() set(o.key); M:Hide(); self:Refresh() end)
            r:Show()
        end
        M:SetHeight(#self.options * 30 + 8)
        M:Open(self, "TOPLEFT", "BOTTOMLEFT", 0, -4)
    end)
    b:Refresh()
    return b
end
