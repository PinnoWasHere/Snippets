-- Controls shared by the live inspector and its local color editor.
local _, S = ...
local api = S.api
if not api then return end
local U = {}
S.UI = U

local function ink(font, color)
    font:SetTextColor(color[1], color[2], color[3])
end
U.ink = ink

-- Daylight's dropdown shares our strata at a lower level, so our window would
-- cover it. Lift the open menu above the owner. Internal: Widgets.MenuRow.
function U.menu(owner, ...)
    api.Menu(owner, ...)
    local widgets = _G.DaylightUI and _G.DaylightUI.Widgets
    local row = widgets and type(widgets.MenuRow) == "function" and widgets.MenuRow(1)
    if type(row) ~= "table" or not row.GetParent then return end
    local catcher, menu = row, nil
    while catcher:GetParent() and catcher:GetParent() ~= UIParent do
        menu, catcher = catcher, catcher:GetParent()
    end
    local top = owner:GetFrameLevel() + 40
    if catcher:GetFrameLevel() < top then catcher:SetFrameLevel(top) end
    if menu and menu:GetFrameLevel() < top + 5 then menu:SetFrameLevel(top + 5) end
end

-- Window spots persist account-wide in SnippetsSettings. A window opens
-- where the player last dropped it; default(frame) places it otherwise.
local function settings(create)
    local storage = _G
    local db = storage.SnippetsSettings
    if type(db) ~= "table" then
        if not create then return end
        db = { version = 1 }
        storage.SnippetsSettings = db
    end
    if type(db.spots) ~= "table" then db.spots = {} end
    return db
end
U.settings = settings

-- Basic shows each part's essential rows. New players start there; anyone
-- with Snippets data from before keeps the full view they know.
function S.Mode()
    local db = settings(true)
    if db.mode ~= "basic" and db.mode ~= "advanced" then
        local storage = _G
        local existing = storage.SnippetsDrafts ~= nil or storage.SnippetsCollection ~= nil
            or storage.SnippetsClipboard ~= nil or next(db.spots) ~= nil
        db.mode = existing and "advanced" or "basic"
    end
    return db.mode
end

function S.SetMode(mode)
    if mode ~= "basic" and mode ~= "advanced" then return end
    settings(true).mode = mode
end

function U.remember(frame, key, default)
    local function restore()
        local db = settings(false)
        local spot = db and db.spots[key]
        frame:ClearAllPoints()
        if type(spot) == "table" and type(spot[1]) == "string" and type(spot[2]) == "string"
            and type(spot[3]) == "number" and type(spot[4]) == "number" then
            frame:SetPoint(spot[1], UIParent, spot[2], spot[3], spot[4])
        else
            default(frame)
        end
    end
    frame:HookScript("OnDragStop", function(self)
        local point, _, relative, x, y = self:GetPoint(1)
        if point then settings(true).spots[key] = { point, relative, x, y } end
    end)
    frame.restoreSpot = restore
    frame.hasSpot = function()
        local db = settings(false)
        return db and type(db.spots[key]) == "table"
    end
    return restore
end

-- Single-line labels sit next to live controls. Keep the full value in the
-- tooltip, and shorten on character boundaries when the active font is wide.
function U.fit(label,text,width)
    label:SetText(text)
    local function fits()
        local w=label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
        return not w or w<=width
    end
    if fits() then return end
    local ends={}
    for index in text:gmatch("()[^\128-\191]") do ends[#ends+1]=index-1 end
    local lo,hi=1,#ends
    while lo<hi do
        local n=math.ceil((lo+hi)/2)
        label:SetText(text:sub(1,ends[n]).."...")
        if fits() then lo=n else hi=n-1 end
    end
    label:SetText(text:sub(1,ends[lo] or 0).."...")
end

function U.box(parent, layer, r, g, b, a)
    local tex = parent:CreateTexture(nil, layer or "BACKGROUND")
    tex:SetColorTexture(r, g, b, a or 1)
    return tex
end

function U.text(parent, size, justify, color)
    local label = api.Text(parent, size, justify)
    label:SetWordWrap(false)
    ink(label, color or api.Colors().VALUE)
    return label
end

function U.place(region, x, y, width, height)
    region:SetPoint("TOPLEFT", region:GetParent(), "TOPLEFT", x, -y)
    region:SetSize(width, height)
    return region
end

local function tip(owner)
    if not owner.tip or not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    -- SetText takes alpha before wrap. AddLine takes wrap directly after RGB.
    GameTooltip:SetText(owner.tip, 1, 1, 1, 1, true)
    if owner.detail and owner.detail ~= "" then GameTooltip:AddLine(owner.detail, .82, .85, .87, true) end
    if owner.note then GameTooltip:AddLine(owner.note, .5, .91, .76, true) end
    GameTooltip:Show()
end

function U.leave(owner)
    if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end

function U.button(parent, caption, action, quiet)
    local b = CreateFrame("Button", nil, parent)
    b.bg = U.box(b, "BACKGROUND", 1, 1, 1, quiet and 0 or .065)
    b.bg:SetAllPoints()
    local hover = U.box(b, "HIGHLIGHT", 1, 1, 1, .095)
    hover:SetAllPoints()
    b.label = U.text(b, "small", "CENTER")
    b.label:SetPoint("LEFT", b, "LEFT", 4, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.label:SetText(caption or "")
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", U.leave)
    b:SetScript("OnHide", U.leave)
    b:SetScript("OnDisable", function(self) self:SetAlpha(.4) end)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    if action then b:SetScript("OnClick", action) end
    return b
end

-- Keep the host's sounds, hover traces, text styling and motion handlers.
-- The existing flat row buttons are still useful for lists and steppers.
function U.hint(b,hint,detail)
    b.tip = hint
    b.detail = detail
    b:HookScript("OnEnter",tip)
    b:HookScript("OnLeave",U.leave)
    b:HookScript("OnHide",U.leave)
    return b
end

function U.action(parent, caption, fn, x, y, width, height, hint)
    local b = U.place(api.Button(parent, caption, height), x, y, width, height)
    b:SetScript("OnClick", fn)
    return U.hint(b,hint)
end

function U.accentEdge(panel)
    local t=U.box(panel,"OVERLAY",1,1,1)
    t:SetPoint("TOPLEFT",panel,"TOPLEFT",4,-1)
    t:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-4,-1)
    t:SetHeight(api.LINE or 1)
    local function paint() api.PaintAccent(t,.85) end
    panel:HookScript("OnShow",paint)
    paint()
end

-- A small crop mark on the toolbar and four matching corners on the HUD.
-- The shadow keeps light and dark accents legible over a busy game world.
function U.corners(parent, size, stroke)
    local f = CreateFrame("Frame",nil,parent)
    local arms = {}
    for _,point in ipairs({"TOPLEFT","TOPRIGHT","BOTTOMLEFT","BOTTOMRIGHT"}) do
        local sx = point:find("LEFT") and 1 or -1
        local sy = point:find("TOP") and -1 or 1
        for i=1,2 do
            local shadow = U.box(f,"BACKGROUND",0,0,0,.75)
            local arm = U.box(f,"ARTWORK",1,1,1)
            arm:SetPoint(point,f,point)
            shadow:SetPoint(point,f,point,-sx,-sy)
            arms[#arms+1]={arm,shadow,i}
        end
    end
    function f.Paint()
        for _,v in ipairs(arms) do api.PaintAccent(v[1],1) end
    end
    function f.Fit(width,height)
        f:SetSize(width,height)
        local x,y = math.min(size,width*.38), math.min(size,height*.38)
        for _,v in ipairs(arms) do
            local a,b = v[3]==1 and x or stroke, v[3]==1 and stroke or y
            v[1]:SetSize(a,b)
            v[2]:SetSize(a+2,b+2)
        end
    end
    f.Paint()
    return f
end

local function format(n)
    return (("%.4f"):format(n):gsub("0+$", ""):gsub("%.$", ""))
end

local function shown(r, n)
    return format(r.unit == "%" and n * 100 or n)
end

local function stepped(r, n)
    local step = r.step or 1
    local count = math.floor((n - r.min) / step + .5)
    local value = r.min + count * step
    return math.min(r.max, math.max(r.min, value))
end

local function showValue(control, n)
    local r = control.row
    control.value.label:SetText(shown(r, n) .. (r.unit or ""))
    local fraction = (n - r.min) / (r.max - r.min)
    control.fill:SetWidth(math.max(1, fraction * control.value:GetWidth()))
end

local function endInput(box)
    box:ClearFocus()
    box:Hide()
end

-- A live drag holds each new value without history. Putting the starting
-- value back drops that hold, so the release can stage one ordinary edit.
local function settle(control)
    if control.lived ~= nil and control.live then control.live(control.row, control.row.value) end
    control.lived = nil
end

function U.cancelNumber(control)
    if control.drag then settle(control) end
    control.drag = nil
    control.value:SetScript("OnUpdate", nil)
    if control.input:IsShown() then endInput(control.input) end
end

local function beginInput(control)
    local box, r = control.input, control.row
    box:SetText(shown(r, r.value))
    box:Show()
    box:SetFocus()
    box:HighlightText()
end

local function drag(control)
    local at = GetCursorPosition()
    if not control.drag or math.abs(at - control.drag) < 3 and not control.preview then return end
    local track = control.value
    local left = track:GetLeft()
    if not left then return end
    local fraction = (at / track:GetEffectiveScale() - left) / track:GetWidth()
    local r = control.row
    control.preview = stepped(r, r.min + fraction * (r.max - r.min))
    showValue(control, control.preview)
    if control.live and control.preview ~= control.lived then
        control.lived = control.preview
        control.live(r, control.preview)
    end
end

local function makeNumber(control)
    local width = control:GetWidth()
    local dec = U.place(U.button(control, "-"), 0, 0, 26, 26)
    local inc = U.place(U.button(control, "+"), width - 26, 0, 26, 26)
    local field = U.place(U.button(control), 28, 0, width - 56, 26)
    -- A slider along the field's foot: a faint rail, the accent fill and a
    -- knob at its end, spanning the same width the drag maps to.
    local rail = U.box(field, "BORDER", 1, 1, 1, .1)
    rail:SetPoint("BOTTOMLEFT")
    rail:SetPoint("BOTTOMRIGHT")
    rail:SetHeight(3)
    local fill = U.box(field, "ARTWORK", api.Accent())
    fill:SetPoint("BOTTOMLEFT")
    fill:SetHeight(3)
    local knob = U.box(field, "OVERLAY", .95, .92, .88)
    knob:SetSize(4, 9)
    knob:SetPoint("BOTTOM", fill, "BOTTOMRIGHT", 0, 0)
    control.knob = knob
    local box = CreateFrame("EditBox", nil, control)
    box:SetPoint("TOPLEFT", field)
    box:SetPoint("BOTTOMRIGHT", field)
    box:SetFrameLevel(field:GetFrameLevel() + 2)
    box:SetFontObject("GameFontHighlight")
    box:SetJustifyH("CENTER")
    box:SetAutoFocus(false)
    box:SetMaxLetters(16)
    local backing = U.box(box, "BACKGROUND", .08, .11, .13)
    backing:SetAllPoints()
    box:Hide()
    control.dec, control.inc, control.value, control.input, control.fill = dec, inc, field, box, fill
    local function step(direction)
        local r = control.row
        local delta = (r.step or 1) * direction * (IsShiftKeyDown() and 5 or 1)
        control.commit(r, stepped(r, r.value + delta))
    end
    dec:SetScript("OnClick", function() step(-1) end)
    inc:SetScript("OnClick", function() step(1) end)
    field:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" or not self:IsEnabled() then return end
        control.drag, control.preview = GetCursorPosition(), nil
        self:SetScript("OnUpdate", function() drag(control) end)
    end)
    field:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or not control.drag then return end
        drag(control)
        self:SetScript("OnUpdate", nil)
        control.drag = nil
        settle(control)
        if control.preview then
            control.commit(control.row, control.preview)
        else
            beginInput(control)
        end
    end)
    box:SetScript("OnEscapePressed", endInput)
    box:SetScript("OnEditFocusLost", function(self) self:Hide() end)
    box:SetScript("OnEnterPressed", function(self)
        local r = control.row
        local n = tonumber((self:GetText():gsub(",", ".")))
        if n and r.unit == "%" then n = n / 100 end
        if not n or n ~= n or n < r.min or n > r.max then
            S.Message("Enter " .. shown(r, r.min) .. " to " .. shown(r, r.max) .. (r.unit or "") .. ".", true)
            self:HighlightText()
            return
        end
        endInput(self)
        control.commit(r, stepped(r, n))
    end)
    control:SetScript("OnHide", U.cancelNumber)
end
U.makeNumber = makeNumber

local function paintNumber(number, r, commit, enabled)
    number.row, number.commit, number.live = r, commit, S.LivePreview
    U.cancelNumber(number)
    number.value.tip = r.label
    number.value.detail = "Drag to adjust or click to type a value. Enter saves."
    number.value.note = shown(r, r.min) .. " - " .. shown(r, r.max) .. (r.unit or "")
    number.dec.tip, number.inc.tip = "Decrease  (Shift for 5 steps)", "Increase  (Shift for 5 steps)"
    number.dec:SetEnabled(enabled and r.value > r.min)
    number.inc:SetEnabled(enabled and r.value < r.max)
    number.value:SetEnabled(enabled)
    showValue(number, r.value)
end
U.paintNumber = paintNumber

local function menuText(r)
    for _, item in ipairs(r.choices or {}) do
        if item.key == r.value then return item.text end
    end
    return tostring(r.value or "Choose")
end

function U.makeRow(parent, y)
    local item = U.place(CreateFrame("Frame", nil, parent), 12, y, 338, 34)
    local line = U.box(item, "BACKGROUND", 1, 1, 1, .06)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    item.name = U.place(U.text(item, "body", "LEFT"), 4, 0, 176, 33)
    item:EnableMouse(true)
    item:SetScript("OnEnter", tip)
    item:SetScript("OnLeave", U.leave)
    item:SetScript("OnHide", U.leave)
    local number = U.place(CreateFrame("Frame", nil, item), 184, 4, 152, 26)
    makeNumber(number)
    item.number = number
    local field = U.place(U.button(item), 184, 4, 152, 26)
    field.swatch = U.place(U.box(field, "ARTWORK", 1, 1, 1), 5, 5, 16, 16)
    item.field = field
    local custom = U.place(U.button(item, "Pick"), 277, 4, 59, 26)
    custom.label:SetJustifyH("RIGHT")
    custom.mark = U.place(U.box(custom, "ARTWORK", 1, 1, 1), 5, 6, 13, 14)
    custom:SetScript("OnClick", function() item.open(item.row, item.row.palette) end)
    item.custom = custom
    local pick = U.place(U.button(item, "", nil, true), 0, 2, 338, 29)
    pick.label:SetJustifyH("LEFT")
    pick.mark = U.place(U.box(pick, "ARTWORK", 1, 1, 1), 5, 7, 15, 15)
    item.pick = pick
    pick:SetScript("OnClick", function() item.choose(item.choice) end)
    field:SetScript("OnClick", function() item.open(item.row) end)
    return item
end

function U.gradient(tex, a, b)
    tex:SetColorTexture(1, 1, 1)
    tex:SetGradient("HORIZONTAL", CreateColor(a[1], a[2], a[3], 1), CreateColor(b[1], b[2], b[3], 1))
end

function U.heading(item, text)
    item.row, item.choice, item.choose = nil, nil, nil
    item.tip, item.detail, item.note = nil, nil, nil
    item.number:Hide()
    item.field:Hide()
    item.custom:Hide()
    item.pick:Hide()
    U.fit(item.name, text, 176)
    ink(item.name, api.Colors().LABEL)
    item.name:Show()
    item:Show()
end

function U.choice(item, option, selected, choose)
    item.choice, item.choose = option, choose
    item.tip, item.detail, item.note = nil, nil, nil
    item.name:Hide()
    item.number:Hide()
    item.field:Hide()
    item.custom:Hide()
    item.pick:Show()
    local pick = item.pick
    pick.mark:SetShown(option.row ~= nil)
    if option.row then
        local c = option.row.value
        U.gradient(pick.mark, c.lo or c, c.hi or c)
    end
    U.fit(pick.label,(selected and "   >    " or "   ") .. option.text,326)
    pick.tip = option.text
    ink(pick.label, selected and { api.Accent() } or api.Colors().VALUE)
    pick.bg:SetColorTexture(1, 1, 1, selected and .085 or 0)
    item:Show()
end

function U.setting(item, r, commit, open)
    local reason = S.LockedRow(r) or S.ReadOnly(r)
    local colors = api.Colors()
    item.row, item.open = r, open
    item.tip, item.detail, item.note = r.label, r.desc, reason or r.colorNote
    U.fit(item.name,r.label,r.palette and 142 or 176)
    ink(item.name, reason and colors.OFF or colors.VALUE)
    item.pick:Hide()
    item.name:Show()
    item:Show()
    local numeric = r.type == "slider" and type(r.value) == "number" and r.max and r.min and r.max > r.min
    item.number:SetShown(numeric)
    local field = item.field
    field:SetShown(not numeric)
    item.name:SetWidth(r.palette and 142 or 176)
    field:ClearAllPoints()
    if r.palette then U.place(field, 150, 4, 123, 26)
    else U.place(field, 184, 4, 152, 26) end
    item.custom:SetShown(r.palette ~= nil)
    if r.palette then
        local p, b = r.palette, item.custom
        local options = p.options
        local first, last = options[1].row, options[#options].row
        local unavailable = reason or S.PaletteReason(p)
        b:SetEnabled(not unavailable)
        b.label:SetText(p.copy and "Copy" or "Pick")
        b.tip = p.copy and "Edit a copy" or ("Edit " .. (first.pair and #options == 1 and options[1].text or p.label))
        b.detail = p.copy and ("Preview switches to " .. p.label .. ". The preset stays intact.") or r.label
        b.note = unavailable or (p.shared and ("Shared across your profile through " .. p.shared .. ".")) or p.note
        item.note = b.note
        U.gradient(b.mark, first.value.lo or first.value, last.value.hi or last.value)
    end
    if numeric then
        paintNumber(item.number, r, commit, not reason)
        return
    end
    field.tip, field.detail, field.note = item.tip, item.detail, item.note
    field.swatch:Hide()
    field.bg:SetColorTexture(1, 1, 1, .065)
    ink(field.label, colors.VALUE)
    field:SetEnabled(not reason)
    if r.type == "toggle" then
        field.label:SetText(r.value and "On" or "Off")
        if r.value then
            local red, green, blue = api.Accent()
            field.bg:SetColorTexture(red, green, blue, .14)
            ink(field.label, { red, green, blue })
        else
            ink(field.label, colors.LABEL)
        end
    elseif r.type == "color" or r.type == "gradient" then
        U.gradient(field.swatch, r.value.lo or r.value, r.value.hi or r.value)
        field.swatch:Show()
        field.label:SetText(r.type == "color" and "Color..." or "Gradient...")
    elseif r.choices and #r.choices > 0 then
        field.label:SetText(menuText(r) .. "   v")
        if r.palette then field.tip = menuText(r) end
    else
        field.label:SetText("Unavailable")
        field:Disable()
    end
end
