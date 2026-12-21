-- A separate, read-only gallery page. Only an explicit Try on HUD leaves
-- this page to start a Daylight comparison on the actual HUD.
local _, S = ...
local G,api = S.Gallery,S.api
if not G or not G.Sample then return end
local B = { columns=4, gridSize=12, listSize=6 }
G.Browser=B

local function current() return S.gallery and S.gallery.browser end
local key=G.Key
B.Key=key
local function clear(s)
    s.note,s.warning,s.removing,s.closing=nil,nil,nil,nil
end
local function showNote(s,msg,warn)
    s.note,s.warning=msg,warn
    B.Draw()
end
local function fresh(tab)
    return { tab=tab, group="all", query="", page=1, checked={}, count=0, sourceLook=true, fill=.72 }
end
local function restart(s)
    s.page,s.selected,s.focus=1,nil,nil
    clear(s)
end
local function filter(s)
    local result, index={},nil
    local query=s.query:lower()
    for _,item in ipairs(s.all) do
        if (not s.only or s.only==item.id) and (s.group=="all" or s.group==G.Sample.Group(item)) and
            (query=="" or (item.label.." "..item.name):lower():find(query,1,true)) then
            result[#result+1]=item
            if s.focus==key(item) then index=#result end
        end
    end
    s.items=result
    s.same=#result>1
    for i=2,#result do
        if result[i].id~=result[1].id then s.same=false break end
    end
    s.selected=index
    if index then s.sourceLook=S.session.themes[result[index].id]~=false end
    if not index then s.focus=nil end
    s.perPage=index and B.listSize or B.gridSize
    s.pages=math.max(1,math.ceil(#result/s.perPage))
    s.page=index and math.ceil(index/s.perPage) or math.max(1,math.min(s.pages,s.page))
end
local function rebuild(s)
    local books,issue=G.AllKept()
    s.all,s.saved,s.doc={},{},nil
    s.storageIssue=issue
    for _,item in ipairs(books) do s.saved[key(item)]=true end
    if s.tab=="kept" then s.all=books
    elseif s.tab=="draft" then s.all=s.draft and s.draft.pieces or {}
    else
        if s.source then
            for _,doc in ipairs(G.imports) do if s.source==doc.id then s.doc=doc break end end
            if not s.doc then s.source=nil end
        end
        if s.doc then s.all=s.doc.pieces
        else
            for _,doc in ipairs(G.imports) do
                for _,item in ipairs(doc.pieces) do s.all[#s.all+1]=item end
            end
        end
    end
    filter(s)
end

local function stop(s)
    s.job=nil
    S.window.browser:SetScript("OnUpdate",nil)
end

function B.Advance(frame)
    local s=current()
    if not s or not s.job then frame:SetScript("OnUpdate",nil) return end
    if S.Blocked() or not S.CheckDraft() then S.Close() return end
    local job=s.job
    local doc,why=G.Advance(job,5)
    if doc==false then return B.Progress(s) end
    stop(s)
    if not doc then
        s.all,s.items={},{}
        s.note,s.warning=why,true
    elseif job.mine then s.draft=doc
    else
        s.source=doc.id
        S.gallery.preferred=doc.id
        S.window.gallery.code:SetText("")
        S.window.gallery.nameBox:SetText("")
    end
    rebuild(s)
    B.Draw()
end

local function load(s,job)
    if s.tab=="draft" and not s.draft and not job then job=G.DraftJob() end
    if job and job.done then
        s.source=job.doc.id
        S.gallery.preferred=job.doc.id
        S.window.gallery.code:SetText("")
        S.window.gallery.nameBox:SetText("")
        job=nil
    end
    if job then
        s.job=job
        S.window.browser:SetScript("OnUpdate",B.Advance)
    else rebuild(s) end
    B.Draw()
end

function B.Hide(remember)
    local g,s=S.gallery,current()
    if not s then return end
    stop(s)
    if remember then
        -- Keep only stable navigation state. No source tables or pasted text
        -- are kept alive by the hidden page.
        s.draft,s.items,s.all,s.doc,s.saved,s.context,s.snaps=nil,nil,nil,nil,nil,nil,nil
        s.ask,s.askError,s.share=nil,nil,nil
        g.back=s
    end
    g.browser=nil
    B.Clear()
    S.window.browser:Hide()
end

function B.Open(tab,job)
    local g,w=S.gallery,S.window
    if not g or not S.CheckDraft() or S.Blocked() then return S.Close() end
    if g.browser then return end
    if not w.browser then B.Mount(w) end
    local s=not tab and g.back
    if not s then
        if not tab then
            if g.saved and #G.AllKept()>0 then tab="kept"
            elseif #G.imports>0 then tab="imports"
            elseif #G.AllKept()>0 then tab="kept"
            else tab="draft" end
        end
        s=fresh(tab)
        if tab=="imports" and not job then s.source=g.doc and g.doc.id or nil end
    end
    clear(s)
    g.browser,g.back=s,nil
    w.outline:Hide()
    w.gallery.hover:Hide()
    for _,marker in ipairs(w.gallery.markers) do marker:Hide() end
    w.gallery:Hide()
    w.browser:Show()
    load(s,job)
end

function B.Cancel()
    local s=current()
    if not s or not s.job then return end
    local mine=s.job.mine
    stop(s)
    if mine then return B.Tab("kept") end
    B.Hide()
    S.window.gallery:Show()
    G.Tab("import")
end

function B.Tab(tab)
    local s=current()
    if s.job then return end
    if s.tab==tab and not s.selected then return end
    s.tab,s.query,s.group,s.only=tab,"","all",nil
    restart(s)
    load(s)
end

function B.Source(id)
    local s=current()
    if not s or s.job or s.tab~="imports" then return end
    s.source=id or nil
    restart(s)
    rebuild(s)
    B.Draw()
end

function B.Sources()
    local s=current()
    local ids,labels={"all"},{all="All imports"}
    for i,doc in ipairs(G.imports) do
        ids[#ids+1]=doc.id
        labels[doc.id]=i.."   "..doc.name
    end
    S.UI.menu(S.window.browser.source,ids,labels,s.source or "all",function(id)
        if s==current() then B.Source(id~="all" and id or nil) end
    end,220)
end

function B.Drop()
    local s=current()
    local doc=s and (s.doc or #G.imports==1 and G.imports[1])
    if not doc or s.job or s.tab~="imports" then return end
    local dropping,warning=G.Dropping(doc)
    if dropping>0 and s.closing~=doc.id then
        s.closing=doc.id
        return showNote(s,warning,true)
    end
    local g=S.gallery
    G.Drop(doc)
    if g.doc==doc then g.doc,g.selection,g.marked=nil,{},{} end
    if g.preferred==doc.id then g.preferred=nil end
    if g.piece and g.piece.source==doc.id then g.piece=nil end
    g.rows={}
    for _,row in ipairs(S.window.gallery.rows) do row.option=nil end
    s.source,s.only,s.query,s.group=nil,nil,"","all"
    restart(s)
    rebuild(s)
    showNote(s,"Closed the import. Kept pieces stay.")
end

function B.Group(group)
    local s=current()
    if s.job then return end
    if s.only then s.only,s.query=nil,"" end
    s.group=group
    restart(s)
    filter(s)
    B.Draw()
end

function B.Similar()
    local s=current()
    if not s or not s.selected then return end
    local item=s.items[s.selected]
    s.source,s.query,s.group,s.only=nil,item.label,G.Sample.Group(item),item.id
    restart(s)
    rebuild(s)
    B.Draw()
end

function B.Find(query)
    local s=current()
    if not s or s.job or s.query==query then return end
    s.query,s.only=query,nil
    restart(s)
    filter(s)
    B.Draw()
end
function B.Page(delta)
    local s=current()
    if not s or s.job then return end
    local page=math.max(1,math.min(s.pages,s.page+delta))
    if s.page==page then return end
    clear(s)
    s.page=page
    if s.selected then
        s.selected=(page-1)*s.perPage+1
        s.focus=key(s.items[s.selected])
        s.sourceLook=S.session.themes[s.items[s.selected].id]~=false
    end
    B.Draw()
end
function B.Select(index)
    local s=current()
    if not s or s.job or not s.items[index] then return end
    clear(s)
    S.window.browser.search:ClearFocus()
    s.focus=key(s.items[index])
    filter(s)
    B.Draw()
end
function B.Grid()
    local s=current()
    if not s or not s.selected then return end
    clear(s)
    s.page=math.ceil(s.selected/B.gridSize)
    s.focus=nil
    filter(s)
    B.Draw()
end

function B.Check(index)
    local s=current()
    if not s or s.job or not s.items[index] then return end
    local item=s.items[index]
    clear(s)
    G.Pick(item,S.session.themes[item.id])
    B.Draw()
end

function B.SetTheme(source)
    local s=current()
    local item=s.items[s.selected]
    s.sourceLook=source
    S.session.themes[item.id]=source
    G.PickTheme(item,source)
    B.Draw()
end

function B.ClearPicks()
    local s=current()
    if not s or s.job then return end
    G.ClearPicks()
    clear(s)
    showNote(s,"Cleared picks.")
end

function B.Picks(trial)
    local s=current()
    if not s or s.job then return end
    B.Hide(true)
    S.window.gallery:Show()
    G.OpenPicks(trial==true,true)
end

function B.Lock()
    local s=current()
    if not s or not s.selected or s.job then return end
    local item=s.items[s.selected]
    local lock=G.Locked(item)
    local ok,why=G.ToggleLock(lock and {id=lock} or item)
    showNote(s,why,not ok)
end

function B.Keep(single)
    local s=current()
    local list={}
    if s.job then return end
    if single then
        local item=s.items[s.selected]
        if not item then return end
        if s.tab=="kept" then
            if s.removing~=key(item) then
                s.removing=key(item)
                return showNote(s,"Remove the kept copy? Draft edits stay.",true)
            end
            if not G.Unkeep(item) then return showNote(s,"This look is no longer in Collection.",true) end
            clear(s)
            s.page=math.ceil(s.selected/B.gridSize)
            s.focus=nil
            rebuild(s)
            return showNote(s,"Removed from Collection.")
        end
        list[1]=item
    else
        list=G.Tray().items
    end
    if #list==0 then return end
    local ok,n=G.Keep(list)
    if not ok then return showNote(s,n,true) end
    rebuild(s)
    showNote(s,n>0 and ("Kept "..n.." in Collection.") or "Already kept.")
end

local function steps(n)
    return n==0 and "Empty" or n==1 and "1 step" or n.." steps"
end
B.Steps=steps

-- Every draft action keeps the page, its picks and Collection. Only the
-- draft underneath changes, so My draft reloads and old reports are dropped.
function B.DraftDo(action,value)
    local s,g=current(),S.gallery
    if not s or s.job or not g or g.work then return end
    if action~="rename" and G.AfterPreview(B.DraftDo,action,value) then return end
    local session=S.session
    local before=session.draft
    if action=="profile" then
        local ok,why=S.SaveAsProfile(value)
        if s~=current() then return end
        if not ok then
            if s.ask then s.askError=why or "Could not save a profile." return B.Draw() end
            return showNote(s,why or "Could not save a profile.",true)
        end
        s.ask,s.askError=nil,nil
        clear(s)
        return showNote(s,why)
    end
    local ok,why=S.DraftAction(action,value)
    if s~=current() then return end
    if not ok then
        if s.ask then s.askError=why or "Cannot change drafts here." return B.Draw() end
        return showNote(s,why or "Cannot change drafts here.",true)
    end
    s.ask,s.askError=nil,nil
    clear(s)
    if action=="rename" then return showNote(s,"Renamed to "..session.draft.name..".") end
    g.report,g.mix,g.mixHUD,g.message,g.warning=nil,nil,nil,nil,nil
    s.draft,s.context,s.snaps=nil,nil,nil
    if session.conflict then s.note,s.warning=session.conflict,true
    elseif action=="delete" then s.note="Deleted "..before.name..". Now editing "..session.draft.name.."."
    else s.note="Now editing "..session.draft.name.."." end
    load(s)
end
function B.SwitchDraft(id)
    if id=="new" then return B.DraftDo("new",S.Library.suggest(S.session,"new")) end
    return B.DraftDo("switch",id)
end

-- New, Duplicate, Rename and Delete ask first, like the Drafts menu.
function B.Ask(action)
    local s=current()
    local session=S.session
    if not s or s.job or not session or session.badBook then return end
    if action=="duplicate" and session.invalid then return showNote(s,"Cannot copy this draft.",true) end
    clear(s)
    s.ask,s.askError,s.askID=action,nil,session.draft.id
    B.Draw()
    local box=S.window.browser.ask.input
    if action~="delete" then
        box:SetText(S.Library.suggest(session,action))
        box:SetFocus()
        box:HighlightText()
    end
end
function B.Confirm()
    local s=current()
    if not s or not s.ask then return end
    if S.session.draft.id~=s.askID then return B.CancelAsk() end
    local action=s.ask
    B.DraftDo(action,action=="delete" and s.askID or S.window.browser.ask.input:GetText())
end
function B.CancelAsk()
    local s=current()
    if not s or not s.ask then return end
    s.ask,s.askError=nil,nil
    S.window.browser.ask.input:ClearFocus()
    B.Draw()
end

function B.Drafts()
    local s=current()
    local session=S.session
    if not s or s.job or s.ask or not session or session.badBook then return end
    local ids,labels={},{}
    for _,d in ipairs(session.book.drafts) do
        local n=d==session.draft and #S.undo or type(d.edits)=="table" and #d.edits or 0
        ids[#ids+1]=d.id
        labels[d.id]=d.name.."   /   "..steps(n)
    end
    local name=session.draft.name
    for _,entry in ipairs({{"new","+  New draft"},{"duplicate","+  Duplicate "..name},
        {"rename","Rename "..name},{"delete","Delete "..name},{"profile","Save "..name.." as new profile"}}) do
        if (entry[1]~="duplicate" or not session.invalid) and (entry[1]~="profile" or #S.undo>0) then
            ids[#ids+1]=entry[1]
            labels[entry[1]]=entry[2]
        end
    end
    S.UI.menu(S.window.browser.draft,ids,labels,session.draft.id,function(id)
        if s~=current() or id==session.draft.id then return end
        if type(id)=="string" then B.Ask(id) else B.DraftDo("switch",id) end
    end,260)
end

-- A look is in the draft when every value it carries matches the draft.
-- Read one component at a time, and only until the draft changes.
function B.InDraft(s,item)
    if s.tab=="draft" then return false end
    s.snaps=s.snaps or {}
    local owner=item.family.."/"..item.key
    local doc=s.draft
    if not doc then
        -- A refused read (a trial, a paused draft) is retried on the next draw.
        doc=s.snaps[owner]
        if doc==nil then
            doc=G.Snapshot(S.DraftTarget(item))
            s.snaps[owner]=doc
        end
    end
    local piece=doc and doc.index[item.id]
    if not piece then return false end
    for path,value in pairs(item.values) do
        if not S.Equal(piece.values[path],value) then return false end
    end
    return next(item.values)~=nil
end

-- Sharing. The creator travels only when the player opts in. Sharing a
-- look someone else made credits them as "remix of".
local function me()
    local name = _G.UnitName and _G.UnitName("player")
    local realm = _G.GetRealmName and _G.GetRealmName()
    if type(name) ~= "string" or name == "" then return end
    if type(realm) == "string" and realm ~= "" then name = name .. "-" .. realm:gsub("%s", "") end
    if S.Codes.DisplayOK(name, 64) then return name end
end
B.Me = me

function B.Share(items, title)
    local s = current()
    if not s or s.job or not items or #items == 0 then return end
    local origin, originRemix
    for _, item in ipairs(items) do
        if item.by and not origin then origin, originRemix = item.by, item.remix end
    end
    clear(s)
    s.ask = nil
    s.share = { records = G.ShareRecords(items), origin = origin, originRemix = originRemix,
        credit = S.shareCredit == true, title = title or "" }
    B.ShareUpdate()
    local share = S.window.browser.share
    share.title:SetText(s.share.title)
    share.code:SetFocus()
    share.code:HighlightText()
end

function B.ShareUpdate(title)
    local s = current()
    local sh = s and s.share
    if not sh then return end
    if title then sh.title = title end
    local mine = sh.credit and me()
    local by, remix = sh.origin, sh.originRemix
    if mine then
        if sh.origin and sh.origin ~= mine then by, remix = mine, sh.origin else by = mine end
    end
    sh.by, sh.remix = by, remix
    local code, why = S.Codes.Encode({ api = api.major .. "." .. api.minor, title = sh.title, by = by, remix = remix },
        sh.records)
    sh.code, sh.error = code, not code and why or nil
    B.Draw()
end

function B.ShareCredit()
    local s = current()
    local sh = s and s.share
    if not sh then return end
    sh.credit = not sh.credit
    S.shareCredit = sh.credit
    B.ShareUpdate()
end

function B.CloseShare()
    local s = current()
    if not s or not s.share then return end
    s.share = nil
    S.window.browser.share.title:ClearFocus()
    S.window.browser.share.code:ClearFocus()
    B.Draw()
end

function B.Import()
    B.Hide(true)
    S.window.gallery:Show()
    G.Tab("import")
end
function B.Back()
    if S.gallery.back then G.Tab("gallery") else G.Tab("hud") end
end
function B.Design()
    local g,s=S.gallery,current()
    if not s or s.job then return end
    local hit=g.returnHit
    B.Hide(true)
    G.ReturnToDesign(hit)
end
function B.HUD()
    local s=current()
    if not s or s.job then return end
    local item=s.selected and s.items[s.selected]
    if not item then return B.Design() end
    local t=S.DraftTarget(item)
    local d=G.Describe(t,item.slot)
    if not d or d.id~=item.id or not api.IsModuleEnabled(t.scope) then
        return showNote(s,"Component unavailable on this character.",true)
    end
    B.Hide(true)
    G.FromBrowser(t,d,item,s.tab,s.sourceLook)
end
function B.History(redo)
    local s=current()
    if not s or s.job then return end
    local ok,reason=S.Rewind(redo)
    s.draft,s.context,s.snaps=nil,nil,nil
    s.note,s.warning=reason,not ok
    load(s)
end
function B.Changed()
    local s=current()
    S.dirty=nil
    s.draft,s.context,s.snaps=nil,nil,nil
    if s.job and not s.job.mine then return end
    stop(s)
    clear(s)
    load(s)
end
