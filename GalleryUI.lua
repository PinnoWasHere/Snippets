-- Reuse Quick Edit's skin, controls, samples and click-through picker. The
-- real Daylight frames are the preview, including while this panel is moved.
local _, S = ...
local G, U, api = S.Gallery, S.UI, S.api
if not G then return end
local W, H, inner = 400, 563, 368

local function selectButton(b, active)
    local r,g,blue = api.Accent()
    if active then
        b.bg:SetColorTexture(r,g,blue,.18)
        b.label:SetTextColor(r,g,blue)
    else
        b.bg:SetColorTexture(1,1,1,.065)
        U.ink(b.label, api.Colors().VALUE)
    end
end

local function button(p, x,y,w,h, label, action, tip, detail)
    local b = U.place(U.button(p,label,action), x,y,w,h)
    b.tip, b.detail = tip, detail
    return b
end
local function text(p,x,y,w,h,size,align,muted)
    return U.place(U.text(p, size or "small", align or "LEFT", muted and api.Colors().LABEL), x,y,w,h)
end
local function input(p,x,y,w,h)
    local b = U.place(CreateFrame("EditBox",nil,p),x,y,w,h)
    b:SetFontObject("GameFontHighlight")
    b:SetTextInsets(8,8,0,0)
    b:SetAutoFocus(false)
    b:SetMaxLetters(32)
    b:SetText("")
    U.box(b,"BACKGROUND",1,1,1,.075):SetAllPoints()
    b:SetScript("OnHide",function(self) self:ClearFocus() end)
    b:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    return b
end

local function makeRow(p,i)
    local b = button(p,0,94+(i-1)*38,292,34,"",function(self) G.Choose(self.option) end)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT",b,"LEFT",9,0)
    b.label:SetPoint("RIGHT",b,"RIGHT",-80,0)
    b.label:SetJustifyH("LEFT")
    b.meta = text(b,213,4,70,26,"small","RIGHT",true)
    b.track = U.place(CreateFrame("Frame",nil,b),218,5,64,24)
    b.slices = {}
    for j = 1,16 do
        local t = U.box(b.track,"ARTWORK",1,1,1)
        t:SetPoint("LEFT",b.track,"LEFT",(j-1)*4,0)
        t:SetWidth(4)
        b.slices[j] = t
    end
    b.keep = button(p,297,94+(i-1)*38,71,34,"Keep",function() G.Choose(b.option,true) end)
    return b
end

local function mountPaste(a)
    local p = U.place(CreateFrame("Frame",nil,a),16,81,inner,432)
    a.paste = p
    local intro = text(p,1,0,366,27,"head")
    intro:SetText("daylightui.com/profiles")
    local help = text(p,1,30,366,46,"body","LEFT",true)
    help:SetWordWrap(true)
    help:SetText("Paste a Snippet code, or a code from Copy profile on the website. Use Ctrl+V.")
    text(p,1,84,366,18):SetText("Local name  (optional)")
    a.nameBox = input(p,0,107,inner,32)
    text(p,1,154,366,18):SetText("Daylight profile code")
    local function back()
        if G.Browser then G.Browser.Back() else G.Tab("hud") end
    end
    local area = _G.DaylightUI.Widgets.TextArea(p, { width = 338, onEscape = back })
    U.place(area,7,186,342,104)
    a.code = area.edit
    a.code:HookScript("OnHide",function(self) self:ClearFocus() end)
    a.nameBox:SetScript("OnEnterPressed",function() a.code:SetFocus() end)
    local detail = text(p,1,307,366,61,"small","LEFT",true)
    detail:SetWordWrap(true)
    a.pasteStatus = detail
    a.cancel = button(p,0,398,69,34,"Back",back)
    a.open = button(p,74,398,115,34,"Try full HUD",G.Read,
        "Preview compatible looks on your HUD", "Your draft stays unchanged. Positions and shared settings stay yours.")
    a.openGrid = button(p,194,398,174,34,"Open gallery",G.OpenPage,
        "Browse component previews","View the looks before trying any on your HUD.")
    selectButton(a.openGrid,true)
    p:Hide()
end

local function mountProgress(a)
    local p = U.place(CreateFrame("Frame",nil,a),16,83,inner,430)
    a.progress = p
    p.name = text(p,4,95,inner-8,22,"small","CENTER",true)
    p.title = text(p,4,125,inner-8,29,"head","CENTER")
    p.note = text(p,4,168,inner-8,22,"small","CENTER",true)
    local track = U.place(CreateFrame("Frame",nil,p),22,202,inner-44,5)
    U.box(track,"BACKGROUND",1,1,1,.12):SetAllPoints()
    p.fill = U.box(track,"ARTWORK",api.Accent())
    p.fill:SetPoint("LEFT",track,"LEFT")
    p.fill:SetHeight(5)
    text(p,4,225,inner-8,22,"small","CENTER",true):SetText("Your saved profile stays unchanged.")
    p.cancel = button(p,108,270,152,32,"Cancel preview",G.CancelHUD)
    p:Hide()
end

function G.ProgressHUD()
    local g, p = S.gallery, S.window.gallery.progress
    local job = g.work
    local phase = job.phase
    local title, label, done, total
    if phase == "read" then
        local reader = job.reader
        title, label = "Reading profile", "components"
        done, total = (reader.at or 1)-1, #(reader.targets or {})
    elseif phase == "plan" then
        title, label = "Checking settings", "components"
        done, total = job.at-1, #job.parts
    else
        title = phase=="restore" and "Restoring your draft" or job.report.picked and "Previewing picks" or "Previewing full HUD"
        local group = job.groups[job.at]
        label = group and group.scope or "settings"
        done, total = job.at-1, #job.groups
    end
    p.name:SetText(phase=="read" and job.reader.doc.name or job.report.picked and S.session.draft.name
        or g.doc and g.doc.name or S.session.draft.name)
    p.title:SetText(title)
    p.note:SetText(total>0 and (label.."    /    "..done.." of "..total) or "Finishing")
    p.fill:SetWidth(math.max(1,(inner-44)*done/math.max(1,total)))
    p.cancel:SetShown(phase~="restore")
end

local function mixBar(w)
    local p=CreateFrame("Frame",nil,w.root)
    w.mix=p
    p:Hide()
    p:SetSize(552,50)
    p:SetFrameLevel(w.picker:GetFrameLevel()+8)
    p:SetPoint("TOP",w.notice,"TOP")
    p:SetClampedToScreen(true)
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart",function(self) self:StartMoving() end)
    p:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    p:SetScript("OnHide",function(self) self:StopMovingOrSizing() end)
    p:SetScript("OnShow",function(self) self:SetScale(math.min(1,(UIParent:GetWidth()-16)/self:GetWidth())) end)
    api.Skin(p,{window=true})
    U.accentEdge(p)
    p.name=text(p,15,5,155,20,"body")
    p.detail=text(p,15,24,155,19,"tiny","LEFT",true)
    p.eye=S.Menus.peek(w,p,177,12)
    p.picks=U.action(p,"Edit picks",G.MixDetails,227,11,84,28,"Return to your picks without accepting")
    p.compare=U.action(p,"My draft",function() G.Compare(not S.gallery.report) end,317,11,83,28,
        "Compare all picked changes with your draft")
    p.use=U.action(p,"Use in draft",G.Use,406,11,106,28,"Accept the mix as one Rewind step")
    api.MainButton(p.use,true)
    p.close=api.Close(p,function() G.ReturnToDesign() end,18)
    p.close:SetPoint("RIGHT",p,"RIGHT",-10,0)
end

function G.Mount(w)
    mixBar(w)
    local a = CreateFrame("Frame",nil,w.root)
    w.gallery = a
    a.markers = {}
    a.hover = CreateFrame("Frame",nil,w.outline)
    a.hover:SetSize(240,22)
    U.box(a.hover,"BACKGROUND",.035,.055,.065,.95):SetAllPoints()
    a.hover.text = text(a.hover,4,0,232,22,"small","CENTER")
    a.hover:Hide()
    a:Hide()
    a:SetFrameLevel(w.picker:GetFrameLevel()+6)
    a:SetSize(W,H)
    a:SetPoint("RIGHT",UIParent,"RIGHT",-22,0)
    a:SetMovable(true)
    a:SetClampedToScreen(true)
    a:EnableMouse(true)
    a:EnableMouseWheel(true)
    a:RegisterForDrag("LeftButton")
    a:SetScript("OnDragStart", function(self) self:StartMoving() end)
    a:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    -- After the drag handlers, so SetScript can't drop the save hook.
    -- Comparing keeps the HUD in view, so the panel starts at the right edge.
    -- Importing has nothing to compare, so it starts centred.
    U.remember(a,"gallery",function(f)
        if S.gallery and S.gallery.tab=="import" then f:SetPoint("CENTER",UIParent,"CENTER",0,0)
        else f:SetPoint("RIGHT",UIParent,"RIGHT",-22,0) end
    end)
    a:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    a:SetScript("OnShow", function(self)
        self:SetScale(math.min(1, (UIParent:GetWidth()-20)/W, (UIParent:GetHeight()-20)/H))
        self.restoreSpot()
    end)
    a:SetScript("OnMouseWheel",function(_,d) G.Turn(d > 0 and -1 or 1) end)
    api.Skin(a,{bgAlpha=.99})
    U.accentEdge(a)
    a.draft = text(a,16,11,151,23,"small")
    a.samples = button(a,171,10,108,24,"Samples",S.Menus.toggleSamples)
    a.edit = button(a,284,10,71,24,"Edit",G.Edit,"Edit this piece in Quick Edit","Return to settings with only your draft edits.")
    a.close = api.Close(a,G.Dismiss,20)
    a.close:SetPoint("TOPRIGHT",a,"TOPRIGHT",-12,-12)
    a.tabs = {}
    local function tab(key,x,width,label,tip)
        a.tabs[key] = button(a,x,44,width,29,label,function() G.Tab(key) end,tip)
    end
    tab("hud",16,81,"My HUD","Compare looks on one component")
    tab("gallery",101,87,"Gallery","Browse visual previews without changing your HUD")
    tab("explore",192,115,"Explore profile","Pick components or choose Try all to preview the entire HUD")
    tab("import",311,73,"Import","Paste a Snippet code or a Daylight profile code")
    local strip=U.place(CreateFrame("Frame",nil,a),16,80,inner,27)
    a.strip=strip
    a.picks=button(strip,0,0,87,26,"Picked",function() G.OpenPicks(false) end,
        "Review picks","Mix components from imports and Collection. Choose one version of each part.")
    a.tryPicked=button(strip,92,0,100,26,"Try picked",function() G.OpenPicks(true) end,
        "Try the selected looks together","Your draft stays unchanged until you choose Use in draft.")
    a.locks=button(strip,197,0,78,26,"Locks",function() G.Menu("locks") end,"Review locked components")
    a.lock=button(strip,280,0,88,26,"Lock",G.Lock)
    a.clearPicks=button(strip,280,0,88,26,"Clear",G.ClearTray,"Clear the picks without removing kept copies")
    local p = U.place(CreateFrame("Frame",nil,a),16,117,inner,430)
    a.browse = p
    a.title = text(p,0,0,238,26,"head")
    a.scope = button(p,244,0,124,26,"Components",function()
        local g = S.gallery
        if g.tab=="picked" and not g.menu then return G.BackFromPicks() end
        G.Menu(g.tab=="explore" and "sources" or "parts")
    end)
    a.imported = button(p,0,33,111,25,"Imported",function() G.Library(false) end)
    a.collected = button(p,116,33,123,25,"Collection",function() G.Library(true) end)
    a.hud = button(p,244,33,124,25,"Browse HUD",function() G.Menu(S.gallery.saved and "kept" or "owners") end,
        "Choose any HUD element", "Browse hidden components without a target or party.")
    a.selection = text(p,0,33,236,25,"small","LEFT",true)
    a.keepTray=button(p,210,33,158,25,"Keep in Collection",G.KeepTray,
        "Keep all picked versions","Store independent copies and leave this trial open.")
    a.drop = button(p,244,33,124,25,"Close import",G.DropCurrent,"Close this import",
        "Releases the source and unkept pieces. Your Collection and draft edits stay.")
    a.find = text(p,1,64,42,24,"small","LEFT",true)
    a.find:SetText("Find")
    a.filter = input(p,43,63,196,25)
    a.filter:SetScript("OnTextChanged",function(self) G.Filter(self:GetText()) end)
    a.filter:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    a.filter:SetScript("OnEscapePressed",function(self) self:SetText("") self:ClearFocus() end)
    a.prev = button(p,244,63,28,25,"<",function() G.Turn(-1) end,"Previous looks")
    a.page = text(p,273,63,66,25,"small","CENTER")
    a.next = button(p,340,63,28,25,">",function() G.Turn(1) end,"Next looks")
    a.rows = {}
    for i=1,G.pageSize do a.rows[i]=makeRow(p,i) end
    a.empty = text(p,12,121,344,64,"body","CENTER",true)
    a.empty:SetWordWrap(true)
    a.emptyAction = button(p,69,196,230,31,"Import profile",function()
        local g = S.gallery
        if g.query~="" then a.filter:SetText("") G.Filter("")
        elseif g.menu then G.Menu()
        elseif g.tab=="picked" then G.Tab("gallery")
        elseif g.saved and g.openCount>0 then G.Library(false)
        elseif not g.saved and g.savedCount>0 then G.Library(true)
        else G.Tab("import") end
    end)
    a.mine = button(p,0,290,86,29,"My draft",function() G.Compare(false) end,"See the draft without this preview")
    a.preview = button(p,90,290,84,29,"Preview",function() G.Compare(true) end,"Try this look without editing your draft")
    a.source = button(p,184,290,91,29,"Source look",function() G.Theme(true) end,
        "Use local copies of inherited colors and media","Only when Daylight offers a matching control for this part.")
    a.theme = button(p,279,290,89,29,"My theme",function() G.Theme(false) end,
        "Follow your theme", "Keep the source's explicit colors and fonts. Let inherited values use your theme.")
    a.pickHint=text(p,95,290,273,29,"small","RIGHT",true)
    a.keepOpen = button(p,73,33,166,25,"",function()
        local g = S.gallery
        g.drop = not g.drop
        G.Render()
    end,"Close this source after keeping", "Keep the selected looks and release the rest of this import.")
    a.status = text(p,1,324,366,57,"small","LEFT",true)
    a.status:SetWordWrap(true)
    a.undo = button(p,0,396,80,34,"Rewind",function() G.History(false) end,"Rewind the last draft edit")
    a.drafts = button(p,85,396,77,34,"Drafts",function() S.OpenMenu("drafts") end,"Switch drafts")
    a.use = button(p,167,396,201,34,"Use in draft",function()
        local g = S.gallery
        if g.menu then G.Menu() elseif g.tab=="explore" then G.KeepSelection() else G.Use() end
    end)
    mountPaste(a)
    mountProgress(a)
end

local function color(c)
    if type(c) ~= "table" then return end
    for i=1,3 do if type(c[i])~="number" or not (c[i]>=0 and c[i]<=1) then return end end
    return c
end

-- Small samples use the source's actual stored stops. When color depends
-- on a unit or unavailable shared media, show dimensions or a count instead.
local function display(item)
    local values, key = item.values, item.key
    local root = key ~= "" and (key .. ".") or ""
    local part = item.slot=="power" and "Power" or "Health"
    local mode = root.."color"..part
    local linked = item.localize[mode]
    local function v(path)
        if type(linked)=="table" and linked[path]~=nil then return linked[path] end
        return values[path]
    end
    local stops = {}
    if v(mode)=="custom" then stops[1] = color(v(mode.."Custom"))
    elseif v(mode)=="customGradient" then
        local count = v(mode.."Gradient.count")
        if type(count)=="number" and count>=2 and count<=5 then
            for i=1,count do
                local c = color(v(mode.."Gradient.c"..i))
                if not c then stops={} break end
                stops[i] = c
            end
        end
    end
    local size = values[root .. (part=="Power" and "powerHeight" or "height")]
    if not size then size = values[root.."size"] or values["map.size"] or values["swing.height"] end
    if type(size)~="number" or size<0 or size>10000 then size=nil end
    local n=0
    for _ in pairs(values) do n=n+1 end
    local caption = size and (tostring(size).." px") or (n.." fields")
    return stops, size, caption
end

local function thumbnail(b, item)
    local stops, h, caption = display(item)
    b.track:SetShown(#stops>0)
    b.meta:SetText(#stops==0 and caption or "")
    if #stops>0 then
        for i,slice in ipairs(b.slices) do
            local p=(i-1)/15*(#stops-1)
            local index=math.floor(p)
            local left,right=stops[index+1],stops[math.min(#stops,index+2)]
            local function blend(j) return left[j]+(right[j]-left[j])*(p-index) end
            slice:SetHeight(math.min(15,math.max(4,h or 9)))
            slice:SetColorTexture(blend(1),blend(2),blend(3))
        end
    end
    return caption
end

local function row(b, option, g)
    b.option = option
    b:SetShown(option~=nil)
    b.keep:SetShown(option~=nil)
    if not option then return end
    local item, kind = option.item, option.kind
    local active
    U.fit(b.label,option.label,200)
    b.tip, b.detail, b.note = option.label, nil, nil
    b.meta:SetText("")
    b.track:Hide()
    if kind=="lock" then
        b.keep.label:SetText("Unlock")
        b.tip,b.keep.tip="Unlock "..item.label,"Unlock "..item.label
        b.detail,b.keep.detail="Allow changes in this draft.",nil
        selectButton(b.keep,false)
    elseif kind=="picked" then
        local key=G.Key(item)
        local locked=G.Locked(item)
        local conflict=g.mix.counts[item.id]>1
        active=not locked and (not conflict or g.mix.chosen[item.id]==key)
        local choice=G.SampleChoice(item)
        local theme=G.Tray().themes[key] and "Source" or "My theme"
        b.meta:SetText(locked and "Locked" or not active and "Choose" or choice and theme or "Ready")
        b.tip=item.label.." / "..item.name
        b.detail=locked and "Protected by "..G.LockLabel(locked) or not active and "Choose this version for the mix."
            or choice and "Click to switch between Source look and My theme." or "Included in the mix."
        b.keep.label:SetText("Unpick")
        b.keep.tip,b.keep.detail="Remove from picks","The original and any kept copies stay."
        selectButton(b.keep,false)
    elseif kind=="piece" or kind=="look" then
        local saved = G.Saved(item)
        local info = thumbnail(b,item)
        b.tip = item.name .. "  /  " .. item.label
        b.detail = info .. (saved and "    /    In Collection" or "")
        b.note = (tonumber(item.skipped) or 0)>0 and "Some source settings are unavailable here." or nil
        if kind=="piece" then
            active = g.marked[item.id]
            b.keep.label:SetText(active and "Picked" or saved and "Kept" or "Pick")
            b.keep.tip = active and "Deselect this component" or "Select this component"
            b.keep.detail = "Collect only the components you select. Your active draft stays as it is."
            selectButton(b.keep,active)
        else
            active = g.piece==item
            b.keep.label:SetText(g.saved and "Remove" or saved and "Kept" or "Keep")
            b.keep.tip = saved and "Remove from Collection" or "Keep in Collection"
            b.keep.detail = "Keep an independent copy across reloads. Removing a look leaves all draft edits alone."
            selectButton(b.keep,saved)
        end
    else
        if kind=="kept" then
            active = g.piece==item
            b.detail = thumbnail(b,item)
        elseif kind=="source" then active = g.doc==item
        elseif kind=="part" then active = g.dest.id==item.id
        else active = item.family==g.target.family and item.key==g.target.key end
        b.keep.label:SetText(active and "Here" or "Open")
        b.keep.tip, b.keep.detail = option.label, nil
        selectButton(b.keep,active)
    end
    selectButton(b,active)
end

local function describe(g)
    local report = g.report
    if S.session.conflict then return S.session.conflict, true end
    if g.message then return g.message, g.warning end
    if g.menu=="locks" then return "Unlock a component to allow changes in this draft." end
    if g.menu then return "Choose a row or go back." end
    if g.tab=="picked" then
        if g.mix.conflict then return "Choose one version of "..G.LockLabel(g.mix.conflict)..". You can keep both.",true end
        local info=report and ("Trying "..report.total.." on "..S.session.draft.name..". "..report.count.." changes.")
            or "Choose Try picked to see the mix on your draft."
        if g.mix.locked>0 then info=info.." "..g.mix.locked.." locked." end
        if g.mix.overlap then info=info.." Picked bars replace the frame's bars." end
        if report and report.protected then info=info.." Locked parts stay." end
        if report and report.skipped>0 then info=info.." "..report.skipped.." unavailable." end
        return info,report and report.skipped>0
    end
    if not report then
        if g.tab=="explore" then return "Showing your draft. Pick pieces or choose Try all to preview the full HUD." end
        if g.piece then return "Showing your draft. Select a look or click Preview to compare." end
        return "Click a HUD component to browse its looks."
    end
    local info
    if report.count == 0 then
        info = "No visible changes for this setup."
    elseif g.tab=="explore" then
        info = "Preview only. Click the HUD or list to pick pieces."
    else
        info = report.count == 1 and "1 change" or report.count .. " changes"
        if report.choice then info = info .. (g.sourceLook and " with source styling" or " with your theme") end
        info = info .. ". Position unchanged."
        local d = report.dimension
        if d then info = d.label .. "    " .. d.before .. " to " .. d.after .. " px\n" .. info end
    end
    if report.skipped>0 then info = info .. " " .. report.skipped .. " unavailable." end
    if report.locked>0 or report.protected then info=info.." Locked parts unchanged." end
    return info, report.skipped>0
end

local function themeChoice(g)
    if g.report then return g.report.choice end
    if g.tab=="hud" then return g.piece and G.SampleChoice(g.piece) end
    for _,item in ipairs(g.doc.pieces) do
        if (item.slot=="whole" or item.slot=="auras") and G.SampleChoice(item) then return true end
    end
end

function G.Render()
    local a, g = S.window.gallery, S.gallery
    local session = S.session
    if not g or not session then return end
    local hud, menu, picked = g.tab=="hud", g.menu, g.tab=="picked"
    local p=S.window.mix
    if g.mixHUD and picked and not g.work and not menu then
        local r=g.report
        a:Hide()
        local changes=r and #r.entries or 0
        local blocked=r and r.locked or 0
        U.fit(p.name,r and ("Preview  /  "..#g.mix.parts.." picked") or session.draft.name,154)
        p.detail:SetText(not r and "Showing your draft" or blocked>0 and (blocked.." locked, skipped")
            or r.skipped>0 and (r.skipped.." unavailable") or changes==0 and "Already matches"
            or changes==1 and "1 change" or changes.." changes")
        U.ink(p.detail,(blocked>0 or r and r.skipped>0) and api.Colors().WARN or api.Colors().LABEL)
        p.compare.text:SetText(r and "My draft" or "Preview")
        p.use:SetEnabled(changes>0 and not session.conflict)
        p:Show()
        g.markTime=0
        G.Markers(0)
        return
    end
    p:Hide()
    if not g.browser then a:Show() end
    for key,b in pairs(a.tabs) do
        selectButton(b, key==g.tab)
        b:SetEnabled(not g.work and (key~="explore" or #G.imports>0))
    end
    a.edit:SetEnabled(not g.work)
    a.progress:SetShown(g.work~=nil)
    a.strip:SetShown(not g.work and g.tab~="import")
    if g.work then
        a.samples:SetEnabled(false)
        a.browse:Hide()
        a.paste:Hide()
        a.hover:Hide()
        S.window.root.hoverX=nil
        S.window.outline:Hide()
        for _, m in ipairs(a.markers) do m:Hide() end
        return G.ProgressHUD()
    end
    g.markTime = 0
    G.Markers(0)
    U.fit(a.draft,"LOOKS / "..session.draft.name,151)
    U.ink(a.draft,{api.Accent()})
    S.Menus.samples(a.samples)
    a.browse:SetShown(g.tab~="import")
    a.paste:SetShown(g.tab=="import")
    if g.tab=="import" then
        a.pasteStatus:SetText(g.message or "Open gallery to browse sample previews. Try full HUD temporarily shows every compatible look on your frames.")
        U.ink(a.pasteStatus,g.warning and api.Colors().WARN or api.Colors().LABEL)
        return
    end
    local menuTitle = { parts="Choose a component", owners="Browse HUD", sources="Choose an import", kept="All kept looks",locks="Locked in this draft" }
    local n=#G.Tray().items
    local locked=G.Locked(g.dest)
    local locks=#G.LockList()
    a.picks.label:SetText("Picked  "..n)
    a.picks:SetEnabled(not menu and not picked)
    a.tryPicked:SetEnabled(not menu and n>0 and not session.conflict and not (picked and g.report))
    a.locks.label:SetText("Locks  "..locks)
    a.locks:SetEnabled(menu=="locks" or (not menu and locks>0))
    selectButton(a.locks,menu=="locks")
    selectButton(a.picks,picked)
    selectButton(a.tryPicked,picked and g.report)
    a.lock:SetShown(not picked)
    a.lock:SetEnabled(not menu and hud and not session.invalid)
    a.lock.label:SetText(locked and "Unlock" or "Lock")
    a.lock.tip=locked and "Unlock "..G.LockLabel(locked) or "Lock "..g.dest.label
    a.lock.detail="Locks protect draft components from edits and previews. A trial returns to the draft first."
    selectButton(a.lock,locked)
    a.clearPicks:SetShown(picked)
    a.clearPicks:SetEnabled(not menu and n>0)
    a.clearPicks.label:SetText(g.clearing and "Confirm" or "Clear")
    U.fit(a.title,menuTitle[menu] or (picked and "Picked looks" or hud and g.dest.label or g.doc.name),238)
    a.scope.label:SetText((menu or picked) and "< Back" or hud and "Part  v" or "Profiles  v")
    a.scope.tip = (menu or picked) and "Go back" or hud and "Choose the whole frame or one of its components" or "Choose an open profile"
    a.scope:SetEnabled(menu~=nil or picked or (hud and #G.Variants(g.target)>1) or (not hud and #G.imports>1))
    a.imported:SetShown(hud and not menu)
    a.collected:SetShown(hud and not menu)
    a.hud:SetShown(hud and not menu)
    a.selection:SetShown(not hud or menu~=nil)
    a.selection:SetWidth(menu and 236 or picked and 206 or 69)
    a.keepTray:SetShown(picked and not menu)
    a.keepTray:SetEnabled(n>0)
    a.drop:SetShown(not hud and not picked and not menu)
    if menu then
        a.selection:SetText(menu=="locks" and "Click to unlock." or "Choose from the list below.")
    elseif picked then
        a.selection:SetText(#g.mix.parts.." ready  /  "..n.." picked")
    elseif hud then
        a.hud.label:SetText(g.saved and "All kept" or "Browse HUD")
        a.hud.tip = g.saved and "Browse your whole Collection" or "Choose any HUD element"
        a.hud.detail = g.saved and "Search by component or local profile name." or "Browse hidden components without a target or party."
        a.hud:SetEnabled(not g.saved or #G.AllKept()>0)
        a.imported.label:SetText("Imported "..g.openCount)
        a.collected.label:SetText("Collection "..g.savedCount)
        selectButton(a.imported,not g.saved)
        selectButton(a.collected,g.saved)
    else
        a.selection:SetText(n.." picked")
    end
    a.page:SetText(g.page.." / "..g.pages)
    a.prev:SetEnabled(g.page>1)
    a.next:SetEnabled(g.page<g.pages)
    local offset=(g.page-1)*G.pageSize
    for i,b in ipairs(a.rows) do row(b,g.rows[offset+i],g) end
    local empty = #g.rows==0
    a.empty:SetShown(empty)
    a.emptyAction:SetShown(empty)
    if empty then
        if g.query~="" then
            a.empty:SetText("No matches.")
            a.emptyAction.label:SetText("Clear search")
        elseif menu or picked then
            a.empty:SetText(menu and "Nothing here yet." or "Pick looks in the gallery or on a profile's HUD.")
            a.emptyAction.label:SetText(menu and "Back" or "Open gallery")
        else
            a.empty:SetText((g.saved and "No kept looks for " or "No imported looks for ")..g.dest.label..".")
            a.emptyAction.label:SetText(g.saved and g.openCount>0 and "Browse imported looks"
                or not g.saved and g.savedCount>0 and "Open Collection" or "Import profile")
        end
    end
    local report = g.report
    local canTry = not menu and not picked and (not hud or g.piece~=nil and not locked) and not session.conflict
    a.mine:SetShown(not menu)
    a.preview:SetShown(not menu and not picked)
    a.pickHint:SetShown(not menu and picked)
    a.pickHint:SetText("Click a look to choose it or swap theme.")
    a.mine:SetEnabled(report~=nil)
    a.preview.label:SetText(hud and "Preview" or "Try all")
    a.preview.tip = hud and "Try this look without editing your draft" or "Temporarily preview every compatible component on your HUD"
    a.preview:SetEnabled(not not canTry and not report)
    selectButton(a.mine,not report)
    selectButton(a.preview,report~=nil)
    local compare = canTry and themeChoice(g)
    a.source:SetShown(not not compare)
    a.theme:SetShown(not not compare)
    selectButton(a.source,g.sourceLook)
    selectButton(a.theme,not g.sourceLook)
    a.keepOpen:SetShown(not hud and not picked and not menu)
    a.keepOpen.label:SetText(g.drop and "[x] Close after keeping" or "[ ] Close after keeping")
    selectButton(a.keepOpen,g.drop)
    local description, warning = describe(g)
    a.status:SetText(description)
    U.ink(a.status,warning and api.Colors().WARN or api.Colors().LABEL)
    a.undo:SetEnabled(not session.conflict and (#S.undo>0 or not not S.CanRewindSave()))
    a.drafts:SetEnabled(not session.badBook)
    if menu then
        a.use.label:SetText("Back")
        a.use:SetEnabled(true)
        a.use.tip = "Return to your looks"
    elseif picked then
        local review=not report and #S.undo>0 and not session.conflict
        local total=report and #report.entries or 0
        a.use:SetEnabled(not not (review or report and report.finished and total>0 and not session.conflict))
        a.use.label:SetText(review and "Review draft" or report and total==0 and "No changes"
            or total>0 and ("Use "..total.." in draft") or "Use in draft")
        a.use.tip=review and "Review draft changes" or "Add the changed looks as one reversible edit"
    elseif hud then
        local review = not report and #S.undo>0 and not session.conflict
        a.use:SetEnabled(not not (review or report and report.single and report.count>0 and not session.conflict))
        a.use.label:SetText(review and "Review draft" or report and report.count==0 and "No changes" or "Use in draft")
        a.use.tip = review and "Review all changes before saving" or "Add this look as one reversible edit"
    else
        a.use.label:SetText(n>0 and "Keep "..n.." in Collection" or "Keep in Collection")
        a.use:SetEnabled(n>0)
        a.use.tip = "Keep the selected components"
    end
    a.use.detail = report and (report.reason or (report.dormant>0 and
        (report.dormant .. " inactive settings left unchanged."))) or nil
    selectButton(a.use,not menu)
end

-- Selection marks are on our own screen-space layer. They can follow live
-- and sample frames without anchoring to a protected frame or retaining it.
function G.HoverLabel(hit)
    local g, a = S.gallery, S.window.gallery
    local d = G.Clicked(hit.target,hit.part)
    local label = d.label
    if g.mixHUD then label="Select  /  "..label
    elseif g.tab=="picked" then label="Browse  /  "..label
    elseif g.tab=="explore" then
        if not g.doc.index[d.id] then label = "Unavailable  /  "..label
        elseif g.marked[d.id] then label = "Picked  /  "..label
        else label = "Pick  /  "..label end
    end
    local h = a.hover
    h:ClearAllPoints()
    if hit.t/UIParent:GetEffectiveScale() > UIParent:GetHeight()-32 then
        h:SetPoint("TOP",S.window.outline,"BOTTOM",0,-4)
    else h:SetPoint("BOTTOM",S.window.outline,"TOP",0,4) end
    h:SetClampedToScreen(true)
    h.text:SetText(label)
    h:Show()
end

local function makeMark(parent)
    local m = CreateFrame("Frame",nil,parent)
    local r,g,b = api.Accent()
    for _,corner in ipairs({"TOPLEFT","TOPRIGHT","BOTTOMLEFT","BOTTOMRIGHT"}) do
        local x,y = U.box(m,"ARTWORK",r,g,b), U.box(m,"ARTWORK",r,g,b)
        x:SetPoint(corner,m,corner)
        y:SetPoint(corner,m,corner)
        x:SetSize(8,2)
        y:SetSize(2,8)
    end
    return m
end

function G.Observe(watched, part, l,r,b,t)
    local slot
    if part=="power" or part=="powerText" then slot="power"
    elseif part=="health" or part=="percent" then slot="health"
    elseif part=="buffs" or part=="debuffs" or part=="cc" or part:match("^a[1-4]$") then slot="auras" end
    local function include(rect, group)
        if not rect then return end
        if group and rect.group then
            rect.l, rect.r = math.min(l,rect.l), math.max(r,rect.r)
            rect.b, rect.t = math.min(b,rect.b), math.max(t,rect.t)
        elseif group or not rect.group and (not rect.l or (r-l)*(t-b) > (rect.r-rect.l)*(rect.t-rect.b)) then
            rect.l,rect.r,rect.b,rect.t,rect.group=l,r,b,t,group
        end
    end
    if slot then include(watched[slot]) end
    include(watched.whole, watched.group and part=="frame")
end

function G.Markers(dt)
    local g, a = S.gallery, S.window.gallery
    if g.markTime and g.markTime>0 then g.markTime=g.markTime-dt return end
    g.markTime=.16
    local watch, boxes = {},{}
    local function track(item)
        local id = item.family.."/"..item.key
        local entry = watch[id]
        if not entry then
            entry = { group = item.family=="unit" and (item.key=="party" or item.key:match("^raid")) }
            watch[id] = entry
        end
        local box = {}
        entry[item.slot] = box
        boxes[#boxes+1]=box
    end
    if g.tab=="picked" and g.mix then
        for _,item in ipairs(g.mix.parts) do track(item) end
    elseif g.tab=="explore" then
        for _, item in ipairs(g.selection) do track(item) end
    elseif g.tab=="hud" and g.piece and g.report then track(g.dest) end
    local used = 0
    if #boxes>0 then
        S.Hit(-1,-1,watch)
        local scale = UIParent:GetEffectiveScale()
        for _, rect in ipairs(boxes) do
            if rect.l then
                used = used+1
                local marker = a.markers[used] or makeMark(S.window.picker)
                a.markers[used] = marker
                marker:ClearAllPoints()
                marker:SetSize((rect.r-rect.l)/scale+6, (rect.t-rect.b)/scale+6)
                marker:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",rect.l/scale-3,rect.b/scale-3)
                marker:Show()
            end
        end
    end
    for i=used+1,#a.markers do a.markers[i]:Hide() end
end
