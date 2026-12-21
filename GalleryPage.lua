-- The paged collection and the larger inspection page share filters, a
-- selection, a search box and a fixed number of non-secure preview frames.
local _, S = ...
local G, U, api = S.Gallery,S.UI,S.api
local B, T=G and G.Browser,G and G.Sample
if not B then return end
local W,H = 886,632
local inner,top,tileW,tileH=846,143,204,128
local categories={
    {"all","All","ui-micro-collections"}, {"frames","Frames","ui-section-frames"},
    {"health","Health","ui-heart"}, {"power","Power","ui-data-sp"},
    {"auras","Auras","ui-section-buffs"}, {"cast","Casts","ui-micro-spellbook"},
    {"bars","Bars","ui-section-bars"}, {"hud","HUD","ui-section-info"},
}
local function state() return S.gallery and S.gallery.browser end
local function ink(r,accent) U.ink(r,accent and {api.Accent()} or api.Colors().VALUE) end
local function label(p,x,y,w,h,sz,align,c)
    return U.place(U.text(p,sz or "small",align or "LEFT",c),x,y,w,h)
end
local function panel(p,x,y,w,h)
    return U.place(CreateFrame("Frame",nil,p),x,y,w,h)
end
local function area(p,x,y,w,h,c,a,layer)
    return U.place(U.box(p,layer or "BACKGROUND",c[1],c[2],c[3],a or 1),x,y,w,h)
end
local function icon(p,file,x,y,size,c)
    return U.place(api.Icon(p,file..".png",size,c),x,y,size,size)
end
local function button(p,x,y,w,h,title,click,tip)
    local b=U.place(U.button(p,title,click),x,y,w,h)
    b.tip=tip
    return b
end
local function selectButton(b,on)
    local r,g,blue=api.Accent()
    if on then b.bg:SetColorTexture(r,g,blue,.165) else b.bg:SetColorTexture(1,1,1,.057) end
    ink(b.label,on)
end
local function makeMain(p,x,y,w,h,title,click)
    local b=U.place(api.Button(p,title,h),x,y,w,h)
    b:SetScript("OnClick",click)
    return b
end
local function mark(b,on,kept)
    local r,g,blue=api.Accent()
    if on then b.edge:SetColorTexture(r,g,blue,.91)
    elseif kept then b.edge:SetColorTexture(.78,.64,.39,.55)
    else b.edge:SetColorTexture(.45,.39,.32,.56) end
end
local function backdrop(p,x,y,w,h)
    local base=area(p,x,y,w,h,{.06,.065,.079},1,"BORDER")
    if base.SetGradient and CreateColor then
        base:SetGradient("VERTICAL",CreateColor(.085,.082,.097,1),CreateColor(.14,.13,.127,1))
    end
    local t=api.Icon(p,"scene-vignette.png",w,{.2,.16,.12},"ARTWORK")
    U.place(t,x,y,w,h)
    t:SetAlpha(.62)
end

local function card(p,index)
    local i=index-1
    local x=(i%4)*(tileW+10)
    local y=math.floor(i/4)*(tileH+9)
    local b=button(p,x,y,tileW,tileH,"",function(self) B.Select(self.index) end)
    b.bg:Hide()
    b.edge=area(b,0,0,tileW,tileH,{.35,.3,.24},.94)
    area(b,1,1,tileW-2,tileH-2,{.086,.084,.096},1,"BORDER")
    backdrop(b,1,1,tileW-2,83)
    b.preview=T.New(b,4,4,tileW-8,76)
    b.title=label(b,9,86,186,20,"body")
    b.sub=label(b,9,105,186,18,"tiny","LEFT",api.Colors().LABEL)
    b.pick=button(b,tileW-26,4,22,22,"",function() B.Check(b.index) end)
    b.pick:SetFrameLevel(b.preview:GetFrameLevel()+2)
    b.pick.plus=icon(b.pick,"ui-plus",4,4,14,api.Colors().VALUE)
    b.pick.tick=icon(b.pick,"ui-check",3,3,16,{api.Accent()})
    b.kept=icon(b,"ui-star",7,7,15,{1,.8,.37})
    b.locked=icon(b,"ui-lock",26,7,15,api.Colors().WARN)
    b:Hide()
    return b
end
local function makeListRow(p,i)
    local b=button(p,0,(i-1)*68,274,62,"",function(self) B.Select(self.index) end)
    b.edge=area(b,0,0,3,62,{1,1,1})
    b.preview=T.New(b,6,5,78,52)
    b.title=label(b,90,9,178,22,"body")
    b.sub=label(b,90,31,178,19,"tiny","LEFT",api.Colors().LABEL)
    b:Hide()
    return b
end

local function inspector(p)
    local d=panel(p,0,0,inner,402)
    d.rows={}
    for i=1,B.listSize do d.rows[i]=makeListRow(d,i) end
    local right=panel(d,286,0,560,402)
    area(right,0,0,560,402,{.39,.33,.23},.7)
    backdrop(right,1,1,558,400)
    d.title=label(right,19,12,299,27,"title")
    d.name=label(right,20,39,200,19,"body","LEFT",api.Colors().LABEL)
    d.share=button(right,228,35,90,24,"Share",function()
        local s=state()
        local item=s and s.selected and s.items[s.selected]
        if item then B.Share({item},item.label) end
    end,"Share this look as a Snippet code")
    d.grid=button(right,420,5,122,26,"Back to grid",B.Grid)
    d.similar=button(right,324,5,90,26,"Same part",B.Similar,"Compare this component across sources")
    d.pick=button(right,324,35,90,24,"Pick",function() B.Check(state().selected) end)
    d.lock=button(right,420,35,122,24,"Lock",B.Lock)
    d.preview=T.New(right,16,64,528,216)
    area(right,1,287,558,114,{.044,.043,.05},.96,"ARTWORK")
    d.caption=label(right,20,296,184,22,"small","LEFT",api.Colors().LABEL)
    d.caption:SetText("Sample preview")
    d.context=button(right,20,295,187,25,"Compare on my frame",function()
        local s=state()
        s.isolated=not s.isolated
        B.Draw()
    end,"Compare this bar on your draft's frame","Both are sample illustrations at the same fill level.")
    d.source=button(right,213,295,104,25,"Source look",function() B.SetTheme(true) end,
        "Use the source's local colors and textures")
    d.theme=button(right,321,295,98,25,"My theme",function() B.SetTheme(false) end,
        "Use your draft's inherited colors and textures")
    d.amount=button(right,425,295,115,25,"",function()
        local s=state()
        s.fill=s.fill==.72 and .35 or s.fill==.35 and 1 or .72
        B.Draw()
    end,"Change the sample fill")
    d.facts={}
    for i=1,4 do
        local x,y=20+((i-1)%2)*263,330+math.floor((i-1)/2)*27
        d.facts[i]={label(right,x,y,86,22,"small","LEFT",api.Colors().LABEL),
            label(right,x+87,y,172,22,"body")}
    end
    d:Hide()
    return d
end

local function filterBar(a)
    a.draft=button(a,215,10,145,28,"",B.Drafts,"Switch drafts",
        "Picks, Collection and imports stay the same in every draft.")
    local tabNames={{"draft","Current HUD",104},{"imports","Imported",99},{"kept","Collection",104}}
    a.tabs={}
    local x=20
    for _,entry in ipairs(tabNames) do
        local id=entry[1]
        local tab=U.place(api.Tab(a,entry[2]),x,48,entry[3],32)
        tab:SetScript("OnClick",function() B.Tab(id) end)
        a.tabs[id]=tab
        x=x+entry[3]+5
    end
    a.source=button(a,342,49,195,28,"",B.Sources,"Filter by imported profile")
    a.drop=button(a,541,49,28,28,"x",B.Drop,"Close this import")
    a.drop.detail="Release the imported looks. Kept pieces and draft edits stay."
    a.search=U.place(api.Input(a,{search=true,hint="Search looks",height=26,maxLetters=48,
        onChange=function(query) B.Find(query) end}),595,50,260,26)
    a.search:SetScript("OnEscapePressed",function(self)
        self:SetText("")
        self:ClearFocus()
        B.Find("")
    end)
    a.search:HookScript("OnHide",function(self) self:ClearFocus() end)
    a.cats={}
    for i,def in ipairs(categories) do
        local id=def[1]
        local c=button(a,20+(i-1)*106,92,102,36,"",function() B.Group(id) end)
        c.image=icon(c,def[3],11,8,20,api.Colors().LABEL)
        c.caption=label(c,37,0,64,36,"body")
        c.caption:SetText(def[2])
        c.line=area(c,0,34,102,2,{api.Accent()},.95,"OVERLAY")
        a.cats[id]=c
    end
end

function B.Mount(w)
    local a=CreateFrame("Frame",nil,w.root)
    a:Hide()
    w.browser=a
    a:SetFrameLevel(w.picker:GetFrameLevel()+9)
    a:SetSize(W,H)
    a:SetPoint("CENTER",UIParent,"CENTER",0,0)
    a:SetMovable(true)
    a:SetClampedToScreen(true)
    a:EnableMouse(true)
    a:EnableMouseWheel(true)
    a:RegisterForDrag("LeftButton")
    a:SetScript("OnDragStart",function(self) self:StartMoving() end)
    a:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    -- After the drag handlers: SetScript would drop the spot's save hook.
    U.remember(a,"browser",function(f) f:SetPoint("CENTER",UIParent,"CENTER",0,0) end)
    a:SetScript("OnHide",function(self) self:StopMovingOrSizing() end)
    a:SetScript("OnMouseWheel",function(_,d) B.Page(d>0 and -1 or 1) end)
    a:SetScript("OnShow",function(self)
        self:SetScale(math.min(1,(UIParent:GetWidth()-24)/W,(UIParent:GetHeight()-24)/H))
        self.restoreSpot()
    end)
    api.Skin(a,{window=true})
    U.accentEdge(a)
    icon(a,"ui-micro-collections",20,13,23,{api.Accent()})
    label(a,51,8,160,32,"title"):SetText("Snippet Gallery")
    a.sharePicks=button(a,365,10,86,28,"Share picks",function()
        local items=G.Tray().items
        B.Share(items,#items==1 and items[1].label or (#items.." looks"))
    end,"Share your picks as one Snippet code")
    a.tray=button(a,456,10,120,28,"Picked  0",function() B.Picks(false) end,
        "Review picks","Choose versions, unpick pieces or clear the selection.")
    a.hud=button(a,584,10,104,28,"Design Mode",B.Design,"Return to your HUD")
    a.import=makeMain(a,696,10,136,28,"Import profile",B.Import)
    a.close=api.Close(a,S.Close,20)
    a.close:SetPoint("TOPRIGHT",a,"TOPRIGHT",-15,-14)
    area(a,20,81,inner,1,{1,1,1},.088)
    filterBar(a)
    local stage=panel(a,20,top,inner,402)
    a.grid=panel(stage,0,0,inner,402)
    a.cards={}
    for i=1,B.gridSize do a.cards[i]=card(a.grid,i) end
    a.inspect=inspector(stage)
    a.empty=panel(stage,0,0,inner,402)
    icon(a.empty,"ui-micro-collections",402,114,42,api.Colors().LABEL)
    a.empty.head=label(a.empty,30,175,786,29,"title","CENTER")
    a.empty.desc=label(a.empty,30,210,786,25,"body","CENTER",api.Colors().LABEL)
    a.empty.action=makeMain(a.empty,336,252,174,32,"",function()
        local s=state()
        if s.job then return B.Cancel() end
        if s.query~="" or s.group~="all" then
            s.query=""
            return B.Group("all")
        elseif s.tab=="kept" then return B.Tab(#G.imports>0 and "imports" or "draft") end
        B.Import()
    end)
    a.empty:Hide()
    area(a,20,558,inner,1,{1,1,1},.09)
    a.status=label(a,20,567,294,20,"body")
    a.detail=label(a,20,591,296,20,"small","LEFT",api.Colors().LABEL)
    a.clearPicks=button(a,206,573,104,34,"Clear picks",function() B.ClearPicks() end,"Unpick every look")
    a.prev=button(a,319,574,34,32,"<",function() B.Page(-1) end,"Previous page")
    a.page=label(a,355,574,108,32,"body","CENTER")
    a.next=button(a,465,574,34,32,">",function() B.Page(1) end,"Next page")
    a.keep=button(a,538,573,142,34,"Keep",function() B.Keep(true) end)
    a.primary=makeMain(a,688,573,178,34,"Inspect",function()
        local s=state()
        if s.selected then B.HUD()
        elseif s.count>0 then B.Keep(false)
        else B.Select((s.page-1)*s.perPage+1) end
    end)
    local ask=CreateFrame("Frame",nil,a)
    ask:SetAllPoints()
    ask:SetFrameLevel(a:GetFrameLevel()+30)
    ask:EnableMouse(true)
    ask:EnableMouseWheel(true)
    ask:SetScript("OnMouseWheel",function() end)
    U.box(ask,"BACKGROUND",0,0,0,.55):SetAllPoints()
    local card=panel(ask,(W-400)/2,170,400,210)
    api.Skin(card,{bgAlpha=.98})
    card.title=label(card,20,16,360,27,"head")
    card.hint=label(card,20,45,360,44,"body","LEFT",api.Colors().LABEL)
    card.hint:SetWordWrap(true)
    local box=U.place(CreateFrame("EditBox",nil,card),20,96,360,34)
    box:SetFontObject("GameFontHighlight")
    box:SetAutoFocus(false)
    box:SetTextInsets(9,9,0,0)
    box:SetMaxLetters(S.Library.limit)
    U.box(box,"BACKGROUND",1,1,1,.085):SetAllPoints()
    box:SetScript("OnEnterPressed",function() B.Confirm() end)
    box:SetScript("OnEscapePressed",function() B.CancelAsk() end)
    box:SetScript("OnHide",function(self) self:ClearFocus() end)
    card.error=label(card,20,134,360,20,"small","LEFT",api.Colors().WARN)
    card.cancel=button(card,184,160,90,32,"Cancel",function() B.CancelAsk() end)
    card.ok=makeMain(card,280,160,100,32,"",function() B.Confirm() end)
    ask.card,ask.input=card,box
    ask:Hide()
    a.ask=ask

    local share=CreateFrame("Frame",nil,a)
    share:SetAllPoints()
    share:SetFrameLevel(a:GetFrameLevel()+30)
    share:EnableMouse(true)
    share:EnableMouseWheel(true)
    share:SetScript("OnMouseWheel",function() end)
    U.box(share,"BACKGROUND",0,0,0,.55):SetAllPoints()
    local sc=panel(share,(W-520)/2,140,520,290)
    api.Skin(sc,{bgAlpha=.98})
    sc.head=label(sc,20,16,480,27,"head")
    sc.head:SetText("Share as a Snippet code")
    label(sc,20,50,80,24,"small","LEFT",api.Colors().LABEL):SetText("Name")
    local function box(y,h)
        local e=U.place(CreateFrame("EditBox",nil,sc),100,y,400,h)
        e:SetFontObject("GameFontHighlight")
        e:SetAutoFocus(false)
        e:SetTextInsets(9,9,0,0)
        U.box(e,"BACKGROUND",1,1,1,.085):SetAllPoints()
        e:SetScript("OnHide",function(self) self:ClearFocus() end)
        e:SetScript("OnEscapePressed",function() B.CloseShare() end)
        return e
    end
    share.title=box(46,32)
    share.title:SetMaxLetters(80)
    share.title:SetScript("OnTextChanged",function(self,user) if user then B.ShareUpdate(self:GetText()) end end)
    share.title:SetScript("OnEnterPressed",function() share.code:SetFocus() share.code:HighlightText() end)
    sc.credit=button(sc,100,86,400,28,"",function() B.ShareCredit() end,"Put your character's name on the code",
        "Off by default. Nothing about you is in a code unless you turn this on.")
    label(sc,20,130,80,24,"small","LEFT",api.Colors().LABEL):SetText("Code")
    share.code=box(126,32)
    share.code:SetMaxLetters(0)
    -- Read only: typing puts the code back, still selected for Ctrl+C.
    share.code:SetScript("OnTextChanged",function(self,user)
        local st=state()
        if user and st and st.share and st.share.code then
            self:SetText(st.share.code)
            self:HighlightText()
        end
    end)
    share.code:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
    sc.hint=label(sc,100,164,400,40,"small","LEFT",api.Colors().LABEL)
    sc.hint:SetWordWrap(true)
    sc.close=makeMain(sc,400,240,100,32,"Done",function() B.CloseShare() end)
    sc.select=button(sc,294,240,100,32,"Select code",function() share.code:SetFocus() share.code:HighlightText() end)
    share.card=sc
    share:Hide()
    a.share=share
    a.tryPicked=button(a,538,573,142,34,"Try picked",function() B.Picks(true) end,
        "Try these looks together on your HUD","You can keep copies separately or use the mix in your draft.")
end

local function textButton(b,caption)
    b.text:SetText(caption)
end
function B.Progress(s)
    local a=S.window.browser
    local job=s.job
    a.empty.desc:SetText("Reading Daylight settings     "..(job.at-1).." / "..#job.targets)
end

local function empty(a,s)
    local e=a.empty
    if s.job then
        e.head:SetText(s.job.mine and "Preparing draft previews" or "Preparing imported looks")
        B.Progress(s)
        textButton(e.action,"Cancel")
    elseif s.query~="" or s.group~="all" then
        e.head:SetText("No matching looks")
        e.desc:SetText("Try a different component or profile name.")
        textButton(e.action,"Clear filters")
    elseif s.tab=="kept" and s.storageIssue then
        e.head:SetText("Collection unavailable")
        e.desc:SetText(s.storageIssue)
        textButton(e.action,#G.imports>0 and "Browse imports" or "Browse current HUD")
    elseif s.tab=="kept" then
        e.head:SetText("Your Collection is empty")
        e.desc:SetText("Pick the looks you like, then keep them for every character.")
        textButton(e.action,#G.imports>0 and "Browse imports" or "Browse current HUD")
    else
        e.head:SetText(s.warning and "Preview unavailable" or "Open a Daylight profile")
        e.desc:SetText(s.warning and s.note or "Choose Copy profile on daylightui.com/profiles, then paste the code here.")
        textButton(e.action,"Import profile")
    end
end
-- Creator text comes from a pasted code. It passed the code's display
-- checks, and is only ever shown as plain text.
local function credit(item)
    if not item.by then return end
    return "by "..item.by..(item.remix and ("  ·  remix of "..item.remix) or "")
end
B.Credit=credit
local function caption(s,item)
    if s.tab~="draft" and item.by then return credit(item) end
    local f=T.Facts(item,true)[1]
    local first=f and (f[1].."   "..f[2]) or ""
    if s.tab=="draft" or s.doc or s.same then return first end
    return item.name
end

local function updateCard(b,s,index,small)
    local item=s.items[index]
    b.index=item and index or nil
    b:SetShown(item~=nil)
    if not item then b.visual=nil return end
    local k=B.Key(item)
    local on=small and index==s.selected or s.checked[k]
    local saved=s.saved[k]
    local id=k.."|"..s.tab.."|"..(s.source or "")..(s.same and "same" or "")
    if b.visual~=id then
        b.visual=id
        U.fit(b.title,s.same and item.name or item.label,small and 178 or 186)
        b.caption=caption(s,item)
        b.tip=item.label
        b.detail=item.name
        b.painted=T.Paint(b.preview,item,true,.72)
    end
    -- Credit always shows. "In your draft" joins it, or stands alone in the accent.
    local using=B.InDraft(s,item)
    local who=s.tab~="draft" and credit(item)
    local text=who and using and (who.."  ·  In your draft") or using and "In your draft" or b.caption
    U.fit(b.sub,text,small and 178 or 186)
    U.ink(b.sub,using and not who and {api.Accent()} or api.Colors().LABEL)
    local locked=G.Locked(item)
    b.note=locked and (s.tab=="draft" and "Locked in this draft." or "Locked in this draft. Try picked skips it.")
        or not small and "Click to inspect this look." or nil
    ink(b.title,on)
    if small then
        selectButton(b,on)
        b.edge:SetShown(index==s.selected)
        api.PaintAccent(b.edge)
    else
        mark(b,on,saved)
        b.pick:Show()
        b.kept:SetShown(not not saved)
        b.locked:SetShown(not not locked)
        b.pick.tip=on and "Unpick this look" or "Pick to try or keep"
        b.pick.plus:SetShown(not on)
        b.pick.tick:SetShown(not not on)
        selectButton(b.pick,on)
    end
end

function B.Clear()
    local a=S.window.browser
    for _,list in ipairs({a.cards,a.inspect.rows}) do
        for _,row in ipairs(list) do
            row.index,row.tip,row.detail,row.visual=nil,nil,nil,nil
            row:Hide()
        end
    end
    a.inspect.visual=nil
    a:SetScript("OnUpdate",nil)
    a.search:ClearFocus()
end

local function compare(d,s,item)
    local allowed=s.tab~="draft" and (item.slot=="health" or item.slot=="power")
    local owner=item.family.."/"..item.key
    if allowed and not s.isolated then
        if not s.context or s.context.owner~=owner then
            local t=S.DraftTarget(item)
            s.context={owner=owner,doc=t and G.Snapshot(t)}
        end
        allowed=T.Context(d.preview,s.context.doc,item,s.sourceLook,s.fill)
    end
    d.comparing=allowed and not s.isolated
    d.context:SetShown(not not allowed)
    d.context.label:SetText(d.comparing and "Show bar alone" or "Compare on my frame")
    d.caption:SetShown(not allowed)
    d.painted=d.comparing or T.Paint(d.preview,item,s.sourceLook,s.fill)
end

local function inspect(a,s,offset)
    local d=a.inspect
    for i,b in ipairs(d.rows) do updateCard(b,s,i+offset,true) end
    local item=s.items[s.selected]
    local k=B.Key(item)
    local saved=s.saved[k]
    U.fit(d.title,item.label,299)
    U.fit(d.name,item.by and (item.name.."   "..credit(item)) or item.name,200)
    d.similar:SetShown(not s.same and not s.only and s.tab~="draft" and (s.tab=="kept" or #G.imports>1))
    local lock=G.Locked(item)
    d.lock.label:SetText(lock and "Unlock" or "Lock part")
    d.lock.tip=lock and "Unlock "..G.LockLabel(lock) or "Lock "..item.label.." in this draft"
    d.lock.detail="Locked components keep their current draft settings during trials and edits."
    d.lock:SetEnabled(not S.session.invalid)
    selectButton(d.lock,lock)
    d.pick.label:SetText(s.checked[k] and "Picked" or "+ Pick")
    d.pick.tip=s.checked[k] and "Remove from picks" or "Try this look with other components"
    selectButton(d.pick,s.checked[k])
    compare(d,s,item)
    local choice=s.tab~="draft" and G.SampleChoice(item)
    d.source:SetShown(choice)
    d.theme:SetShown(choice)
    selectButton(d.source,s.sourceLook)
    selectButton(d.theme,not s.sourceLook)
    local group=T.Group(item)
    d.amount:SetShown(group=="health" or group=="power" or group=="cast" or group=="frames"
        or item.family=="meter" or item.key=="xp" or item.key=="rep" or item.key=="flight"
        or item.key=="druid" or item.key=="combo")
    d.amount.label:SetText("Fill   "..math.floor(s.fill*100+.5).."%")
    local facts=T.Facts(item,s.sourceLook)
    for i,f in ipairs(d.facts) do
        f[1]:SetText(facts[i] and facts[i][1] or "")
        f[2]:SetText(facts[i] and tostring(facts[i][2]) or "")
    end
    local remove=s.tab=="kept"
    a.keep:SetEnabled(not s.storageIssue and (remove or not saved))
    a.keep.label:SetText(s.storageIssue and "Unavailable" or remove and (s.removing==k and "Confirm removal" or "Remove") or saved and "Kept" or "Keep")
    a.keep.tip=remove and "Remove this saved copy" or "Keep this look across characters"
    selectButton(a.keep,not remove and saved)
    textButton(a.primary,s.tab=="draft" and "Edit component" or "Try on HUD")
    a.primary:SetEnabled(s.tab=="draft" or not (S.session.conflict or lock))
end

local asks={
    new={"New draft","Start from your saved Daylight profile. Your current draft stays in the list.","Create"},
    duplicate={"Duplicate draft","Keep both versions and continue editing the copy.","Duplicate"},
    rename={"Rename draft","Only this draft's name changes.","Rename"},
    delete={"Delete draft?","This removes the draft and all its edits. Your saved profile stays unchanged.","Delete draft"},
    profile={"Save as new profile","Writes this draft into a new Daylight profile. Your current profile stays as it is.","Save profile"},
}
local function drawAsk(a,s)
    local ask,info=a.ask,asks[s.ask]
    ask:SetShown(info~=nil)
    if not info then return end
    local c=ask.card
    c.title:SetText(info[1].."   /   "..S.session.draft.name)
    c.hint:SetText(info[2])
    c.ok.text:SetText(info[3])
    ask.input:SetShown(s.ask~="delete")
    c.error:SetText(s.askError or "")
end

local function drawShare(a,s)
    local share,sh=a.share,s.share
    share:SetShown(sh~=nil)
    if not sh then return end
    local c=share.card
    local mine=B.Me()
    local label=not mine and "Credit: unavailable"
        or sh.credit and ("Credit me:  "..mine.."   (on)") or "Credit me:  off"
    if sh.remix then label=label.."   ·   remix of "..sh.remix end
    U.fit(c.credit.label,label,388)
    selectButton(c.credit,sh.credit and mine~=nil)
    c.credit:SetEnabled(mine~=nil)
    if share.code:GetText()~=(sh.code or "") then share.code:SetText(sh.code or "") end
    if sh.error then
        c.hint:SetText(sh.error)
        U.ink(c.hint,api.Colors().WARN)
    else
        local n=#sh.code
        c.hint:SetText(n<=2000 and ("Press Ctrl+C to copy. "..n.." characters, fits one Discord message.")
            or ("Press Ctrl+C to copy. "..n.." characters, longer than one Discord message, so share it as a text file."))
        U.ink(c.hint,api.Colors().LABEL)
    end
end

function B.Draw()
    local s,a=state(),S.window.browser
    if not s then return end
    local busy=s.job~=nil
    drawAsk(a,s)
    drawShare(a,s)
    a.sharePicks:SetShown(#G.Tray().items>0)
    local clearing=not busy and #G.Tray().items>0
    a.clearPicks:SetShown(clearing)
    -- Leave room for Clear picks beside the pick count.
    a.status:SetWidth(clearing and 180 or 294)
    a.detail:SetWidth(clearing and 180 or 296)
    a.sharePicks:SetEnabled(not busy)
    local tray=G.Tray()
    s.checked,s.count=tray.checked,#tray.items
    a.tray.label:SetText("Picked  "..s.count)
    a.tray:SetEnabled(not busy and s.count>0)
    selectButton(a.tray,s.count>0)
    U.fit(a.draft.label,"Draft  /  "..S.session.draft.name.."   v",133)
    a.draft:SetEnabled(not busy and not S.session.badBook)
    a.draft.tip="Switch, add or rename drafts"
    for id,tab in pairs(a.tabs) do tab.Pick(s.tab==id) tab:SetEnabled(not busy) end
    for id,b in pairs(a.cats) do
        local on=s.group==id
        b:SetEnabled(not busy)
        selectButton(b,on)
        b.line:SetShown(on)
        ink(b.caption,on)
        local c=on and {api.Accent()} or api.Colors().LABEL
        b.image:SetVertexColor(c[1],c[2],c[3])
    end
    if a.search:GetText()~=s.query then a.search:SetText(s.query) end
    a.search:SetShown(not busy)
    a.source:SetShown(not busy and s.tab=="imports" and #G.imports>0)
    a.drop:SetShown(not busy and s.tab=="imports" and (s.doc~=nil or #G.imports==1))
    a.source:SetEnabled(#G.imports>1 or s.source~=nil)
    U.fit(a.source.label,(s.doc and s.doc.name or "All imports").."   v",184)
    a.import:SetEnabled(not busy)
    a.hud:SetEnabled(not busy)
    local none=busy or #s.items==0
    local detail=s.selected~=nil
    a.grid:SetShown(not none and not detail)
    a.inspect:SetShown(not none and detail)
    a.empty:SetShown(none)
    a.keep:SetShown(not none and detail)
    local picking=not busy and not detail and s.count>0
    a.tryPicked:SetShown(picking)
    a.tryPicked:SetEnabled(not S.session.conflict)
    a.primary:SetShown(not none or picking)
    if picking then
        local missing=0
        for _,item in ipairs(tray.items) do if not s.saved[B.Key(item)] then missing=missing+1 end end
        textButton(a.primary,missing>0 and ("Keep "..missing.." in Collection") or "In Collection")
        a.primary:SetEnabled(missing>0 and not s.storageIssue)
    end
    a.prev:SetShown(not none)
    a.page:SetShown(not none)
    a.next:SetShown(not none)
    if none then
        empty(a,s)
        a.status:SetText(picking and (s.count.." picked off screen") or "")
        a.detail:SetText(busy and "Your HUD stays unchanged." or "")
        return
    end
    local offset=(s.page-1)*s.perPage
    if detail then inspect(a,s,offset)
    else
        for i,b in ipairs(a.cards) do updateCard(b,s,i+offset,false) end
        if not picking then textButton(a.primary,"Inspect") a.primary:SetEnabled(true) end
    end
    a.prev:SetEnabled(s.page>1)
    a.next:SetEnabled(s.page<s.pages)
    a.page:SetText("Page "..s.page.." / "..s.pages)
    local total=#s.items
    local count=total..(total==1 and " look" or " looks")
    local hidden=s.count
    if hidden>0 then
        for _,item in ipairs(s.items) do if s.checked[B.Key(item)] then hidden=hidden-1 end end
    end
    local picked=s.count.." picked"..(hidden>0 and ("  ("..hidden.." filtered out)") or "")
    a.status:SetText(s.note or s.storageIssue and "Collection unavailable" or (s.count>0 and picked or count))
    U.ink(a.status,(s.warning or s.storageIssue) and api.Colors().WARN or api.Colors().VALUE)
    local chosen=detail and s.items[s.selected]
    a.detail:SetText(detail and (G.Locked(chosen) and "Locked in your draft."
        or B.InDraft(s,chosen) and "Already in your draft." or "Sample only. Positions stay yours.")
        or picking and "Click Picked to review versions." or "Click to inspect. Use + to pick several.")
end
