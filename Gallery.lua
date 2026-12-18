-- Quick Edit gallery controller. All exits go through Leave or the draft's
-- own release path so a tentative comparison never becomes a saved edit.
local _, S = ...
local G, api = S.Gallery, S.api
if not G then return end
G.pageSize = 5

local function notice(text, warning)
    local g = S.gallery
    if not g then return end
    g.message, g.warning = text, warning
    G.Render()
end

local function stop(g)
    g.report, g.message, g.warning = nil, nil, nil
    return S.EndComparison()
end

local function clearFilter(g)
    g.query, g.page = "", 1
    local input = S.window.gallery.filter
    input:ClearFocus()
    if input:GetText() ~= "" then input:SetText("") end
end

local function refresh(g)
    local list = {}
    local tray=G.Tray()
    g.selection,g.marked=tray.items,{}
    if g.doc then
        for _,item in ipairs(tray.items) do
            if item.source==g.doc.id then g.marked[item.id]=true end
        end
    end
    local function add(label, item, kind)
        if g.query == "" or label:lower():find(g.query, 1, true) then
            list[#list + 1] = { label = label, item = item, kind = kind }
        end
    end
    if g.menu=="locks" then
        for _,lock in ipairs(G.LockList()) do add(lock.label,lock,"lock") end
    elseif g.menu == "parts" then
        for _, slot in ipairs(G.Variants(g.target)) do
            local d = G.Describe(g.target, slot)
            add(d.label, d, "part")
        end
    elseif g.menu == "owners" then
        for _, t in ipairs(G.TargetList()) do add(G.Describe(t).label, t, "owner") end
    elseif g.menu == "sources" then
        for _, doc in ipairs(G.imports) do add(doc.name, doc, "source") end
    elseif g.menu == "kept" then
        for _, item in ipairs(G.AllKept()) do add(item.label .. " / " .. item.name, item, "kept") end
    elseif g.tab=="picked" then
        g.mix=G.Mix()
        for _,item in ipairs(tray.items) do add(item.label.." / "..item.name,item,"picked") end
    elseif g.tab == "hud" then
        local stored, why = G.List(g.dest, true)
        local open = G.List(g.dest, false)
        g.savedCount, g.openCount = #stored, #open
        if why then g.message, g.warning = why, true end
        for _, item in ipairs(g.saved and stored or open) do add(item.name, item, "look") end
    elseif g.tab == "explore" and g.doc then
        for _, item in ipairs(g.doc.pieces) do add(item.label, item, "piece") end
    end
    g.rows = list
    g.pages = math.max(1, math.ceil(#list / G.pageSize))
    g.page = math.min(g.pages, math.max(1, g.page))
end

local function showRow(g, id, source)
    if not g.rows then return end
    for i, row in ipairs(g.rows) do
        if row.item.id == id and (not source or row.item.source == source) then
            g.page = math.ceil(i / G.pageSize)
            return row.item
        end
    end
end

-- The panel owns the update handler. No delayed action can outlive the
-- gallery or be applied to the next draft after closing or changing profile.
local function clearJob(g)
    local p = S.window.gallery.progress
    G.ReleaseDraws(g.work)
    g.work = nil
    p:SetScript("OnUpdate", nil)
    p:Hide()
end

local function begin(g, job, after)
    g.work, g.report, g.message, g.warning = job, nil, nil, nil
    job.draft, job.after = S.session.draft, after
    G.Render()
    S.window.gallery.progress:SetScript("OnUpdate", G.AdvanceHUD)
end

-- Regular navigation waits for our comparison to unwind. Emergency exits
-- (combat, logout, closing the window) release all handles immediately.
function G.AfterPreview(fn, first, second)
    local g = S.gallery
    if not g then return false end
    if g.work then return true end
    local job = G.RestoreJob()
    if not job then return false end
    begin(g, job, function() fn(first, second) end)
    return true
end

function G.CancelHUD()
    local g = S.gallery
    if not g or not g.work or g.work.phase == "restore" then return end
    g.mixHUD=nil
    clearJob(g)
    local job = G.RestoreJob()
    if job then return begin(g, job) end
    G.Render()
end

function G.Dismiss()
    local g = S.gallery
    if g and not g.work and G.AfterPreview(S.Close) then return end
    S.Close()
end

local function try(g)
    g.message, g.warning, g.report = nil, nil, nil
    local single = g.tab == "hud"
    if single and not g.piece or not single and not g.doc then return G.Render() end
    if not single then return begin(g, G.PreviewJob(g.doc, g.sourceLook)) end
    local ok, report = G.Preview({ g.piece }, g.sourceLook, true)
    if not ok then return notice(report, true) end
    g.report = report
    G.Render()
end

local function pick(g, item, audition)
    if audition and item and g.piece == item and g.report and g.report.single
        and g.report.source == g.sourceLook then return G.Render() end
    g.piece = item
    if item then g.preferred = item.source end
    if item and audition then return try(g) end
    stop(g)
    G.Render()
end

local function chooseDestination(g, t, d, audition)
    g.target, g.dest, g.tab, g.menu = t, d, "hud", nil
    g.sourceLook=S.session.themes[d.id]~=false
    clearFilter(g)
    refresh(g)
    local candidate = showRow(g, d.id, g.preferred)
    pick(g, candidate or g.rows[1] and g.rows[1].item, audition)
end

local function explore(g, doc, preview)
    if not doc then return G.Tab("import") end
    stop(g)
    g.menu, g.tab, g.doc, g.preferred = nil, "explore", doc, doc.id
    g.drop,g.closing=false,nil
    g.piece, g.sourceLook = nil, S.session.themes["profile/"..doc.id]~=false
    clearFilter(g)
    refresh(g)
    if preview then return try(g) end
    G.Render()
end

-- The compact panel is also the selection tray. A full-HUD trial must
-- finish restoring before the mix planner reads any draft values.
function G.OpenPicks(trial,fromPage)
    local g=S.gallery
    if not g or G.AfterPreview(G.OpenPicks,trial,fromPage) then return end
    if g.tab~="picked" then
        g.returnTab=fromPage and "gallery" or g.tab=="explore" and "explore" or "hud"
        clearFilter(g)
    elseif fromPage then
        g.returnTab="gallery"
        clearFilter(g)
    end
    stop(g)
    g.mixHUD=nil
    g.tab,g.menu,g.piece,g.clearing="picked",nil,nil,nil
    refresh(g)
    if not trial or S.session.conflict then return G.Render() end
    if g.mix.conflict then
        clearFilter(g)
        refresh(g)
        showRow(g,g.mix.conflict)
    end
    local job,why=G.PickedJob()
    if not job then return notice(why,true) end
    g.mixHUD=g.returnTab=="gallery"
    begin(g,job)
end

-- Browse-originated mixes share the incremental preview and rollback path
-- with Explore. The short strip is only a different view of the same job.
function G.MixDetails()
    local g=S.gallery
    if not g or g.work then return end
    if G.AfterPreview(G.MixDetails) then return end
    stop(g)
    g.mixHUD=nil
    refresh(g)
    G.Render()
end

function G.ReturnToDesign(hit,message)
    local g=S.gallery
    if not g or g.work then return end
    if G.AfterPreview(G.ReturnToDesign,hit,message) then return end
    S.session.browseBack,S.session.browseDraft=g.back,S.session.draft
    G.Leave()
    S.WaitForHit()
    if hit then S.Design.Select(hit) end
    if message and S.session then S.Design.Status(message) end
end

function G.BackFromPicks()
    local g=S.gallery
    if not g or G.AfterPreview(G.BackFromPicks) then return end
    if g.returnTab=="gallery" then return G.Tab("gallery") end
    if g.returnTab=="explore" and g.doc then return explore(g,g.doc) end
    G.Tab("hud")
end

function G.ClearTray()
    local g=S.gallery
    if not g or g.work or g.tab~="picked" then return end
    if not g.clearing then
        g.clearing=true
        return notice("Clear these picks? Kept looks and draft edits stay.")
    end
    if G.AfterPreview(G.ClearTray) then return end
    g.clearing=nil
    G.ClearPicks()
    clearFilter(g)
    refresh(g)
    notice("Picks cleared.")
end

function G.KeepTray()
    local g=S.gallery
    if not g or g.work then return end
    local ok,n=G.Keep(G.Tray().items)
    if not ok then return notice(n,true) end
    notice(n>0 and "Kept "..n.." in Collection. Draft unchanged." or "Already in Collection.")
end

function G.Lock()
    local g=S.gallery
    if not g or g.work or g.menu then return end
    if G.AfterPreview(G.Lock) then return end
    stop(g)
    local lock=G.Locked(g.dest)
    local ok,msg=G.ToggleLock(lock and {id=lock} or g.dest)
    refresh(g)
    notice(msg,not ok)
end

function G.AdvanceHUD()
    local g = S.gallery
    local job = g and g.work
    if not job then return end
    if S.Blocked() or not S.CheckDraft() or S.session.draft ~= job.draft then return S.Close() end
    if S.dirty or S.session.conflict then return G.Changed() end
    local done, why
    if job.phase == "read" then
        done, why = G.Advance(job.reader, 5)
    else
        local ran
        ran, done, why = pcall(G.StepHUD, job)
        if not ran then done, why = nil, "Daylight could not preview that profile." end
    end
    if S.gallery ~= g or g.work ~= job then return end
    if done == false then return G.ProgressHUD() end
    clearJob(g)
    if not done then
        g.mixHUD=nil
        stop(g)
        return notice(why, true)
    end
    if job.phase == "read" then
        local a = S.window.gallery
        a.code:SetText("")
        a.nameBox:SetText("")
        return explore(g, done, true)
    end
    if job.phase == "apply" then g.report = job.report end
    if job.after then return job.after() end
    G.Render()
end

function G.Tab(tab)
    local g = S.gallery
    if not g or tab == "explore" and g.tab == tab and not g.menu then return end
    if G.AfterPreview(G.Tab, tab) then return end
    g.mixHUD=nil
    S.window.mix:Hide()
    if tab=="picked" then
        return G.OpenPicks(false)
    elseif tab == "gallery" or tab=="kept" then
        if not G.Browser then return S.Say("Restart WoW to load the gallery.") end
        stop(g)
        return G.Browser.Open(tab=="kept" and tab or nil)
    elseif tab == "import" then
        stop(g)
        g.tab, g.menu, g.piece = tab, nil, nil
        clearFilter(g)
        G.Render()
        S.window.gallery.code:SetFocus()
    elseif tab == "explore" then
        local selected
        if g.tab=="picked" and g.doc then selected=g.doc end
        for _, doc in ipairs(G.imports) do if doc.id == g.preferred then selected = doc break end end
        explore(g, selected or G.imports[1])
    else
        if g.tab ~= "hud" then g.saved = false end
        chooseDestination(g, g.target, g.dest, false)
    end
end

function G.Open(tab, saved)
    S.pendingTool=nil
    if S.EditorTools and not S.EditorTools.EndTrial() then return S.Close() end
    local blocked = S.Blocked()
    if blocked then S.Close() S.Say(blocked) return end
    local ok, reason = S.BeginDraft()
    if not ok then S.Say(reason) return end
    if not S.CheckDraft() then S.Close() return end
    if G.AfterPreview(G.Open, tab, saved) then return end
    local w = S.Window()
    local focus=S.focus
    if not S.Design.Clear() then return end
    if not w.gallery then G.Mount(w) end
    local v = S.view
    local prior = S.gallery
    local t, part = v and v.target, v and v.part
    if focus then t,part=focus.target,focus.part end
    if prior then
        t, part = prior.target, prior.dest.part
        G.Leave()
    end
    local last = S.undo[#S.undo]
    if not t and last then t, part = S.DraftTarget(last), last.part end
    if not t or not api.IsModuleEnabled(t.scope) then
        if api.IsModuleEnabled("UnitFrames") then t, part = S.UnitTarget("player"), "power"
        else t = G.TargetList()[1] end
    end
    if not t then S.Close() S.Say("No compatible Daylight components are available.") return end
    local d = prior and prior.dest or focus and focus.dest or G.Clicked(t, part)
    if not prior and not v and not focus and last and last.look then d = G.Describe(t, last.look) or d end
    local g = { target = t, dest = d, tab = "hud", sourceLook = true,
        saved = saved or #G.imports == 0 and #G.List(d, true) > 0 or false,
        query = "", rows = {}, marked = {}, selection = {}, page = 1, pages = 1 }
    if tab=="gallery" and S.session.browseDraft==S.session.draft then g.back=S.session.browseBack end
    S.session.browseBack,S.session.browseDraft=nil,nil
    if focus then g.returnHit={target=t,part=part} end
    S.gallery, S.view, S.sub, S.picking, S.dirty = g, nil, nil, false, nil
    for _, item in ipairs(w.items) do S.UI.cancelNumber(item.number) end
    w.panel:Hide()
    w.notice:Hide()
    w.outline:Hide()
    w.picker:Show()
    w.gallery:Show()
    w.root:Show()
    G.Tab(tab)
    if saved and #G.AllKept()>0 then G.Menu("kept") end
end

function G.Leave(closing)
    local g = S.gallery
    if not g then return end
    clearJob(g)
    if g.browser then G.Browser.Hide() end
    if not closing then stop(g) end
    S.gallery, S.dirty = nil, nil
    local panel = S.window.gallery
    S.window.mix:Hide()
    panel.hover:Hide()
    for _, m in ipairs(panel.markers) do m:Hide() end
    panel.code:SetText("")
    panel.nameBox:SetText("")
    panel.filter:SetText("")
    for _, row in ipairs(panel.rows) do row.option = nil end
    panel:Hide()
end

function G.Edit()
    if G.AfterPreview(G.Edit) then return end
    local g = S.gallery
    local hit = { target = g.target, part = g.dest.part }
    G.Leave()
    S.ShowHit(hit)
    if not S.view and S.session then S.WaitForHit() end
end

function G.Changed()
    local g = S.gallery
    if g.browser then return G.Browser.Changed() end
    g.mixHUD=nil
    clearJob(g)
    S.dirty = nil
    stop(g)
    refresh(g)
    notice(S.session.conflict or "Daylight changed. Preview again to compare.", true)
end

function G.OpenPage()
    local w,g=S.window.gallery,S.gallery
    if not g or g.work or g.tab~="import" then return end
    if not (G.Browser and G.Browser.Mount) then return notice("Restart WoW to load the gallery.",true) end
    local job,why=G.ImportJob(w.code:GetText(),w.nameBox:GetText())
    if not job then return notice(why,true) end
    w.code:ClearFocus()
    w.nameBox:ClearFocus()
    G.Browser.Open("imports",job)
end

function G.FromBrowser(t,d,item,tab,sourceLook)
    local g=S.gallery
    g.target,g.dest=t,d
    S.session.browseBack,S.session.browseDraft=g.back,S.session.draft
    if tab=="draft" then return G.Edit() end
    S.session.themes[d.id]=sourceLook
    G.Leave()
    S.WaitForHit()
    S.Design.Select({target=t,part=d.part},d,item)
end

function G.Read()
    local w, g = S.window.gallery, S.gallery
    if not g or g.work or g.tab ~= "import" then return end
    local job, why = G.ImportJob(w.code:GetText(), w.nameBox:GetText())
    if not job then return notice(why, true) end
    w.code:ClearFocus()
    w.nameBox:ClearFocus()
    begin(g, { phase = "read", reader = job })
end

function G.Menu(which)
    local g = S.gallery
    if not g or g.work then return end
    if which=="locks" then
        if G.AfterPreview(G.Menu,which) then return end
        stop(g)
    end
    if g.menu then
        g.menu, g.page = nil, g.oldPage or 1
    else
        g.oldPage, g.menu = g.page, which
    end
    local page = g.menu and 1 or g.page
    clearFilter(g)
    g.page = page
    refresh(g)
    G.Render()
end

function G.Filter(text)
    local g = S.gallery
    if not g or g.work or text:lower() == g.query then return end
    g.query, g.page, g.clearing = text:lower(), 1, nil
    refresh(g)
    if g.tab == "hud" and not g.menu and g.piece and not showRow(g, g.dest.id, g.piece.source) then
        stop(g)
        g.piece = nil
    end
    G.Render()
end

function G.Turn(diff)
    local g = S.gallery
    if not g or g.work or g.tab == "import" then return end
    g.page = math.min(g.pages, math.max(1, g.page + diff))
    G.Render()
end

function G.Library(saved)
    local g = S.gallery
    g.saved = saved
    chooseDestination(g, g.target, g.dest, false)
end

function G.Compare(preview)
    local g = S.gallery
    if not g or g.work or preview and g.report then return end
    if preview and g.tab=="picked" then return G.OpenPicks(true) end
    if preview then return try(g) end
    if G.AfterPreview(G.Compare, false) then return end
    stop(g)
    G.Render()
end

function G.Theme(source, resume)
    local g = S.gallery
    if not g or g.work or g.menu or g.tab == "import" or g.sourceLook == source then return end
    -- A change of theme is passive until the player starts a comparison.
    -- A live full HUD must unwind before planning against the draft again.
    if G.AfterPreview(G.Theme, source, true) then return end
    g.sourceLook = source
    if g.tab=="explore" then
        S.session.themes["profile/"..g.doc.id]=source
        for _,item in ipairs(g.selection) do
            if item.source==g.doc.id then G.PickTheme(item,source) end
        end
    else
        S.session.themes[g.dest.id]=source
    end
    if resume or g.report then return try(g) end
    G.Render()
end

local function mark(g, item)
    G.Pick(item,g.sourceLook)
    g.message, g.warning, g.closing = nil, nil, nil
    refresh(g)
    G.Render()
end

function G.Hit(hit)
    local g = S.gallery
    if not g or g.work or g.browser or not hit or g.tab == "import" then return end
    local t = hit.target
    if g.mixHUD then return G.ReturnToDesign(hit) end
    local d = G.Clicked(t, hit.part)
    if g.tab=="picked" then
        if G.AfterPreview(G.Hit,hit) then return end
        return chooseDestination(g,t,d,false)
    end
    if g.tab == "explore" then
        local piece = g.doc.index[d.id]
        if not piece then return notice("This profile has no " .. d.label .. " look.", true) end
        g.target, g.dest, g.menu = t, d, nil
        clearFilter(g)
        refresh(g)
        showRow(g, d.id)
        return mark(g, piece)
    end
    if #G.List(d, g.saved) == 0 and #G.List(d, not g.saved) > 0 then g.saved = not g.saved end
    chooseDestination(g, t, d, true)
end

function G.Choose(row, keep)
    local g = S.gallery
    if not row or not g or g.work then return end
    local item, kind = row.item, row.kind
    S.window.gallery.filter:ClearFocus()
    if kind == "source" then
        if G.AfterPreview(G.Choose, row, keep) then return end
        return explore(g, item)
    end
    if kind=="lock" then
        local ok,why=G.ToggleLock(item)
        refresh(g)
        return notice(why,not ok)
    elseif kind=="picked" then
        if G.AfterPreview(G.Choose,row,keep) then return end
        g.clearing,g.message,g.warning=nil,nil,nil
        local tray=G.Tray()
        local key=G.Key(item)
        if not tray.checked[key] then return end
        if keep then G.Pick(item)
        elseif G.Locked(item) then return notice("Open Locks to unlock "..G.LockLabel(G.Locked(item))..".",true)
        elseif g.mix.counts[item.id]>1 and tray.chosen[item.id]~=key then G.ChooseVersion(item)
        elseif G.SampleChoice(item) then G.PickTheme(item,not tray.themes[key])
        else return notice("This look has no inherited style choice.") end
        refresh(g)
        return G.Render()
    end
    if kind == "kept" then
        local t = S.DraftTarget(item)
        local d = G.Describe(t, item.slot)
        if not d or d.id ~= item.id or not api.IsModuleEnabled(t.scope) then
            return notice("This component is unavailable on this character.", true)
        end
        g.preferred = item.source
        return chooseDestination(g, t, d, true)
    end
    if kind == "part" then return chooseDestination(g, g.target, item, true) end
    if kind == "owner" then return chooseDestination(g, item, G.Describe(item), true) end
    if kind == "piece" then
        local t = S.DraftTarget(item)
        if t then g.target, g.dest = t, G.Describe(t, item.slot) end
        return mark(g, item)
    end
    if not keep then return pick(g, item, true) end
    local removing = G.Saved(item)
    if removing then
        G.Unkeep(item)
        if g.saved and g.piece == item then stop(g) g.piece = nil end
    else
        local ok, reason = G.Keep({item})
        if not ok then return notice(reason, true) end
    end
    refresh(g)
    notice(removing and "Removed from Collection. Draft unchanged." or "Kept in Collection. Draft unchanged.")
end

function G.DropCurrent()
    if G.AfterPreview(G.DropCurrent) then return end
    local g = S.gallery
    local count,warning=G.Dropping(g.doc)
    if count>0 and g.closing~=g.doc.id then
        g.closing=g.doc.id
        return notice(warning,true)
    end
    stop(g)
    G.Drop(g.doc)
    g.doc, g.piece, g.selection, g.marked = nil, nil, {}, {}
    g.saved = #G.List(g.dest, true) > 0
    chooseDestination(g, g.target, g.dest, false)
    notice("Closed the import. Kept looks and drafts stay.")
end

function G.KeepSelection(previewed)
    local g = S.gallery
    local first = g.selection[1]
    if not first then return notice("Select components on the HUD or in the list.", true) end
    local t = S.DraftTarget(first)
    local d = G.Describe(t, first.slot)
    if not d or d.id ~= first.id or not api.IsModuleEnabled(t.scope) then
        return notice("That component is unavailable. Pick another or enable its Daylight module.", true)
    end
    if G.AfterPreview(G.KeepSelection, true) then return end
    local ok, count = G.Keep(g.selection)
    if not ok then return notice(count, true) end
    stop(g)
    local otherPicks=g.drop and G.Dropping(g.doc)>0
    if g.drop and not otherPicks then G.Drop(g.doc) end
    g.doc, g.saved, g.preferred = nil, true, first.source
    g.selection, g.marked = {}, {}
    -- Keep the first piece visible only if the player was already trying
    -- the full HUD. A passive collection workflow must not change the HUD.
    chooseDestination(g, t, d, previewed)
    if otherPicks and not g.warning then return notice("Kept. Import stays open for picks in another draft.") end
    if not g.warning then notice(count > 0 and ("Kept " .. count .. " in Collection. Draft unchanged.") or "Already in Collection.") end
end

function G.Use()
    local g = S.gallery
    if not g or g.work then return end
    if g.tab=="picked" then
        if not g.report then
            if S.HasDraft() and not S.session.conflict then G.Edit() return S.ReviewDraft() end
            return G.OpenPicks(true)
        end
        if not g.report.picked or not g.report.finished then return end
        local report=g.report
        local ok,why=S.AdoptLook(report)
        if ok or not S.session.comparison then g.report=nil end
        if ok then
            local left=G.FinishPicks(report)
            if g.mixHUD then
                return G.ReturnToDesign(nil,why..(left>0 and " "..left.." still picked." or " Rewind undoes the mix."))
            end
            clearFilter(g)
            refresh(g)
            return notice(why..(left>0 and " "..left.." still picked." or " Rewind undoes the mix."))
        end
        g.mixHUD=nil
        return notice(why,true)
    end
    if g.tab == "hud" and not g.report and S.HasDraft() and not S.session.conflict then
        G.Edit()
        return S.ReviewDraft()
    end
    if not g.report or not g.piece or g.tab ~= "hud" then return end
    local ok, reason = S.AdoptLook(g.report)
    if ok or not S.session.comparison then g.report = nil end
    notice(reason, not ok)
end

function G.History(redo)
    local g = S.gallery
    if g.browser then return G.Browser.History(redo) end
    if G.AfterPreview(G.History, redo) then return end
    stop(g)
    local ok, reason = S.Rewind(redo)
    notice(reason, not ok)
end
