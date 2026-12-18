-- A local preview inside the flyout. Pointer motion and text edits never
-- write to Daylight. Only Apply submits the final value and optional mode.
local _, S = ...
local api, U = S.api, S.UI
if not api then return end
local C = {}
S.Colors = C
local floor, min, max = math.floor, math.min, math.max
local function clamp(n) return max(0, min(n, 1)) end
local function byte(n) return floor(clamp(n or 1) * 255 + .5) end

local function hsv(rgb, lastHue)
    local r, g, b = rgb[1], rgb[2], rgb[3]
    local v, low = max(r, g, b), min(r, g, b)
    local span = v - low
    if span == 0 then return lastHue or 0, 0, v end
    local hue
    if r == v then hue = (g - b) / span
    elseif g == v then hue = 2 + (b - r) / span
    else hue = 4 + (r - g) / span end
    return (hue / 6) % 1, span / v, v
end

local function rgb(h, s, v)
    local sector = (h % 1) * 6
    local f = sector - floor(sector)
    local low, down, up = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if sector < 1 then return v, up, low end
    if sector < 2 then return down, v, low end
    if sector < 3 then return low, v, up end
    if sector < 4 then return low, down, v end
    if sector < 5 then return up, low, v end
    return v, low, down
end

local function color(sub, saved)
    local value = saved and sub.row.value or sub.color
    return sub.side and value[sub.side] or value
end

local function clone(src) return { src[1], src[2], src[3], src[4] } end
local function selectStop(sub, i)
    sub.index, sub.h = i, nil
    if sub.side then
        sub.side = i == 1 and "lo" or "hi"
        sub.title = sub.row.label .. " gradient"
    else
        sub.row, sub.color = sub.palette.options[i].row, sub.stops[i]
        sub.title = ("%s    /    %d of %d"):format(sub.palette.label, i, #sub.stops)
    end
end

function C.begin(row, palette)
    local sub = { title = row.label, row = row, palette = palette, page = 1 }
    if row.type == "gradient" then
        sub.side = "lo"
        sub.color = { lo = clone(row.value.lo), hi = clone(row.value.hi) }
        sub.stops = { sub.color.lo, sub.color.hi }
        selectStop(sub, 1)
    elseif palette and palette.stops then
        sub.stops = {}
        local selected = 1
        for i, option in ipairs(palette.options) do
            sub.stops[i] = clone(option.row.value)
            if row == option.row then selected = i end
        end
        selectStop(sub, selected)
    else
        sub.color = clone(row.value)
    end
    return sub
end

local function swatch(parent, x, name)
    local t = U.place(U.text(parent, "small", "CENTER", api.Colors().LABEL), x, 154, 86, 16)
    t:SetText(name)
    local bg = U.place(U.box(parent, "BACKGROUND", .16, .16, .16), x, 173, 86, 22)
    for i = 0, 7 do
        local tile = U.box(parent, "BACKGROUND", .6, .6, .6)
        tile:SetSize(10.75, 11)
        tile:SetPoint("TOPLEFT", bg, "TOPLEFT", i * 10.75, i % 2 == 0 and 0 or -11)
    end
    local tex = U.box(parent, "ARTWORK", 1, 1, 1)
    tex:SetAllPoints(bg)
    return tex, t
end

local channels = { "Red", "Green", "Blue", "Alpha" }
local function channel(row, n)
    local sub = S.sub
    color(sub)[row.index] = n / 255
    sub.h, sub.s, sub.v = hsv(color(sub), sub.h)
    C.refresh(S.window.colors)
end

local function repaint(tex, c)
    tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

local function paintStops(editor, sub)
    local stops = sub.stops
    local n = stops and #stops or 0
    editor.side:SetShown(n == 0 and not sub.row.alpha)
    for i, button in ipairs(editor.stops) do
        button:SetShown(i <= n)
        if i <= n then
            local slot = 148 / n
            button:ClearAllPoints()
            U.place(button, 190 + (i - 1) * slot, 116, slot - 4, 26)
            local label
            if sub.side then label = i == 1 and "Dark" or "Light" end
            button.tip = label and (label .. " end") or ("Color " .. i .. " of " .. n)
            button.detail = "Click to change this color."
            button.label:SetText(label or "")
            button.label:SetJustifyH("RIGHT")
            button.mark:SetWidth(label and 20 or slot - 10)
            repaint(button.mark, stops[i])
            button.active:SetShown(i == sub.index)
        end
    end
    for i, tex in ipairs(editor.strip) do
        tex:SetShown(i < n)
        if i < n then
            local w = 334 / (n - 1)
            tex:ClearAllPoints()
            U.place(tex, (i - 1) * w, 202, w, 9)
            U.gradient(tex, stops[i], stops[i + 1])
        end
    end
end

local function guidance(sub)
    local p = sub.palette
    if p and p.note then return p.note end
    if p and p.copy then
        if p.shared then return "Previews " .. p.shared .. " to " .. p.label .. " everywhere it is used." end
        return "Draft an editable copy using " .. p.label .. "."
    end
    if sub.stops and _G.DaylightUI.Gradients and _G.DaylightUI.Gradients.Flat
        and _G.DaylightUI.Gradients.Flat() then
        return "Gradients are off. Daylight shows a single blended color."
    end
    if sub.side then
        return "Edit either end. Previews every use of this gradient."
    end
    if p and p.selector and p.selector.value ~= p.key then
        return "Preview switches " .. p.selector.label .. " to " .. p.label .. "."
    end
    if p and p.shared then return "Previews this shared color across your UI." end
    if sub.stops then return "Select a swatch to edit it. Preview stages all stops together." end
    return "Choose a shade, adjust RGB or paste a hex color."
end

local function uses()
    local sub=S.sub
    if not sub or not sub.color or not sub.palette or not sub.palette.shared then return end
    local ok,rows=pcall(S.SharedUsers,sub.palette,sub.row)
    if not ok then return S.Message("Usage unavailable. This color is shared.",true) end
    S.sub={uses=true,parent=sub,title="Shared color uses",options=rows,page=1}
    S.Render()
end

function C.refresh(editor, typing)
    local sub = S.sub
    local c = color(sub)
    if not sub.h then sub.h, sub.s, sub.v = hsv(c) end
    local r, g, b = rgb(sub.h, 1, 1)
    editor.base:SetColorTexture(r, g, b)
    editor.svMark:ClearAllPoints()
    editor.svMark:SetPoint("CENTER", editor.sv, "BOTTOMLEFT", sub.s * 156, sub.v * 144)
    editor.hueMark:ClearAllPoints()
    editor.hueMark:SetPoint("CENTER", editor.hue, "TOP", 0, -sub.h * 144)
    editor.dot:SetColorTexture(c[1], c[2], c[3])
    local copying = sub.palette and sub.palette.copy
    editor.savedLabel:SetText(copying and "Preset" or "Saved")
    editor.side.label:SetText(copying and "Reset to preset" or "Use saved color")
    repaint(editor.saved, color(sub, true))
    repaint(editor.preview, c)
    for i, control in ipairs(editor.channels) do
        local shown = i < 4 or sub.row.alpha == true
        control:SetShown(shown)
        editor.letters[i]:SetShown(shown)
        if shown then
            U.paintNumber(control, { type = "slider", label = channels[i], index = i,
                min = 0, max = 255, step = 1, value = byte(c[i]) }, channel, true)
        end
    end
    paintStops(editor, sub)
    if not typing then
        editor.hex:SetText(("#%02X%02X%02X"):format(byte(c[1]), byte(c[2]), byte(c[3])))
    end
    editor.apply:SetEnabled(true)
    local p = sub.palette
    editor.users:SetShown(not not (p and p.shared))
    if p and p.shared then
        U.fit(editor.users.label,p.shared.."    /    See affected components",324)
    end
    local apply = sub.stops and "Preview gradient" or "Preview color"
    if p and p.copy then apply = p.shared and "Preview shared copy" or "Preview copy"
    elseif p and p.shared then apply = "Preview shared" end
    editor.apply.label:SetText(apply)
    S.Message(guidance(sub))
end

local function parseHex(editor)
    local code = editor.hex:GetText():match("^%s*#?(%x%x%x%x%x%x)%s*$")
    if not code then
        editor.apply:SetEnabled(false)
        S.Message("Enter six hex digits, for example #36DDB2.", true)
        return false
    end
    local c = color(S.sub)
    for i = 1, 3 do c[i] = tonumber(code:sub(i * 2 - 1, i * 2), 16) / 255 end
    S.sub.h, S.sub.s, S.sub.v = hsv(c, S.sub.h)
    C.refresh(editor, true)
    return true
end

local function pick(control)
    local sub = S.sub
    if not sub or not sub.color or InCombatLockdown() then return end
    local editor = S.window.colors
    local x, y = GetCursorPosition()
    local scale, left, bottom = control:GetEffectiveScale(), control:GetLeft(), control:GetBottom()
    if not left or not bottom then return end
    local vertical = clamp((y / scale - bottom) / control:GetHeight())
    if control == editor.hue then
        if sub.h == 1 - vertical then return end
        sub.h = 1 - vertical
    else
        local saturation = clamp((x / scale - left) / control:GetWidth())
        if sub.s == saturation and sub.v == vertical then return end
        sub.s, sub.v = saturation, vertical
    end
    local c = color(sub)
    c[1], c[2], c[3] = rgb(sub.h, sub.s, sub.v)
    C.refresh(editor)
end

local function endDrag(control)
    control:SetScript("OnUpdate", nil)
end
local function interactive(parent, x, width)
    local f = U.place(CreateFrame("Frame", nil, parent), x, 0, width, 144)
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        S.window.colors.hex:ClearFocus()
        pick(self)
        self:SetScript("OnUpdate", pick)
    end)
    f:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" then return end
        endDrag(self)
        pick(self)
    end)
    f:SetScript("OnHide", endDrag)
    return f
end

local function marker(parent, width, height)
    local mark = CreateFrame("Frame", nil, parent)
    mark:SetSize(width, height)
    U.box(mark, "BACKGROUND", 0, 0, 0):SetAllPoints()
    U.place(U.box(mark, "ARTWORK", 1, 1, 1), 1, 1, width - 2, height - 2)
    return mark
end

function C.make(parent, commit, cancel)
    local editor = U.place(CreateFrame("Frame", nil, parent), 14, 92, 334, 316)
    editor:Hide()
    local sv = interactive(editor, 0, 156)
    editor.sv, editor.base = sv, U.box(sv, "BACKGROUND", 1, 1, 1)
    editor.base:SetAllPoints()
    local white = U.box(sv, "ARTWORK", 1, 1, 1)
    white:SetAllPoints()
    white:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 1), CreateColor(1, 1, 1, 0))
    local black = U.box(sv, "OVERLAY", 1, 1, 1)
    black:SetAllPoints()
    black:SetGradient("VERTICAL", CreateColor(0, 0, 0, 1), CreateColor(0, 0, 0, 0))
    editor.svMark = marker(sv, 11, 11)
    editor.dot = U.place(U.box(editor.svMark, "OVERLAY", 1, 1, 1), 3, 3, 5, 5)
    local hue = interactive(editor, 164, 16)
    editor.hue = hue
    for i = 0, 5 do
        local a, b, c = rgb((i + 1) / 6, 1, 1)
        local d, e, f = rgb(i / 6, 1, 1)
        local stripe = U.place(U.box(hue, "ARTWORK", 1, 1, 1), 0, i * 24, 16, 24)
        stripe:SetGradient("VERTICAL", CreateColor(a, b, c, 1), CreateColor(d, e, f, 1))
    end
    editor.hueMark = marker(hue, 22, 5)
    editor.channels, editor.letters = {}, {}
    for i, label in ipairs(channels) do
        local y = (i - 1) * 38 + 2
        local number = U.place(CreateFrame("Frame", nil, editor), 206, y, 128, 26)
        U.makeNumber(number)
        local letter = U.place(U.text(editor, "body", "CENTER"), 189, y, 15, 26)
        letter:SetText(label:sub(1, 1))
        editor.channels[i], editor.letters[i] = number, letter
    end
    editor.side = U.place(U.button(editor, "Use saved color", function()
        local sub = S.sub
        sub.color, sub.h = clone(sub.row.value), nil
        C.refresh(editor)
    end), 190, 116, 144, 26)
    editor.stops, editor.strip = {}, {}
    for i = 1, 5 do
        local button = U.button(editor, "", function()
            local sub = S.sub
            if not (sub and sub.stops and sub.stops[i]) then return end
            editor.hex:ClearFocus()
            selectStop(sub, i)
            S.Render()
        end)
        button.mark = U.place(U.box(button, "ARTWORK", 1, 1, 1), 3, 3, 20, 18)
        button.active = U.box(button, "OVERLAY", 1, 1, 1)
        button.active:SetPoint("BOTTOMLEFT", 0, 0)
        button.active:SetPoint("BOTTOMRIGHT", 0, 0)
        button.active:SetHeight(2)
        editor.stops[i] = button
        if i < 5 then editor.strip[i] = U.box(editor, "ARTWORK", 1, 1, 1) end
    end
    editor.saved, editor.savedLabel = swatch(editor, 0, "Saved")
    editor.preview = swatch(editor, 94, "New")
    U.place(U.text(editor, "small", "CENTER", api.Colors().LABEL), 190, 154, 144, 16):SetText("Hex")
    local box = U.place(CreateFrame("EditBox", nil, editor), 190, 171, 144, 26)
    editor.hex = box
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlight")
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(32)
    U.box(box, "BACKGROUND", 1, 1, 1, .085):SetAllPoints()
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnTextChanged", function(_, user)
        if user and S.sub and S.sub.color then parseHex(editor) end
    end)
    box:SetScript("OnEnterPressed", function(self)
        if parseHex(editor) then self:ClearFocus() C.refresh(editor) end
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() C.refresh(editor) end)
    editor.hint = U.place(U.text(editor, "small", "CENTER"), 0, 212, 334, 36)
    editor.hint:SetWordWrap(true)
    editor.users=U.place(U.button(editor,"",uses),0,249,334,27)
    editor.users.tip="Which components share this color?"
    editor.users.detail="Checks enabled Daylight HUD controls. Other UI elements may also follow this source."
    editor.cancel = U.place(U.button(editor, "Cancel", cancel), 0, 284, 116, 32)
    editor.apply = U.place(U.button(editor, "Apply color", function(self)
        if not self:IsEnabled() or not S.sub or not S.sub.color then return end
        commit(S.sub.row, S.sub.color, S.sub.palette, S.sub.stops)
    end), 124, 284, 210, 32)
    editor:SetScript("OnHide", function()
        box:ClearFocus()
        endDrag(hue)
        endDrag(sv)
        for _, number in ipairs(editor.channels) do U.cancelNumber(number) end
    end)
    return editor
end
