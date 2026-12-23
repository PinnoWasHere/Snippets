local _, S = ...
local U, api = S.UI, S.api
if not api then return end
local E,D=S.EditorTools,S.Design
if not E then return end
local WIDTH, HEIGHT, COUNT = 362, 426, 6
local max, min = math.max, math.min
S.rowCount = COUNT

local function paint(button)
    local r, g, b = api.Accent()
    button.bg:SetColorTexture(r, g, b, .14)
    button.label:SetTextColor(r, g, b)
end

function S.Message(text, warning)
    if not S.window or not S.view then S.Say(text) return end
    local status = S.sub and S.sub.ask and S.window.prompt.error
        or S.sub and S.sub.color and S.window.colors.hint or S.window.status
    status:SetText(text)
    U.ink(status, warning and api.Colors().WARN or api.Colors().LABEL)
end

local function close()
    if S.window then S.window.root:Hide() end
    if S.session then S.PauseDraft() end
end
S.Close = close

local function recheck()
    local v = S.view
    if not v then return end
    E.EndTrial()
    if v.placeholder then
        S.dirty=nil
        if S.sub and S.sub.review then S.WaitForHit() else S.Render() end
        return
    end
    local profile, name = S.Profile()
    if v.profile ~= profile or v.profileName ~= name or S.Blocked() then
        close()
        return
    end
    local nextView, why = S.ReadView(v.target, v.part)
    if not nextView then close() S.Say(why) return end
    S.view, S.sub, S.dirty = nextView, nil, nil
    E.Locate(nextView)
    S.Render()
    return true
end
S.Refresh = recheck

local function commit(row, value, palette, stops)
    local ok, message = S.Apply(row, value, palette, stops)
    if recheck() then S.Message(message, not ok) end
end

function S.History(redo)
    if S.gallery then return S.Gallery.History(redo) end
    if S.picking then return D.History(redo) end
    local temporary = not S.session
    local ok, message = S.BeginDraft()
    if not ok then S.Say(message) return end
    ok, message = S.Rewind(redo)
    if temporary then S.PauseDraft() end
    if not S.view or recheck() then S.Message(message, not ok) end
end

local function activePage(list, current)
    for i, item in ipairs(list) do
        if item.key == current then return math.ceil(i / COUNT) end
    end
    return 1
end

local function back()
    if S.view and S.view.placeholder then return S.WaitForHit() end
    S.sub = nil
    S.Render()
end

local function parts()
    if S.sub then S.Menus.back() return end
    local v = S.view
    S.sub = { title = "Choose a part", options = v.menu, current = v.part, page = activePage(v.menu, v.part) }
    S.Render()
end

-- Parts as chips. Basic shows the parts that have essential settings;
-- Advanced adds an All parts chip that opens the full part list.
local function everyday(v)
    local list, have = {}, {}
    for _, m in ipairs(v.menu) do
        for _, r in ipairs(v.groups[m.key]) do
            if S.Essential(r) then list[#list + 1] = m have[m.key] = true break end
        end
    end
    if not have[v.part] then table.insert(list, 1, { key = v.part, text = S.parts[v.part] }) end
    return list
end
S.EverydayParts = everyday

local function pickPart(key)
    local v = S.view
    if S.sub or not v or v.part == key then return end
    E.Remember(v)
    v.part = key
    E.Locate(v)
    S.Render()
end

local function drawChips(w, v, show)
    local list = show and everyday(v) or {}
    local all = w.allParts
    local more = show and S.Mode() ~= "basic" and #v.menu > #list
    -- All parts keeps its room; part chips fill what is left, in order.
    local limit = 348
    all:ClearAllPoints()
    if more then
        all.text:SetText("All parts  v")
        all.FitWidth()
        limit = limit - all:GetWidth() - 4
    end
    local x = 14
    for i, chip in ipairs(w.chips) do
        local m = list[i]
        chip:ClearAllPoints()
        if m then
            chip.text:SetText(m.text)
            chip.FitWidth()
        end
        if m and x + chip:GetWidth() <= limit then
            chip:SetPoint("TOPLEFT", w.panel, "TOPLEFT", x, -57)
            chip.key = m.key
            chip.SetOn(m.key == v.part)
            chip:Show()
            x = x + chip:GetWidth() + 4
        else
            chip:Hide()
        end
    end
    if more then
        all:SetPoint("TOPLEFT", w.panel, "TOPLEFT", x, -57)
        all.SetOn(false)
    end
    all:SetShown(more)
end

local function review(action)
    if not S.HasDraft() then return end
    local rows = {}
    local function pretty(v)
        if type(v) == "boolean" then return v and "On" or "Off" end
        if type(v) == "number" then return ("%.4f"):format(v):gsub("0+$", ""):gsub("%.$", "") end
        if type(v) == "string" then return v end
    end
    for i, entry in ipairs(S.DraftList()) do
        local target = S.DraftTarget(entry)
        local text = (target and target.title or "Unavailable component") .. "   /   " .. entry.label
        local step = entry.steps[1]
        if #entry.steps == 1 and pretty(step.after) and pretty(step.before) then
            local a, b = pretty(step.before), pretty(step.after)
            if entry.inverse then a, b = b, a end
            text = text .. "     " .. a .. "  >  " .. b
        end
        rows[i] = { text = text, key = i, entry = entry }
    end
    if #rows == 0 then rows[1] = { key = 0, text = S.session.invalid and "Unavailable draft" or "No pending changes" } end
    local saving = action == "save"
    S.sub = { title = saving and "Review changes" or "Discard this draft?", options = rows, page = 1,
        review = action }
    S.Render()
end
S.Review=review

local function finish(action)
    if not S.view or not S.session then return end
    if (not S.sub or S.sub.review=="save") and action == "save" and S.session.conflict then
        local ok, message = S.RetryDraft()
        if S.view.placeholder then S.WaitForHit() D.Status(message,not ok)
        elseif recheck() then S.Message(message, not ok) end
        return
    end
    if not S.sub or not S.sub.review then review(action) return end
    if action == "discard" then back() return end
    local ok, message
    if S.sub.review == "save" then ok, message = S.SaveDraft()
    else ok, message = S.DiscardDraft() end
    if not S.view then return end
    if S.view.placeholder then
        S.WaitForHit()
        D.Status(message,not ok)
    elseif recheck() then S.Message(message, not ok) end
end

function S.ReviewDraft()
    if S.view and S.session and not S.session.conflict and #S.undo > 0 then review("save") end
end

local function revisit(entry)
    if not entry then return end
    if entry.members then entry=entry.members[1] end
    local target = S.DraftTarget(entry)
    if target then
        S.ShowHit({ target = target, part = entry.part, path = not entry.look and (entry.control or entry.path) or nil })
    end
end

local function pickColor(palette)
    local reason = S.PaletteReason(palette)
    if reason then S.Message(reason, true) return end
    if #palette.options == 1 or palette.stops then
        S.sub = S.Colors.begin(palette.options[1].row, palette)
    else
        S.sub = { title = "Choose a color", options = palette.options, palette = palette, page = 1 }
    end
    S.Render()
end

local function choose(option)
    if S.sub.uses then
        S.Message("Back returns to your color.")
    elseif S.sub.find then
        E.Jump(option)
    elseif S.sub.hud or S.sub.library then
        S.Menus.choose(option)
    elseif S.sub.review then
        revisit(option.entry)
    elseif S.sub.palette then
        S.sub = S.Colors.begin(option.row, S.sub.palette)
        S.Render()
    elseif S.sub.row and S.sub.row.value == option.key and S.sub.row.palette then
        pickColor(S.sub.row.palette)
    elseif S.sub.row and S.sub.row.palettes and S.sub.row.palettes[option.key] then
        pickColor(S.sub.row.palettes[option.key])
    elseif S.sub.row then
        commit(S.sub.row, option.key)
    else
        S.view.part = option.key
        E.Locate(S.view)
        back()
    end
end

local function openField(r, palette)
    if palette then pickColor(palette) return end
    if r.type == "toggle" then commit(r, not r.value) return end
    if r.type == "gradient" or r.type == "color" then
        S.sub = S.Colors.begin(r)
    else
        S.sub = { title = r.label, row = r, options = r.choices, current = r.value,
            page = activePage(r.choices, r.value) }
    end
    S.Render()
end

local function turn(delta)
    local book = S.sub or S
    local page = min(S.pages, max(1, book.page + delta))
    if book.page == page then return end
    book.page = page
    if not S.sub then S.view.highlight=nil end
    if S.sub and S.sub.styles then S.sub.removing=nil end
    S.Render()
end
S.Turn=turn

-- Review shares the editor's rows and navigation. Fit the window to the
-- number of changes and remove editing tools until the player goes back.
local function layout(w,reviewing,count)
    local rows=math.min(COUNT,count)
    local start=reviewing and 58 or 125
    local bottom=reviewing and start+rows*34+1 or 330
    local h=bottom+96
    local paged=not reviewing or count>COUNT
    if w.reviewMode~=reviewing or w.panel:GetHeight()~=h then
        w.reviewMode=reviewing
        local function move(obj,x,y)
            obj:ClearAllPoints()
            obj:SetPoint("TOPLEFT",w.panel,"TOPLEFT",x,-y)
        end
        w.panel:SetHeight(h)
        api.Skin(w.panel,{bgAlpha=.98})
        for i,item in ipairs(w.items) do move(item,12,start+(i-1)*34) end
        move(w.prev,14,bottom+7)
        move(w.page,40,bottom+7)
        move(w.next,96,bottom+7)
        move(w.undo,14,bottom+46)
        move(w.redo,93,bottom+46)
        move(w.more,88,bottom+46)
        move(w.mode,152,bottom+46)
        move(w.discard,reviewing and 152 or 155,bottom+46)
        move(w.save,256,bottom+46)
        w.discard:SetWidth(reviewing and 100 or 82)
        move(w.clearDraft,14,bottom+46)
        w.status:ClearAllPoints()
        w.status:SetPoint("TOPRIGHT",w.panel,"TOPRIGHT",-15,-bottom)
    end
    w.status:SetWidth(paged and 216 or 332)
    w.status:SetJustifyH(paged and "RIGHT" or "LEFT")
    -- Looks, HUD and Drafts live in the More menu; their buttons stay as the engine.
    w.hud:Hide()
    w.drafts:Hide()
    w.looks:Hide()
    w.clearDraft:SetShown(reviewing=="save")
    if reviewing then
        w.undo:Hide()
        w.redo:Hide()
        w.more:Hide()
        w.mode:Hide()
        w.prev:SetShown(paged)
        w.page:SetShown(paged)
        w.next:SetShown(paged)
    end
end

function S.Render()
    local w, v, sub = S.window, S.view, S.sub
    if not v then return end
    local book = sub or S
    local list = sub and sub.options or S.PartRows(v)
    local color = sub and sub.color
    local clip=sub and sub.styles
    local pages = color and 1 or max(1, math.ceil(#list / (clip and E.perPage or COUNT)))
    book.page = min(max(1, book.page), pages)
    S.pages = pages
    local palette = sub and sub.palette
    local shared = palette and palette.shared
    U.ink(w.profile, { api.Accent() })
    paint(w.section)
    paint(w.colors.apply)
    local reviewing = sub and sub.review
    local session = S.session
    local conflict = session and session.conflict
    local library, hud, ask = sub and sub.library, sub and sub.hud, sub and sub.ask
    local indicator=shared and (shared:find("Accent",1,true) and "SHARED / Accent" or "SHARED")
        or ("DRAFT / "..session.draft.name)
    w.profile:SetWidth(reviewing and 277 or 111)
    U.fit(w.profile,indicator,reviewing and 277 or 111)
    local title
    if library or ask then title = "Drafts    /    " .. session.name
    elseif hud then title = "Daylight HUD"
    elseif reviewing then title = reviewing=="discard" and "Discard all edits?"
        or conflict and "Draft paused" or "Save to " .. v.profileName
    elseif palette and palette.copy then title = "Edit a copy    /    " .. v.target.title
    else title = v.target.title end
    U.fit(w.title,title,331)
    U.fit(w.section.label,sub and ("<   Back    /    " .. sub.title) or "",326)
    local basic = S.Mode() == "basic"
    w.mode.label:SetText(basic and "All settings  >" or "Basic  <")
    w.mode.tip = basic and (v.basicAll and "This part shows all its settings" or "Show every part and setting")
        or "Show the settings most players change"
    w.section:SetShown(sub ~= nil and not reviewing)
    w.section.tip = "Back"
    drawChips(w, v, not sub and not reviewing and not v.placeholder)
    w.colors:SetShown(color ~= nil)
    for _, widget in ipairs(w.footer) do widget:SetShown(not clip and not color and not ask) end
    for _, widget in ipairs(w.actions) do widget:SetShown(not clip and not color and not ask and not library and not hud and not (sub and sub.uses)) end
    -- Redo and Discard sit in More while editing; the review keeps Discard as Cancel.
    w.redo:Hide()
    if not reviewing then w.discard:Hide() end
    w.mode:SetShown(w.save:IsShown() and not reviewing)
    w.more:SetShown(w.save:IsShown() and not reviewing)
    layout(w,reviewing,#list)
    if ask or color or clip then
        for _, item in ipairs(w.items) do item:Hide() end
        if color then S.Colors.refresh(w.colors) end
    else
        for i, item in ipairs(w.items) do
            local r = list[(book.page - 1) * COUNT + i]
            item.highlight:SetShown(not sub and r~=nil and v.highlight==r.path)
            if not r then item:Hide()
            elseif sub then U.choice(item, r, r.key == sub.current, choose)
            elseif r.heading then U.heading(item, r.label)
            else
                U.setting(item, r, commit, openField)
                -- A row found through search, outside Basic. The prefix survives truncation.
                if basic and not v.basicAll and not S.Essential(r) then
                    U.fit(item.name, "Advanced · " .. r.label, r.palette and 142 or 176)
                    U.ink(item.name, api.Colors().LABEL)
                    item.note = item.note or "An Advanced setting, shown because you found it. Switch views to hide it again."
                end
            end
        end
        if reviewing == "discard" then
            S.Message(session.badBook and "Resets all draft data for this profile." or "Clears this draft's edits. Other drafts stay.", true)
        elseif conflict then S.Message(conflict, true)
        elseif reviewing then S.Message(#list==1 and "1 change. Select it to edit." or #list.." changes. Select one to edit.")
        elseif sub and sub.uses then S.Message("Other UI may also use this color.")
        elseif shared then S.Message("Previews every use of this color.")
        elseif sub then S.Message("Select a row or go Back.")
        elseif S.Gallery.Locked(S.Gallery.EditorPart(v.target,v.part)) then S.Message("Locked in this draft. Unlock to edit.")
        else S.Message("Click another part to switch. Esc keeps your draft.") end
    end
    if not sub then E.Remember(v) end
    S.Menus.render(w, sub)
    E.Render(w,sub)
    w.page:SetText(("%d  /  %d"):format(book.page, pages))
    w.prev:SetEnabled(book.page > 1)
    w.next:SetEnabled(book.page < pages)
    w.undo:SetEnabled(not sub and not conflict and (#S.undo > 0 or not not S.CanRewindSave()))
    w.redo:SetEnabled(not sub and not conflict and #S.redo > 0)
    w.discard:SetEnabled(reviewing ~= nil or (not sub and S.HasDraft()))
    local changes = #S.DraftList()
    w.save:SetEnabled(reviewing == "discard" or (not conflict and (reviewing == "save" or not sub) and changes > 0))
    w.save.detail = nil
    w.discard.label:SetText(reviewing and "Cancel" or "Discard")
    w.discard.tip = reviewing and "Back to your draft" or "Review before discarding all edits"
    if reviewing == "discard" then
        w.save.label:SetText("Discard all")
        w.save.tip = "Clear the edits and restore the original UI"
        api.MainButton(w.save,false)
        U.ink(w.save.label, api.Colors().WARN)
    elseif conflict then
        w.save:SetEnabled((not sub or reviewing=="save") and not session.invalid)
        w.save.label:SetText("Retry")
        w.save.tip = "Check the original values and try the preview again"
        w.save.detail = session.reason
        api.MainButton(w.save,false)
        U.ink(w.save.label,api.Colors().VALUE)
    else
        w.save.label:SetText(reviewing and "Save all" or (changes > 0 and ("Save (" .. changes .. ")") or "Save"))
        w.save.tip = reviewing and ("Save to " .. v.profileName) or "Review edits before saving"
        api.MainButton(w.save,reviewing=="save")
        if not reviewing then U.ink(w.save.label,api.Colors().VALUE) end
    end
    local undo, redo = S.undo[#S.undo], S.redo[#S.redo]
    w.undo.tip = undo and ("Undo " .. undo.label) or "No changes to undo"
    if S.CanRewindSave() then w.undo.tip = "Preview undoing your last save as a new draft" end
    w.redo.tip = redo and ("Redo " .. redo.label) or "No changes to redo"
    w.undo.detail, w.redo.detail = undo and undo.path, redo and redo.path
end

local function makePanel(w)
    local panel = CreateFrame("Frame", nil, w.root)
    panel:SetFrameLevel(w.picker:GetFrameLevel() + 6)
    panel:SetSize(WIDTH, HEIGHT)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self.placed=true self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetScript("OnMouseWheel", function(_, delta) turn(delta > 0 and -1 or 1) end)
    panel:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    api.Skin(panel, { bgAlpha=.98 })
    U.accentEdge(panel)
    w.panel = panel
    local accent = { api.Accent() }
    w.profile = U.place(U.text(panel, "small", "LEFT", accent), 16, 10, 111, 16)
    w.title = U.place(U.text(panel, "title", "LEFT"), 15, 30, 331, 22)
    w.close = api.Close(panel, close, 20)
    w.close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -11, -12)
    w.compact=U.place(api.IconButton(panel,"ui-chevron.png","Return to Design Mode",function()
        local v=S.view
        if not v or S.Blocked() or not S.CheckDraft() then return close() end
        S.WaitForHit()
        if v.target and S.session then D.Select({target=v.target,part=v.part}) end
    end,22),305,7,22,22)
    w.section = U.place(U.button(panel, "", parts), 14, 57, 334, 27)
    w.chips = {}
    for i = 1, 6 do
        local chip = api.Chip(panel, "")
        chip:SetHeight(27)
        chip:SetScript("OnClick", function(self) pickPart(self.key) end)
        chip:Hide()
        w.chips[i] = chip
    end
    w.allParts = api.Chip(panel, "All parts  v")
    w.allParts:SetHeight(27)
    w.allParts:SetScript("OnClick", parts)
    w.allParts.tip = "Every part of this frame"
    w.allParts:Hide()
    w.mode = U.place(U.button(panel, "", function()
        S.SetMode(S.Mode() == "basic" and "advanced" or "basic")
        if S.view then S.view.revealed = nil end
        S.page = 1
        S.Render()
    end), 152, 376, 100, 32)
    w.mode.detail = "Basic shows the settings most players change. All settings shows every part and setting. Find setting searches all of them."
    w.more = U.place(U.button(panel, "More", function(self) S.MoreMenu(self) end), 88, 376, 60, 32)
    w.more.tip = "More tools"
    w.items = {}
    for i = 1, COUNT do w.items[i] = U.makeRow(panel, 125 + (i - 1) * 34) end
    w.colors = S.Colors.make(panel, commit, back)
    w.prev = U.place(U.button(panel, "<", function() turn(-1) end), 14, 337, 26, 23)
    w.next = U.place(U.button(panel, ">", function() turn(1) end), 96, 337, 26, 23)
    w.prev.tip, w.next.tip = "Previous page", "Next page"
    w.page = U.place(U.text(panel, "small", "CENTER", api.Colors().LABEL), 40, 337, 56, 23)
    w.status = U.place(U.text(panel, "small", "RIGHT"), 131, 330, 216, 37)
    w.status:SetWordWrap(true)
    w.undo = U.action(panel,"Rewind",function() S.History(false) end,14,376,70,32)
    w.redo = U.action(panel,"Redo",function() S.History(true) end,93,376,57,32)
    w.discard = U.action(panel,"Discard",function() finish("discard") end,155,376,82,32)
    w.save = U.action(panel,"Save",function() finish("save") end,256,376,92,32)
    w.discard.label,w.save.label=w.discard.text,w.save.text
    w.clearDraft=U.action(panel,"Discard draft...",function() review("discard") end,14,376,122,32,
        "Review before discarding all edits")
    w.clearDraft:Hide()
    w.footer = { w.prev, w.next, w.page, w.status }
    w.actions = { w.undo, w.redo, w.discard, w.save }
    S.Menus.mount(w)
    E.Mount(w)
    panel:Hide()
end

-- Prefer the near side with enough room. Fall back to screen clamping for
-- large regions and scale down on small displays.
local function anchor(panel, hit)
    local uiScale = UIParent:GetEffectiveScale()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local scale = min(1, (sw - 16) / WIDTH, (sh - 16) / HEIGHT)
    local width, height = WIDTH * scale, HEIGHT * scale
    if not hit.l then
        panel:SetScale(scale)
        panel:ClearAllPoints()
        panel:SetPoint("RIGHT", UIParent, "RIGHT", -20, 0)
        return
    end
    local l, r, t, b = hit.l / uiScale, hit.r / uiScale, hit.t / uiScale, hit.b / uiScale
    local x, y = r + 14, (b + t + height) / 2
    if x + width > sw - 8 then
        x = l - 14 - width
        if x < 8 then
            x = (r + l - width) / 2
            y = b > sh - t and b - 14 or t + 14 + height
        end
    end
    panel:SetScale(scale)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
        max(8, min(x, sw - width - 8)) / scale, min(sh - 8, max(height + 8, y)) / scale)
end

S.Anchor = anchor

function S.ShowHit(hit)
    local blocked = S.Blocked()
    if blocked then close() S.Say(blocked) return end
    if S.gallery then return S.Gallery.Hit(hit) end
    local w = S.Window()
    if not hit then
        if S.picking then w.hint:SetText("Try HUD to browse components.")
        else S.Say("No editable part under the pointer. Try /snip to see the outline.") end
        return
    end
    local ok, reason = S.BeginDraft()
    if not ok then S.Say(reason) return end
    if not S.CheckDraft() then close() return end
    if not D.Clear() then return end
    local clipboard=S.sub and S.sub.styles
    if not E.EndTrial() then close() return end
    local view, why = S.ReadView(hit.target, hit.part)
    if not view then
        S.Say(why)
        if not w.root:IsShown() then S.PauseDraft() end
        return
    end
    local wasOpen = w.panel:IsShown()
    -- A switch cancels just the unfinished gesture. Keep the panel where the
    -- player put it and leave the picker behind it for the entire edit session.
    for _, item in ipairs(w.items) do U.cancelNumber(item.number) end
    S.view, S.page, S.sub, S.picking, S.dirty = view, 1, nil, false, nil
    local located=E.Locate(view,hit.path)
    local tool=S.pendingTool
    S.pendingTool=nil
    w.picker:Show()
    w.notice:Hide()
    w.outline:Hide()
    if view.missing then
        parts()
        S.Message("No separate controls for that part. Choose another.", true)
    elseif clipboard or tool then
        E.Clipboard(tool=="eyedropper")
    else
        S.Render()
        if not located and hit.path then S.Message("That setting is hidden. Showing its part instead.") end
    end
    if not wasOpen or (hit.l and not w.panel.placed) then anchor(w.panel, hit) end
    w.panel:Show()
    w.root:Show()
end

local function overControls(w)
    if S.gallery and S.gallery.work then return true end
    return w.toolsHidden or w.palette:IsShown() and w.palette:IsMouseOver()
        or w.mix and w.mix:IsShown() and w.mix:IsMouseOver()
        or w.browser and w.browser:IsShown() or w.panel:IsShown() and w.panel:IsMouseOver() or w.notice:IsShown() and w.notice:IsMouseOver()
        or w.gallery and w.gallery:IsShown() and w.gallery:IsMouseOver()
end

local function hover(w,dt)
    local root=w.root
    if overControls(w) or S.gallery and S.gallery.tab == "import" then
        root.hoverX=nil
        w.outline:Hide()
        return
    end
    local x, y = GetCursorPosition()
    -- A stationary pointer still needs to discover frames appearing under
    -- it. Clicks always hit-test immediately, independently of this timer.
    root.hoverAge=(root.hoverAge or 0)+(dt or .24)
    if x==root.hoverX and y==root.hoverY and root.hoverAge<.24
        and root.hoverView==S.view and root.hoverTab==(S.gallery and S.gallery.tab) then return end
    root.hoverX,root.hoverY,root.hoverAge=x,y,0
    root.hoverView,root.hoverTab=S.view,S.gallery and S.gallery.tab
    local hit = S.Hit(x, y)
    local ring = w.outline
    if not hit or S.focus and D.Matches(S.focus,hit) then ring:Hide() return end
    local scale = UIParent:GetEffectiveScale()
    ring:ClearAllPoints()
    ring.Fit((hit.r - hit.l) / scale + 8, (hit.t - hit.b) / scale + 8)
    ring:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", hit.l / scale - 4, hit.b / scale - 4)
    w.tag:SetShown(not S.gallery)
    if S.gallery then S.Gallery.HoverLabel(hit)
    else
        U.fit(w.hint,hit.target.title.."   /   "..(S.parts[hit.part] or hit.part),248)
        w.tag:SetWidth(math.min(264,math.ceil(w.hint:GetStringWidth())+20))
        w.tag:ClearAllPoints()
        if hit.t/scale>UIParent:GetHeight()-40 then w.tag:SetPoint("TOP",ring,"BOTTOM",0,-6)
        else w.tag:SetPoint("BOTTOM",ring,"TOP",0,6) end
    end
    ring:Show()
end

local function tick(root, elapsed)
    root.since = root.since + elapsed
    if root.since < .04 then return end
    local dt = root.since
    root.since = 0
    if S.Blocked() or not S.CheckDraft() then close() return end
    local w=S.window
    if w.toolsHidden then
        if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then return end
        w.root:SetAlpha(1)
        w.toolsHidden=nil
    end
    if w.feedback:IsShown() then
        w.feedback.age=w.feedback.age-dt
        if w.feedback.age<=0 then w.feedback:Hide() end
    end
    if S.picking and S.dirty then D.Changed() end
    if S.focus then D.Track(dt) end
    if S.gallery and S.dirty then S.Gallery.Changed() end
    if S.gallery and (S.gallery.browser or S.gallery.work) then return end
    if S.gallery then S.Gallery.Markers(dt) end
    if S.view and S.dirty then
        if recheck() and not S.session.conflict then S.Message("Daylight changed. Settings refreshed.") end
    end
    if S.session then hover(S.window,dt) end
end

local function makePicker(w)
    local picker = CreateFrame("Button", nil, w.root)
    picker:SetAllPoints()
    picker:RegisterForClicks("AnyUp")
    picker:SetScript("OnClick", function(_, button)
        if button == "RightButton" and S.gallery and S.gallery.mixHUD then S.Gallery.ReturnToDesign()
        elseif button == "RightButton" and S.focus and S.focus.index then D.Cancel()
        elseif button == "RightButton" then close()
        elseif button == "LeftButton" then
            if overControls(w) then return end
            local hit = S.Hit(GetCursorPosition())
            if S.picking and not S.pendingTool then D.Pick(hit)
            elseif hit or S.picking then S.ShowHit(hit) end
        end
    end)
    w.selection=U.corners(picker,12,2)
    w.selection:Hide()
    local ring=U.corners(picker,10,2)
    local tag=CreateFrame("Frame",nil,ring)
    tag:SetSize(264,24)
    tag:SetClampedToScreen(true)
    api.Skin(tag,{bgAlpha=.97})
    w.tag=tag
    w.hint=U.text(tag,"small","CENTER")
    w.hint:SetPoint("CENTER")
    w.hint:SetSize(248,24)
    ring:Hide()
    w.picker,w.outline,w.notice=picker,ring,CreateFrame("Frame",nil,picker)
    w.notice:Hide()
    picker:Hide()
end

function S.Window()
    if S.window then return S.window end
    local root = CreateFrame("Frame", "SnippetsQuickEditWindow", UIParent)
    root:Hide()
    root:SetAllPoints(UIParent)
    root:SetFrameStrata("FULLSCREEN_DIALOG")
    root:EnableMouse(false)
    local w = { root = root }
    makePicker(w)
    makePanel(w)
    table.insert(UISpecialFrames, root:GetName())
    root:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        S.Menus.setCanvas(w,false)
        self.hoverX,self.hoverView,self.hoverTab=nil,nil,nil
        D.Clear(true)
        w.notice:Hide()
        w.panel.placed=nil
        w.picker:Hide()
        w.panel:Hide()
        if S.gallery then S.Gallery.Leave(true) end
        S.PauseDraft()
        S.Menus.stopSamples()
        for _, item in ipairs(w.items) do U.cancelNumber(item.number) end
        S.picking, S.view, S.sub, S.dirty, S.pendingTool = false, nil, nil, nil, nil
        if self:IsShown() then self:Hide() end
    end)
    root:SetScript("OnShow", function(self)
        w.outline.Paint()
        w.selection.Paint()
        self.since = 0
        self:SetScript("OnUpdate", tick)
    end)
    S.window = w
    return w
end

function S.StartPicking()
    local blocked = S.Blocked()
    if blocked then close() S.Say(blocked) return end
    S.Window()
    local ok, why = S.BeginDraft()
    if not ok then S.Say(why) return end
    S.WaitForHit()
    if not S.guided and not S.session.conflict then
        S.guided=true
        D.Status("Click a HUD part to select it. Esc keeps your draft.")
    end
end

function S.WaitForHit()
    local w = S.Window()
    if not E.EndTrial() or not D.Clear() then return close() end
    for _,item in ipairs(w.items) do U.cancelNumber(item.number) end
    w.panel:Hide()
    S.view, S.sub, S.dirty, S.picking = nil, nil, nil, true
    S.Menus.notice(w)
    w.notice:Show()
    w.picker:Show()
    w.root:Show()
    hover(w)
    if S.session.conflict then D.Status(S.session.conflict,true) end
end

function S.StartTool(tool)
    local blocked=S.Blocked()
    if blocked then return S.Say(blocked) end
    if S.view and not S.view.placeholder then return E.Clipboard(tool=="eyedropper") end
    local ok,why=S.BeginDraft()
    if not ok then return S.Say(why) end
    if S.gallery then
        if S.Gallery.AfterPreview(S.StartTool,tool) then return end
        S.Gallery.Leave()
    end
    S.WaitForHit()
    S.pendingTool=tool
    D.Status(tool=="eyedropper" and "Click a component to copy its style." or "Click a destination for your clipboard.")
end
