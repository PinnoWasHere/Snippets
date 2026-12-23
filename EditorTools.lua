-- Navigation remembers paths only. The live view supplies current row order,
-- choices and visibility every time the player comes back to a component.
local _,S=...
local U,G,C,api=S.UI,S.Gallery,S.Styles,S.api
if not C then return end
local E={perPage=4}
S.EditorTools=E

-- Design Mode is only a selection on the live HUD. Opening it costs no
-- settings scan. We build a full Quick Edit view only on an explicit edit.
local D={}
S.Design=D

local function ready()
    if not S.session or S.Blocked() or not S.CheckDraft() then S.Close() return false end
    return true
end

function D.Status(text,warn)
    local w=S.window
    local status=w.feedback
    if not text then status:Hide() return end
    U.fit(w.help,text,418)
    U.ink(w.help,warn and api.Colors().WARN or api.Colors().TEXT)
    status.age=warn and 5 or 2.8
    status:Show()
end

-- A trial is neither a draft step nor an implicit acceptance. Every route
-- away from a selection (including the slash commands) goes through here.
local function endLook(f)
    if not f or not f.report then return true end
    local report=f.report
    f.report=nil
    if S.session and S.session.comparison==report then
        local ok,why=S.EndComparison()
        if not ok then S.Close() S.Say(why or "Could not restore the draft.") return false end
    end
    return true
end

function D.Clear(closing)
    local w=S.window
    local f=S.focus
    S.focus=nil
    if w then
        w.toolsHidden=nil
        w.root:SetAlpha(1)
        w.palette:Hide()
        w.selection:Hide()
        w.feedback:Hide()
        w.outline:Hide()
        w.root.hoverX=nil
    end
    return closing or endLook(f)
end

local function matches(f,item)
    return f.target.family==item.target.family and f.target.key==item.target.key and f.part==item.part
        and (not f.precise or f.target.unit==item.target.unit)
end
D.Matches=matches

local function collect(d)
    local list,seen={},{}
    -- List each source once even if an open import was also kept.
    for _,kept in ipairs({false,true}) do
        local items=G.List(d,kept)
        for _,item in ipairs(items) do
            local key=G.Key(item)
            if not seen[key] then
                list[#list+1]=item
                seen[key]=#list
            end
        end
    end
    return list,seen
end

function D.Select(hit,dest,source)
    if not hit or not ready() then return end
    if not D.Clear() then return end
    local d=dest or G.EditorPart(hit.target,hit.part)
    local items,seen=collect(d)
    local f={target=hit.target,part=hit.part,dest=d,items=items,source=S.session.themes[d.id]~=false,
        index=source and seen[G.Key(source)], box=hit.l and hit or nil,precise=not dest}
    S.focus=f
    S.window.palette:Show()
    D.Track(0,true)
    if f.index then return D.Try(f.index) end
    S.Menus.notice(S.window)
end

local function sameBox(a,b)
    return a==b or a and b and a.l==b.l and a.r==b.r and a.t==b.t and a.b==b.b
end

function D.Track(dt,first)
    local f,w=S.focus,S.window
    if not f or w.toolsHidden then return end
    f.scan=(f.scan or 0)-dt
    if f.scan>0 and not first then return end
    f.scan=.32
    local rect=first and f.box or S.SelectionBounds(f)
    local old,ring=f.box,w.selection
    if not first and not f.waiting and sameBox(old,rect) and (not rect or sameBox(old.owner,rect.owner)) then
        return
    end
    f.box=rect
    if rect then
        local k=UIParent:GetEffectiveScale()
        ring:ClearAllPoints()
        ring.Fit((rect.r-rect.l)/k+8,(rect.t-rect.b)/k+8)
        ring:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",rect.l/k-4,rect.b/k-4)
        ring:Show()
    else
        ring:Hide()
    end
    -- A look may resize the frame. Don't slide the controls out from under
    -- a player who is paging through candidates.
    f.waiting=not first and not f.pinned and w.palette:IsMouseOver()
    if not f.pinned and not f.waiting then S.PlacePalette(w,rect) end
    if not first and (rect==nil)~=(old==nil) then S.Menus.notice(w) end
end

function D.Pick(hit)
    if not hit then
        if S.focus and D.Clear() then S.Menus.notice(S.window) end
        return
    end
    if S.focus and matches(S.focus,hit) then
        if S.focus.index then return D.Compare() end
        return D.Edit()
    end
    D.Select(hit)
end

function D.Try(index)
    local f=S.focus
    if not f or not ready() or S.session.conflict or G.Locked(f.dest) then return end
    local item=f.items[index]
    if not item then return end
    -- The comparison engine restores the previous candidate inside the
    -- same Daylight batch. Never repaint on hover or while moving the mouse.
    local ok,report=G.Preview({item},f.source,true)
    if not ok then
        if not endLook(f) then return end
        f.index=nil
        D.Status(report,true)
    else
        f.index,f.report=index,report
        f.choice=report.choice
        D.Status(report.skipped>0 and (report.skipped.." unavailable. "..(report.reason or "")) or nil,true)
    end
    f.scan=0
    S.Menus.notice(S.window)
end

function D.Step(delta)
    local f=S.focus
    if not f or #f.items==0 then return end
    local start=f.index or f.last or (delta>0 and 0 or 1)
    D.Try((start+delta-1)%#f.items+1)
end

function D.Compare()
    local f=S.focus
    if not f or not f.index or not ready() then return end
    if not f.report then return D.Try(f.index) end
    if not endLook(f) then return end
    D.Status(nil)
    f.scan=0
    S.Menus.notice(S.window)
end

function D.Theme()
    local f=S.focus
    if not f or not f.choice or not f.index or not ready() then return end
    f.source=not f.source
    S.session.themes[f.dest.id]=f.source
    G.PickTheme(f.items[f.index],f.source)
    if f.report then D.Try(f.index) else S.Menus.notice(S.window) end
end

local function reset(f)
    f.last,f.index,f.report,f.scan=f.index,nil,nil,0
    S.Menus.notice(S.window)
end

function D.Use()
    local f=S.focus
    if not f or not f.report or not ready() or f.report.count==0 then return end
    local ok,why=S.AdoptLook(f.report)
    if ok or not S.session.comparison then reset(f) end
    D.Status(why,not ok)
end

function D.Cancel()
    local f=S.focus
    if f and f.index then
        if endLook(f) then reset(f) D.Status(nil) end
    elseif D.Clear() and S.session then S.Menus.notice(S.window) end
end

function D.Edit(tool)
    local f=S.focus
    if not f or not ready() or f.index then return end
    local b=f.box or {}
    S.pendingTool=tool
    S.ShowHit({target=f.target,part=f.part,l=b.l,r=b.r,b=b.b,t=b.t})
    S.pendingTool=nil
end

function D.Lock()
    local f=S.focus
    if not f or f.index or not ready() then return end
    local lock=G.Locked(f.dest)
    local ok,why=G.ToggleLock(lock and {id=lock} or f.dest)
    S.Menus.notice(S.window)
    D.Status(why,not ok)
end

function D.History(redo)
    if not ready() then return end
    local f=S.focus
    if f and f.index then D.Cancel() end
    if not S.session then return end
    local ok,why=S.Rewind(redo)
    S.Menus.notice(S.window)
    D.Status(why,not ok)
end

function D.Changed()
    S.dirty=nil
    if S.focus and S.focus.index then D.Cancel() end
    if not S.session then return end
    S.Menus.notice(S.window)
    D.Status(S.session.conflict or "Daylight changed. Try the look again.",true)
end

local function id(v)
    return v.target.family.."/"..v.target.key.."/"..v.part
end

function E.Remember(v)
    if not v or v.placeholder or not v.groups[v.part] then return end
    local rows=S.PartRows(v)
    local first=(S.page-1)*S.rowCount+1
    local row=rows[first]
    if row and row.heading then row=rows[first+1] end
    if row and row.path then S.session.bookmarks[id(v)]=v.highlight or row.path end
end

function E.Locate(v,path)
    v.highlight=nil
    local wanted=path or S.session.bookmarks[id(v)]
    S.page=1
    if not wanted then return true end
    for i,row in ipairs(S.PartRows(v)) do
        if row.path==wanted then
            S.page=math.ceil(i/S.rowCount)
            v.highlight=path
            return true
        end
    end
    return false
end

function E.Jump(option)
    local v=S.view
    if not v or not option then return end
    S.sub=nil
    v.part=option.part
    -- Basic reveals a non-essential row once it is found.
    v.revealed=v.revealed or {}
    v.revealed[option.path]=true
    E.Locate(v,option.path)
    S.Render()
end

function E.Find(text)
    local v=S.view
    if not v or v.placeholder or S.sub and not S.sub.find then return end
    local query=text:lower():match("^%s*(.-)%s*$")
    if query=="" then
        if S.sub then S.sub=nil S.Render() end
        return
    end
    local results={}
    for _,group in ipairs(v.menu) do
        for _,row in ipairs(v.groups[group.key]) do
            local label=group.text.." / "..row.label
            if S.Mode()=="basic" and not S.Essential(row) then label=label.."   (Advanced)" end
            local haystack=(label.." "..row.path):lower()
            local match=true
            for term in query:gmatch("%S+") do
                if not haystack:find(term,1,true) then match=false break end
            end
            if match then
                results[#results+1]={key=row.path,path=row.path,part=group.key,text=label}
            end
        end
    end
    S.sub={find=true,query=text,options=results,title=#results==1 and "1 result" or #results.." results",page=1}
    S.Render()
end

local function destination()
    local v=S.view
    if v and v.target and not v.placeholder then return G.EditorPart(v.target,v.part) end
end

function E.Lock()
    local d=destination()
    if not d then return end
    local lock=G.Locked(d)
    local ok,why=G.ToggleLock(lock and {id=lock} or d)
    S.Render()
    S.Message(why,not ok)
end

-- A clipboard trial borrows the same guarded comparison as a gallery tile.
-- Always unwind it before changing owner, sampling or leaving this tool.
function E.EndTrial()
    local sub=S.sub
    if sub and sub.styles and sub.report then
        sub.report,sub.selected=nil,nil
        return S.EndComparison()
    end
    return true
end

function E.Clipboard(copy,previous)
    local d=destination()
    if not d then return end
    local ok,why=E.EndTrial()
    if not ok then S.Refresh() return end
    if copy then ok,why=C.Copy(S.view.target,d) end
    local items,issue=C.Items()
    -- Surface compatible choices on page one without changing the
    -- chronological order used for eviction from the account clipboard.
    local options,other={},{}
    for _,item in ipairs(items) do
        local list=C.Compatible(item,d) and options or other
        list[#list+1]=item
    end
    local title="Style clipboard  /  "..#items
    if #other>0 then title="Styles  /  "..#options.." matching  /  "..#items.." total" end
    for _,item in ipairs(other) do options[#options+1]=item end
    S.sub={styles=true,title=title,options=options,dest=d,
        page=previous or 1,info=issue or why,warning=issue or not ok}
    S.Render()
end

function E.Try(item)
    local sub=S.sub
    if not sub or not sub.styles or not item then return end
    sub.removing=nil
    if sub.selected==item then
        E.EndTrial()
        sub.info,sub.warning="Showing your draft.",nil
    else
        local ok,result=C.Try(item,S.view.target,sub.dest)
        sub.report,sub.selected=nil,nil
        if ok then
            sub.report,sub.selected=result,item
            sub.info=result.count==0 and "This style already matches or is unavailable."
                or result.count.." style changes. Size and position stay yours."
            if result.skipped>0 then sub.info=sub.info.." "..result.skipped.." unavailable." end
            sub.warning=result.skipped>0
        else sub.info,sub.warning=result,true end
    end
    S.Render()
end

function E.UseStyle()
    local sub=S.sub
    if not sub or not sub.styles or not sub.report or sub.report.count==0 then return end
    local ok,why=S.AdoptLook(sub.report)
    if ok then
        sub.report=nil
        if S.Refresh() then S.Message(why) end
    else
        if not S.session.comparison then sub.report,sub.selected=nil,nil end
        sub.info,sub.warning=why,true
        S.Render()
    end
end

local function remove(item)
    local sub=S.sub
    if not sub or not sub.styles or not item then return end
    if sub.removing==item then
        E.EndTrial()
        local ok,why=C.Remove(item)
        E.Clipboard(false,sub.page)
        S.sub.info,S.sub.warning=why,not ok
    else
        sub.removing=item
        sub.info,sub.warning="Click again to forget this style on every character.",true
    end
    S.Render()
end

local function button(p,x,y,w,h,title,action,tip)
    local b=U.place(U.button(p,title,action),x,y,w,h)
    b.tip=tip
    return b
end
local function caption(p,x,y,w,h,size,align)
    return U.place(U.text(p,size or "small",align or "LEFT"),x,y,w,h)
end

function E.Mount(w)
    local panel=w.panel
    local strip=U.place(CreateFrame("Frame",nil,panel),14,90,334,27)
    w.tools=strip
    local search=U.place(api.Input(strip,{hint="Find setting",height=26,maxLetters=48,
        onChange=function(query) if not strip.placing then E.Find(query) end end}),0,0,110,26)
    w.search=search
    search:SetScript("OnEscapePressed",function(self)
        self:ClearFocus()
        E.Find("")
    end)
    search:SetScript("OnEnterPressed",function(self)
        self:ClearFocus()
        local sub=S.sub
        if sub and sub.find then E.Jump(sub.options[(sub.page-1)*S.rowCount+1]) end
    end)
    search:HookScript("OnHide",function(self) self:ClearFocus() end)
    w.lock=button(strip,115,0,56,26,"Lock",E.Lock)
    w.eyedropper=button(strip,176,0,87,26,"Eyedropper",function() E.Clipboard(true) end)
    w.clipboard=button(strip,268,0,66,26,"Styles",function() E.Clipboard(false) end,"Style clipboard")
    w.clipboard.detail="Try the last 12 copied styles on this part. Available on all characters."
    -- Lock, Eyedropper and Styles live in the More menu; Find takes the row.
    search:SetWidth(334)
    w.lock:Hide()
    w.eyedropper:Hide()
    w.clipboard:Hide()
    w.usage=caption(panel,15,90,332,27)
    w.usage:SetText("Linked HUD parts. Some depend on the unit.")
    w.toColor=button(panel,14,376,334,32,"Return to color",S.Menus.back)
    for _,item in ipairs(w.items) do
        item.highlight=U.place(U.box(item,"BACKGROUND",.36,.94,.74,.16),0,1,338,32)
        item.highlight:Hide()
    end
    -- Reuse one group of four sample frames no matter how many times the
    -- clipboard opens. Keep it lazy for players who only use sliders.
    local p=U.place(CreateFrame("Frame",nil,panel),14,90,334,320)
    w.clip=p
    p.dest=caption(p,1,0,215,25,"body")
    p.copy=button(p,222,0,112,25,"Copy this part",function() E.Clipboard(true) end,"Copy this part's draft styling")
    p.rows={}
    for i=1,E.perPage do
        local y=32+(i-1)*52
        local row=button(p,0,y,298,48,"",function(self) E.Try(self.item) end)
        row.name=caption(row,94,3,199,22,"body")
        row.meta=caption(row,94,25,199,19)
        row.remove=button(p,302,y,32,48,"x",function() remove(row.item) end,"Forget this style")
        p.rows[i]=row
    end
    p.empty=caption(p,12,80,310,97,"body","CENTER")
    p.empty:SetWordWrap(true)
    p.empty:SetText("Click a component, then use Eyedropper to copy its style. Your last 12 styles stay here across characters.")
    p.info=caption(p,0,240,334,41,"small","CENTER")
    p.info:SetWordWrap(true)
    p.prev=button(p,0,286,26,30,"<",function() S.Turn(-1) end,"Previous styles")
    p.page=caption(p,27,286,48,30,nil,"CENTER")
    p.next=button(p,76,286,26,30,">",function() S.Turn(1) end,"Next styles")
    p.mine=button(p,108,286,93,30,"My draft",function() E.Try(S.sub.selected) end,"End the trial")
    p.use=button(p,207,286,127,30,"Use in draft",E.UseStyle,"Use this style as one reversible edit")
    p:Hide()
end

local function renderClip(p,sub)
    local d=sub.dest
    local lock=G.Locked(d)
    U.fit(p.dest,d.label,215)
    p.page:SetText(sub.page.." / "..S.pages)
    p.prev:SetEnabled(sub.page>1)
    p.next:SetEnabled(sub.page<S.pages)
    p.empty:SetShown(#sub.options==0)
    p.mine:SetEnabled(sub.report~=nil)
    p.use:SetEnabled(not not (sub.report and sub.report.count>0 and not lock))
    p.copy:SetEnabled(not S.session.conflict and not sub.report)
    local colors=api.Colors()
    for i,row in ipairs(p.rows) do
        local idx=(sub.page-1)*E.perPage+i
        local item=sub.options[idx]
        row.item=item
        row:SetShown(item~=nil)
        row.remove:SetShown(item~=nil)
        if item then
            local selected=item==sub.selected
            local fits=C.Compatible(item,d)
            U.fit(row.name,idx..".  "..item.label,199)
            row.tip="Try "..item.label
            row.detail="Preview appearance only. Confirm with Use in draft."
            row.meta:SetText(selected and "Previewing" or not fits and "Select a matching part"
                or lock and "Destination locked" or "Try on this part")
            U.ink(row.meta,selected and {api.Accent()} or colors.LABEL)
            row.bg:SetColorTexture(1,1,1,selected and .16 or .055)
            row:SetEnabled(not not (fits and not lock and not S.session.conflict))
            row.remove.label:SetText(sub.removing==item and "?" or "x")
            if not row.thumb then row.thumb=G.Sample.New(row,3,3,86,42) end
            if row.drawn~=item then
                G.Sample.Paint(row.thumb,{family=item.family,key=item.key,slot=item.slot,values=item.values,localize={}},false,.74)
                row.drawn=item
            end
        else row.drawn=nil end
    end
    p.info:SetText(sub.info or (lock and "Unlock "..G.LockLabel(lock).." first.")
        or "Click a HUD part to change destination. Choose a style to try it.")
    U.ink(p.info,sub.warning and colors.WARN or colors.LABEL)
end

function E.Render(w,sub)
    local v=S.view
    w.usage:SetShown(not not (sub and sub.uses))
    w.toColor:SetShown(not not (sub and sub.uses))
    local shown=not v.placeholder and (not sub or sub.find)
    w.tools:SetShown(not not shown)
    w.clip:SetShown(not not (sub and sub.styles))
    if sub and sub.styles then return renderClip(w.clip,sub) end
    if not shown then return end
    local query=sub and sub.query or ""
    if w.search:GetText()~=query then
        w.tools.placing=true
        w.search:SetText(query)
        w.tools.placing=nil
    end
    if sub and sub.find then
        S.Message(#sub.options==0 and "No match on this component." or "Select a result to jump to it.")
    end
    local d=destination()
    local lock=G.Locked(d)
    w.lock.tip=lock and "Unlock "..G.LockLabel(lock) or "Lock "..d.label
    w.lock.detail="Protect this part in the current draft. Unlock it before any change."
    w.lock.label:SetText(lock and "Unlock" or "Lock")
    U.ink(w.lock.label,lock and {api.Accent()} or api.Colors().VALUE)
    w.lock:SetEnabled(not S.session.invalid)
    w.eyedropper.tip="Copy style from "..d.label
    w.eyedropper.detail="Copy colors, textures and other supported styling. Keep the destination's size and position."
    w.eyedropper:SetEnabled(not S.session.conflict)
end
