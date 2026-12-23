-- Drafts and HUD use the same six rows and paging as the setting choices.
local _, S = ...
local U, api, host = S.UI, S.api, _G.DaylightUI
if not api or not S.Library then return end
local M = {}
S.Menus = M

local function samples(button)
    local external = host.testMode and not S.ownsSamples
    button:SetEnabled(not external and type(host.SetTestMode) == "function")
    button.label:SetText(external and "Samples on" or host.testMode and "Hide samples" or "Show samples")
    button.tip = external and "Daylight samples were already on" or "Toggle Daylight's test frames"
    button.detail = "See sample casts and groups while you edit. Snippets turns off samples it started when you close."
end

function M.stopSamples()
    if not S.ownsSamples then return end
    S.ownsSamples = nil
    if host.testMode then
        S.switchingSamples = true
        host.SetTestMode(false)
        S.switchingSamples = nil
    end
end

local function toggleSamples()
    if S.Blocked() or not S.session then return end
    if S.ownsSamples then M.stopSamples()
    elseif not host.testMode and host.SetTestMode then
        S.switchingSamples = true
        S.ownsSamples = host.SetTestMode(true) and host.testMode
        S.switchingSamples = nil
    end
    if S.gallery then S.Gallery.Render()
    elseif S.view then S.Render() else M.notice(S.window) end
end
M.samples, M.toggleSamples = samples, toggleSamples

local function drafts()
    local session, options, current = S.session, {}, 1
    for i, d in ipairs(session.book.drafts) do
        if d == session.draft then current = i end
        local n = type(d.edits) == "table" and #d.edits or 0
        local caption = n == 0 and "Empty" or n == 1 and "1 step" or n .. " steps"
        options[i] = { key = d.id, text = d.name .. "     /     " .. caption }
    end
    return { library = true, title = "Choose a draft", options = options,
        page = math.ceil(current / S.rowCount), current = session.draft.id }
end

local function hud()
    return { hud = true, title = "Choose a group", options = S.HUDMenu(), page = 1 }
end

function M.back()
    local sub = S.sub
    if sub and sub.styles then S.EditorTools.EndTrial() return S.Refresh() end
    if sub and sub.parent then
        S.sub = sub.parent
        S.Render()
    elseif S.view and S.view.placeholder then
        S.WaitForHit()
    else
        S.sub = nil
        S.Render()
    end
end

function S.OpenMenu(which)
    local blocked = S.Blocked()
    if blocked then S.Close() S.Say(blocked) return end
    local ok, reason = S.BeginDraft()
    if not ok then S.Say(reason) return end
    if not S.CheckDraft() then S.Close() return end
    if which=="review" and not S.HasDraft() then return end
    S.pendingTool=nil
    if S.EditorTools then S.EditorTools.EndTrial() end
    local w = S.Window()
    local session = S.session
    if which == "drafts" and session.badBook then
        S.Say("Draft data is unavailable. Select a component and review Discard to reset it.")
        if not w.root:IsShown() then S.PauseDraft() end
        return
    end
    if S.gallery then
        if S.Gallery.AfterPreview(S.OpenMenu, which) then return end
        S.Gallery.Leave()
    end
    if not S.Design.Clear() then return end
    if not S.view then
        S.view = { placeholder = true, profile = session.profile, profileName = session.name }
        S.picking, S.dirty = false, nil
        w.outline:Hide()
        w.notice:Hide()
        w.picker:Show()
        S.Anchor(w.panel, {})
        w.panel:Show()
        w.root:Show()
    end
    if which=="review" then return S.Review("save") end
    S.sub = which == "drafts" and drafts() or hud()
    S.Render()
end

local function apply(action, value)
    local ok, reason
    if action == "profile" then ok, reason = S.SaveAsProfile(value)
    else ok, reason = S.DraftAction(action, value) end
    if not ok then
        S.Message(reason, true)
        return
    end
    if action == "profile" then
        S.OpenMenu("drafts")
        S.Message(reason)
        return
    end
    if action == "rename" then S.OpenMenu("drafts") return end
    -- Stay on the same editing surface when switching between drafts.
    if S.view.placeholder then
        S.WaitForHit()
    else
        S.Refresh()
    end
end

function M.choose(option)
    if S.sub.library then
        apply("switch", option.key)
    elseif option.children then
        S.sub = { hud = true, title = option.text, parent = S.sub, options = option.children, page = 1 }
        S.Render()
    elseif option.target then
        S.ShowHit(option)
    end
end

local actions = {
    new = { "New", "New draft", "Start from your saved Daylight profile. Your current draft stays in the list.", "Create" },
    duplicate = { "Duplicate", "Duplicate draft", "Keep both versions and continue editing the copy.", "Duplicate" },
    rename = { "Rename", "Rename draft", "Only this draft's name changes.", "Rename" },
    delete = { "Delete", "Delete draft?", "This removes the draft and all its edits. Your saved profile stays unchanged.", "Delete draft" },
    profile = { "Save as", "Save as new profile", "Writes this draft into a new Daylight profile. Your current profile stays as it is.", "Save profile" },
}

local function ask(action)
    local draft, info = S.session.draft, actions[action]
    S.sub = { ask = action, id = draft.id, title = info[2], parent = S.sub, options = {}, page = 1 }
    local panel = S.window.prompt
    panel.title:SetText(draft.name)
    panel.hint:SetText(info[3])
    panel.ok.label:SetText(info[4])
    panel.input:SetShown(action ~= "delete")
    if action ~= "delete" then panel.input:SetText(S.Library.suggest(S.session, action)) end
    U.ink(panel.ok.label, action == "delete" and api.Colors().WARN or { api.Accent() })
    S.Render()
    if action ~= "delete" then
        panel.input:SetFocus()
        panel.input:HighlightText()
    end
end

local function confirm()
    local sub = S.sub
    if not sub or not sub.ask or S.session.draft.id ~= sub.id then return end
    apply(sub.ask, sub.ask == "delete" and sub.id or S.window.prompt.input:GetText())
end

local function makePrompt(w)
    local p = U.place(CreateFrame("Frame", nil, w.panel), 14, 94, 334, 282)
    w.prompt = p
    p.title = U.place(U.text(p, "head", "LEFT"), 5, 10, 324, 27)
    p.hint = U.place(U.text(p, "body", "LEFT", api.Colors().LABEL), 5, 39, 324, 60)
    p.hint:SetWordWrap(true)
    local box = U.place(CreateFrame("EditBox", nil, p), 4, 110, 326, 36)
    box:SetFontObject("GameFontHighlight")
    box:SetAutoFocus(false)
    box:SetTextInsets(9, 9, 0, 0)
    box:SetMaxLetters(S.Library.limit)
    U.box(box, "BACKGROUND", 1, 1, 1, .085):SetAllPoints()
    box:SetScript("OnEnterPressed", confirm)
    box:SetScript("OnEscapePressed", M.back)
    box:SetScript("OnHide", function(self) self:ClearFocus() end)
    p.input = box
    p.cancel = U.place(U.button(p, "Cancel", M.back), 0, 248, 158, 32)
    p.ok = U.place(U.button(p, "", confirm), 166, 248, 168, 32)
    p.error = U.place(U.text(p, "small", "LEFT"), 5, 157, 324, 63)
    p.error:SetWordWrap(true)
    p:Hide()
end

-- The More menu. Every entry clicks the tool's own button, so each tool
-- keeps its checks and flow.
function S.MoreMenu(anchor)
    local w = S.window
    if not w or not S.view or S.sub then return end
    local tools = {
        { "looks", "Looks for this part", w.looks },
        { "hud", "Browse HUD", w.hud },
        { "drafts", "Drafts", w.drafts },
        { "redo", "Redo", w.redo },
        { "lock", w.lock.label:GetText() .. " this part", w.lock },
        { "eyedropper", "Eyedropper", w.eyedropper },
        { "styles", "Styles", w.clipboard },
        { "discard", "Discard edits", w.discard },
    }
    local keys, labels, buttons = {}, {}, {}
    for _, t in ipairs(tools) do
        if t[3] and t[3]:IsEnabled() then
            keys[#keys + 1], labels[t[1]], buttons[t[1]] = t[1], t[2], t[3]
        end
    end
    U.menu(anchor, keys, labels, nil, function(key)
        local b = buttons[key]
        if b and S.window == w then b:Click() end
    end, 190)
end

local function openDrafts() S.OpenMenu("drafts") end
local function openHUD() S.OpenMenu("hud") end
local function openLooks()
    if S.Gallery and S.Gallery.Open then S.Gallery.Open("hud")
    else S.Say("Restart WoW to load the gallery.") end
end

local function browse() S.Gallery.Open("gallery") end
local function movable(p)
    p:SetMovable(true)
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart",function(self)
        if self==S.window.palette and S.focus then S.focus.pinned=true end
        self:StartMoving()
    end)
    p:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        if self==S.window.notice and S.focus and not S.focus.pinned then S.PlacePalette(S.window,S.focus.box) end
    end)
    p:SetScript("OnHide",function(self) self:StopMovingOrSizing() end)
    api.Skin(p,{window=true})
    U.accentEdge(p)
end

local function icon(p,file,x,y,tip,action,desc)
    return U.place(api.IconButton(p,file..".png",tip,action,28,desc),x,y,28,28)
end

local function chip(p,text,x,y,width,fn)
    local b=U.place(api.Chip(p,text),x,y,width,24)
    b:SetScript("OnClick",fn)
    return b
end

-- Inherit visibility and alpha from the editor (including both Peek
-- buttons), but paint underneath the live HUD. Never touch WorldFrame,
-- change a Daylight setting or put a hit target over the player's UI.
local function makeCanvas(w)
    local canvas=CreateFrame("Frame",nil,w.root)
    canvas:Hide()
    canvas:SetAllPoints(UIParent)
    canvas:SetFrameStrata("BACKGROUND")
    canvas:SetFrameLevel(0)
    canvas:EnableMouse(false)
    local bg=canvas:CreateTexture(nil,"BACKGROUND",nil,-8)
    bg:SetAllPoints()
    bg:SetColorTexture(.078,.082,.09,1)
    w.canvas=canvas
end

function M.setCanvas(w,on)
    if w.canvas:IsShown()==on then return end
    w.canvas:SetShown(on)
    w.notice.canvas.SetOn(on)
    w.hudTools.canvas.SetOn(on)
end

local function canvasButton(w,parent,x,y,width)
    local b=chip(parent,"Canvas",x,y,width,function()
        if not S.session or S.Blocked() or w.toolsHidden then return end
        M.setCanvas(w,not w.canvas:IsShown())
    end)
    return U.hint(b,"Blank canvas","Cover the world with charcoal while you edit your HUD. Hold Peek to see it in game.")
end

function M.peek(w,parent,x,y)
    local b=U.action(parent,"Peek",nil,x,y,44,26,"Hold to hide tools")
    b.detail="See your HUD in the world without tools or canvas. Release to return to Design Mode."
    b:HookScript("OnMouseDown",function(self,button)
        if button~="LeftButton" then return end
        U.leave(self)
        w.toolsHidden=true
        w.root:SetAlpha(0)
    end)
    b:HookScript("OnMouseUp",function()
        w.toolsHidden=nil
        w.root:SetAlpha(1)
    end)
    return b
end

local function designBar(w)
    local D=S.Design
    local bar=w.notice
    bar:SetSize(728,46)
    bar:SetPoint("TOP",UIParent,"TOP",0,-38)
    movable(bar)
    bar:SetFrameLevel(w.picker:GetFrameLevel()+8)
    bar:HookScript("OnShow",function(self)
        self:SetScale(math.min(1,(UIParent:GetWidth()-16)/self:GetWidth()))
    end)
    local logo=U.corners(bar,6,2)
    logo.Fit(18,18)
    logo:SetPoint("LEFT",bar,"LEFT",15,0)
    bar:HookScript("OnShow",logo.Paint)
    bar.brand=U.place(U.text(bar,"head","LEFT"),42,6,74,34)
    bar.brand:SetText("Snippets")
    w.firstDrafts=U.action(bar,"",openDrafts,112,10,114,26,"Switch or manage drafts")
    local label=w.firstDrafts.text
    label:ClearAllPoints()
    label:SetPoint("LEFT",w.firstDrafts,"LEFT",9,0)
    label:SetWidth(83)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    U.place(api.Icon(w.firstDrafts,"ui-chevron.png",10),94,8,10,10)
    bar.undo=icon(bar,"ui-reset",231,9,function() return bar.undo.tip end,function() D.History(false) end)
    bar.redo=icon(bar,"ui-reset",259,9,function() return bar.redo.tip end,function() D.History(true) end)
    bar.redo.icon:SetTexCoord(1,0,0,1)
    U.place(U.box(bar,"ARTWORK",1,1,1,.16),292,12,1,22)
    w.firstLooks=U.action(bar,"Browse",browse,303,10,70,26,"Browse component looks")
    w.firstHUD=U.action(bar,"HUD",openHUD,378,10,44,26,"Find a hidden component or a meter window")
    w.firstSamples=chip(bar,"Samples",430,11,71,toggleSamples)
    U.hint(w.firstSamples,"Toggle Daylight samples","Show test casts, party and raid frames for enabled modules.")
    bar.canvas=canvasButton(w,bar,508,11,67)
    bar.eye=M.peek(w,bar,582,10)
    bar.review=U.action(bar,"Review",function() S.OpenMenu("review") end,631,10,72,26,
        "Review draft changes before saving")
    bar.close=api.Close(bar,S.Close,18)
    bar.close:SetPoint("RIGHT",bar,"RIGHT",-7,0)

    local note=CreateFrame("Frame",nil,bar)
    w.feedback=note
    note:SetSize(436,27)
    note:SetPoint("BOTTOM",bar,"TOP",0,5)
    note:SetClampedToScreen(true)
    api.Skin(note,{bgAlpha=.96})
    w.help=U.place(U.text(note,"small","CENTER"),9,0,418,27)
    note:Hide()

    local p=CreateFrame("Frame",nil,w.root)
    w.palette=p
    p:Hide()
    p:SetSize(354,76)
    p:SetFrameLevel(w.picker:GetFrameLevel()+6)
    movable(p)
    p.title=U.place(U.text(p,"body","LEFT"),14,6,233,26)
    p.copy=icon(p,"ui-copy",259,4,"Eyedropper",function() D.Edit("eyedropper") end,
        "Copy this component's appearance to the style clipboard.")
    p.lock=icon(p,"ui-lock",289,4,function() return p.lock.tip end,D.Lock)
    p.theme=chip(p,"Source look",226,6,94,D.Theme)
    U.hint(p.theme,"Inherited styles","Switch between the source profile and your draft's theme where Daylight allows it.")
    p.close=api.Close(p,D.Cancel,18)
    p.close:SetPoint("TOPRIGHT",p,"TOPRIGHT",-10,-9)
    p.prev=icon(p,"ui-chevron",6,37,"Previous look",function() D.Step(-1) end)
    p.next=icon(p,"ui-chevron",137,37,"Next look",function() D.Step(1) end)
    p.prev.icon:SetTexCoord(0,1,1,1,0,0,1,0)
    p.next.icon:SetTexCoord(1,0,0,0,1,1,0,1)
    p.name=U.place(U.text(p,"small","CENTER"),34,33,103,19)
    p.index=U.place(U.text(p,"tiny","CENTER",api.Colors().LABEL),34,50,103,16)
    p.browse=U.action(p,"Browse looks",browse,12,38,144,27,"Find or import a look for this component")
    p.styles=U.action(p,"Styles",function() D.Edit("styles") end,166,38,74,27,"Open the style clipboard")
    p.edit=U.action(p,"Edit",function() D.Edit() end,246,38,96,27,"Edit this part in Quick Edit")
    p.compare=U.action(p,"My draft",D.Compare,166,38,74,27,"Compare with your current draft")
    p.use=U.action(p,"Use in draft",D.Use,246,38,96,27,"Add this look to the draft as one Rewind step")
    api.MainButton(p.use,true)
end

function M.mount(w)
    local panel = w.panel
    w.looks = U.place(U.button(panel, "Looks", openLooks), 130, 7, 54, 22)
    w.looks.tip = "Looks for this component"
    w.looks.detail = "Try imported styles or choose one from your Collection. Your draft stays as it is until Use in draft."
    w.hud = U.place(U.button(panel, "HUD", openHUD), 188, 7, 46, 22)
    w.hud.tip = "Browse Daylight HUD components"
    w.hud.detail = "Find hidden parts, choose a meter window or show sample frames."
    w.drafts = U.place(U.button(panel, "Drafts", openDrafts), 238, 7, 62, 22)
    local strip = U.place(CreateFrame("Frame", nil, panel), 14, 376, 334, 32)
    w.draftTools = strip
    local function action(key, x, width)
        local b = U.place(U.button(strip, actions[key][1], function() ask(key) end), x, 0, width, 32)
        b.tip, b.detail = actions[key][2], actions[key][3]
        strip[key] = b
    end
    action("new", 0, 50)
    action("duplicate", 54, 78)
    action("rename", 136, 64)
    action("delete", 204, 60)
    action("profile", 268, 66)
    strip:Hide()
    makePrompt(w)
    local tools = U.place(CreateFrame("Frame", nil, panel), 14, 376, 334, 32)
    w.hudTools = tools
    makeCanvas(w)
    tools.samples = U.place(U.button(tools, "", toggleSamples), 0, 0, 122, 32)
    tools.canvas = canvasButton(w,tools,128,4,77)
    tools.pick = U.place(U.button(tools, "Pick on screen", function() S.WaitForHit() end), 211, 0, 123, 32)
    tools:Hide()
    designBar(w)
end

function M.notice(w)
    local bar,session=w.notice,S.session
    local f,p=S.focus,w.palette
    local comparing=f and f.index~=nil
    local external=host.testMode and not S.ownsSamples
    w.firstSamples:SetEnabled(not external and type(host.SetTestMode)=="function")
    w.firstSamples.SetOn(host.testMode)
    w.firstDrafts:SetEnabled(not session.badBook)
    U.fit(w.firstDrafts.text,session.draft.name,83)
    w.firstDrafts.detail=session.draft.name.."  /  "..session.name
    local changes=#S.DraftList()
    bar.review.text:SetText(session.conflict and "Resolve" or changes>0 and ("Review "..changes) or "Review")
    bar.review:SetEnabled(not comparing and S.HasDraft())
    local undo,redo=S.undo[#S.undo],S.redo[#S.redo]
    bar.undo.tip=undo and ("Rewind "..undo.label) or S.CanRewindSave() and "Rewind last save" or "Rewind"
    bar.redo.tip=redo and ("Redo "..redo.label) or "Redo"
    bar.undo.SetOff(not not (session.conflict or comparing or not undo and not S.CanRewindSave()))
    bar.redo.SetOff(not not (session.conflict or comparing or not redo))
    if not f then return end
    local lock=S.Gallery.Locked(f.dest)
    local available=#f.items>0 and not lock and not session.conflict
    local item=f.items[f.index or f.last]
    local choice=comparing and f.choice
    local title=f.dest.label
    if f.precise then title=f.target.title.."  /  "..(S.parts[f.part] or f.part) end
    if not f.box then title="Hidden  /  "..title end
    U.fit(p.title,title,choice and 204 or 233)
    p.lock:SetShown(not comparing)
    p.copy:SetShown(not comparing)
    p.copy.SetOff(not not session.conflict)
    p.lock.SetOff(not not session.invalid)
    p.lock.SetIcon(lock and "ui-lock.png" or "ui-unlock.png")
    p.lock.tip=lock and "Unlock "..S.Gallery.LockLabel(lock) or "Lock "..f.dest.label
    if p.lock.SetLit then p.lock.SetLit(not not lock) end
    p.theme:SetShown(not not choice)
    p.theme.text:SetText(f.source and "Source look" or "My theme")
    p.theme.SetOn(f.source)
    p.browse:SetShown(not available)
    p.next:SetShown(available)
    p.prev:SetShown(available)
    p.name:SetShown(available)
    p.index:SetShown(available)
    if available then
        U.fit(p.name,f.report and item.name or "My draft",102)
        U.ink(p.name,f.report and {api.Accent()} or api.Colors().VALUE)
        p.index:SetText(comparing and (f.index.." / "..#f.items) or #f.items..(#f.items==1 and " look" or " looks"))
    end
    p.styles:SetShown(not comparing)
    p.edit:SetShown(not comparing)
    p.compare:SetShown(not not comparing)
    p.compare.text:SetText(f.report and "My draft" or "Preview")
    p.use:SetShown(not not comparing)
    p.use:SetEnabled(not not (f.report and f.report.count>0 and not lock and not session.conflict))
    p.use.text:SetText(f.report and f.report.count==0 and (f.report.skipped>0 and "Unavailable" or "No change") or "Use in draft")
end

function M.render(w, sub)
    local session = S.session
    local draft = session.draft
    w.drafts.tip = draft.name
    w.drafts.detail = "Drafts for " .. session.name .. ". Switch without saving to the profile."
    w.drafts:SetEnabled(not session.badBook)
    w.draftTools:SetShown(not not (sub and sub.library))
    w.prompt:SetShown(not not (sub and sub.ask))
    w.hudTools:SetShown(not not (sub and sub.hud))
    if sub and sub.library then
        w.draftTools.duplicate:SetEnabled(not session.invalid)
        w.draftTools.profile:SetEnabled(#S.undo > 0 and not session.invalid)
        S.Message("Select a draft. Edits are kept automatically.")
    elseif sub and sub.hud then
        samples(w.hudTools.samples)
        S.Message("Pick a component or show sample frames.")
    elseif sub and sub.ask then
        w.prompt.error:SetText("")
    end
end
