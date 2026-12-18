-- A temporary preview is built from current Daylight rows, then verified
-- again on each write. It never calls the profile importer or changes layouts.
local _, S = ...
local G, api, host, me = S.Gallery, S.api, _G.DaylightUI, S.me
if not G then return end

local function rank(r)
    if r.type == "toggle" then return 1 end
    if r.type == "dropdown" or r.type == "ends" then return 2 end
    if r.path:match("%.count$") then return 3 end
    if r.type == "color" or r.type == "gradient" then return 5 end
    return 4
end
local function earlier(a,b)
    if a.rank == b.rank then return a.row.order < b.row.order end
    return a.rank < b.rank
end

local function skip(report, reason)
    report.skipped = report.skipped + 1
    report.reason = report.reason or reason
end

local dimensions = { powerHeight = 1, height = 2, width = 3, size = 4, rowHeight = 5,
    spacing = 6, gap = 7, textSize = 8, fontSize = 9, borderPx = 10 }
local function highlight(report, row, step)
    if not report.single or row.type ~= "slider" or not row.label then return end
    local priority = dimensions[row.path:match("([^.]+)$")]
    if priority and (not report.dimension or priority < report.dimension.priority) then
        report.dimension = { priority = priority, label = row.label, before = step.before, after = step.after }
    end
end

local function writeOne(entry, candidate, report, staged)
    local ok, result = S.TryLookStep(entry, candidate.row, candidate.value, staged)
    if ok == false then return false, result end
    if not ok then
        if not result then return nil end -- A selector may reveal the row later.
        skip(report, result)
    elseif result then
        entry.steps[#entry.steps + 1] = result
        report.count = report.count + 1
        highlight(report, candidate.row, result)
    end
    return true
end

local function planPiece(item, source, report, cache)
    local t = S.DraftTarget(item)
    local d = G.Describe(t, item.slot)
    if not d or d.id ~= item.id or not api.IsModuleEnabled(t.scope) then
        skip(report, "Component unavailable.")
        if report.picked then report.invalid = "One of the picked components is unavailable." end
        return
    end
    if G.Locked(item) then
        report.locked=report.locked+1
        return
    end
    local prefix=t.family.."/"..t.key.."/"
    local refs,map = G.PreviewRows(cache,t)
    local values, hasChoice, missing = G.Themed(item, d, t, source, map)
    report.choice = report.choice or hasChoice
    report.skipped = report.skipped + missing + (tonumber(item.skipped) or 0)
    local entry = { family = t.family, key = t.key, part = d.part, look = d.slot, steps = {},
        label = item.name .. " / " .. (d.slot == "whole" and "Whole look" or S.parts[d.part]) }
    local pending = {}
    -- Iterate the host's catalog. Unrecognized source keys never become
    -- candidate edits, even in a manually changed Collection.
    for _, ref in ipairs(refs) do
        local value = values[ref.path]
        if value ~= nil and not (ref.raw and S.Equal(value,api.GetSetting(t.scope,ref.path))) then
            -- Inherited values were already checked against live choices
            -- by Themed. For the rest, postpone menus until the write.
            local r=rawget(map,ref.path)
            if not r then
                if cache.staged then r=S.PlanRow(t.scope,ref) else r=map[ref.path] end
            end
            if r and not S.Equal(value,r.value) and G.Owns(t,d.slot,r) then
                local _,child = G.Slots(t,r)
                -- A separately picked child owns this setting, even if
                -- its own appearance happens to match the current draft.
                local childOwns=d.slot=="whole" and child and report.children and report.children[prefix..child]
                if not childOwns then
                    if S.LockedRow(r) then report.protected=true
                    else pending[#pending+1]={row=r,value=value,rank=rank(r)} end
                end
            end
        end
    end
    if #pending==0 then return end
    table.sort(pending,earlier)
    return {entry=entry,scope=t.scope,pending=pending,at=1,retry={}}
end

local function label(item)
    if item.family=="meter" then return "meter" end
    local t=S.DraftTarget(item)
    local d=t and G.Describe(t,item.slot)
    return d and d.id:gsub("/",".") or "unavailable"
end
planPiece=S.Watch("LookPreview","Preview.Plan",planPiece,label)

-- A selector can reveal another control. Retry deferred rows only after
-- a successful change. Stop at a real write for modules that redraw per
-- setting. The caller can resume the same piece on a later frame.
local function writePiece(piece, report, once, staged)
    local entry=piece.entry
    local initial=#entry.steps
    if not staged then piece.before=piece.before or initial end
    while piece.at<=#piece.pending do
        local candidate=piece.pending[piece.at]
        local r=candidate.row
        local ok,why=S.WithBar(r.scope,r.path,writeOne,entry,candidate,report,staged)
        if ok==false then return false,why end
        if not ok then
            -- Earlier edits were already visible to this check. Retry a
            -- blocked pass only if a later edit could have exposed a row.
            piece.before=piece.before or #entry.steps
            piece.retry[#piece.retry+1]=candidate
        end
        piece.at=piece.at+1
        if piece.at>#piece.pending and #piece.retry>0 then
            if #entry.steps==piece.before then
                report.dormant=report.dormant+#piece.retry
            else
                piece.pending,piece.at,piece.retry=piece.retry,1,{}
                piece.before=not staged and #entry.steps or nil
            end
        end
        if once and #entry.steps>initial and piece.at<=#piece.pending then return true end
    end
    if #entry.steps>0 and not entry.path then
        entry.path=entry.steps[1].path
        report.entries[#report.entries+1]=entry
    end
    piece.done=true
    return true
end
writePiece=S.Watch("LookPreview","Preview.Write",writePiece,function(piece)
    local entry=piece.entry
    if entry.family=="meter" then return "meter" end
    return entry.family.."."..entry.key.."."..entry.look
end)

local applyPiece=S.Watch("LookPreview","Preview",function(item,source,report,cache)
    local piece=planPiece(item,source,report,cache)
    if not piece then return true end
    return writePiece(piece,report,false)
end,label)

-- A frame already contains its own bars. Do not preview overlapping parts
-- twice. Auras are a separate companion on the same owner.
function G.Whole(doc)
    local list = {}
    for _, item in ipairs(doc.pieces) do
        if item.slot == "whole" or item.slot == "auras" then list[#list + 1] = item end
    end
    return list
end

local function newReport(source,single)
    return {count=0,entries={},skipped=0,dormant=0,single=single,source=source,choice=false,locked=0}
end

function G.Preview(items, source, single)
    if not items or #items == 0 then return false, "Nothing to preview." end
    return S.CompareLooks(function()
        local report = newReport(source,single and #items==1)
        local cache = {}
        for _, item in ipairs(items) do
            local lock = G.Locked(item)
            if single and lock then return false,"Unlock "..G.LockLabel(lock).." first." end
            local ok, why = applyPiece(item, source, report, cache)
            if not ok then return false, why end
        end
        return true, report
    end)
end

-- Media slots request a global style repaint even for a single font or
-- fill. Daylight merges these requests only within one update. Use its
-- live registry, including slot names that don't start with "media.".
local function newJob(phase,report)
    local media,registry={},_G.DaylightUI.Media
    local slots=registry and registry.SLOTS
    for _,s in pairs(type(slots)=="table" and slots or {}) do
        if type(s)=="table" and type(s.scope)=="string" and type(s.key)=="string" then
            local scope=media[s.scope] or {}
            scope[s.key]=true
            media[s.scope]=scope
        end
    end
    return {phase=phase,report=report,at=1,groups={},byScope={},media=media,redraws={}}
end

local function shared(scope)
    local mod=_G.DaylightUI:GetModule(scope)
    return mod and type(mod.OnSettingsChanged)=="function"
end

-- Keep a module with OnSettingsChanged intact, even when only one of
-- its rows uses media. Other modules still redraw once per setting, so
-- only their font/texture rows need to join the final update.
local function enqueue(job,scope,value,all,media)
    local group=(all or media) and job.byScope[scope]
    if not group then
        group={scope=scope,all=all or media,items={}}
        job.groups[#job.groups+1]=group
        if group.all then job.byScope[scope]=group end
    end
    if media then group.media=true end
    group.items[#group.items+1]=value
end

local function queuePiece(job,piece)
    local scope=piece.scope
    local slots,all=job.media[scope],shared(scope)
    if not slots then return enqueue(job,scope,piece,all,false) end
    if all then
        for _,c in ipairs(piece.pending) do
            if slots[c.row.path] then return enqueue(job,scope,piece,true,true) end
        end
        return enqueue(job,scope,piece,true,false)
    end
    local regular,media={},{}
    for _,c in ipairs(piece.pending) do
        local list=slots[c.row.path] and media or regular
        list[#list+1]=c
    end
    if #regular>0 then
        piece.pending=regular
        enqueue(job,scope,piece,false,false)
    end
    if #media==0 then return end
    -- Both passes append to the same component in the comparison report.
    enqueue(job,scope,{entry=piece.entry,pending=media,at=1,retry={}},false,true)
end

local function finishQueue(job)
    local groups={}
    for _,g in ipairs(job.groups) do if not g.media then groups[#groups+1]=g end end
    for _,g in ipairs(job.groups) do
        if g.media then
            if g.scope=="UnitFrames" then g.slots=job.media[g.scope] end
            groups[#groups+1]=g
        end
    end
    job.groups,job.media,job.byScope=groups,nil,nil
    return job
end

function G.PreviewJob(doc,source)
    local job=newJob("plan",newReport(source,false))
    job.parts,job.cache=G.Whole(doc),{staged=true}
    return job
end

function G.PickedJob()
    local mix=G.Mix()
    if mix.conflict then return nil,"Choose one version of "..G.LockLabel(mix.conflict).."." end
    if #mix.parts==0 then return nil,"Pick an unlocked component first." end
    local tray=G.Tray()
    local report=newReport(nil,false)
    report.picked,report.tray,report.revision=true,tray,tray.revision
    report.children,report.locked,report.total=mix.children,mix.locked,#mix.parts
    local job=newJob("plan",report)
    job.parts,job.cache=mix.parts,{staged=true}
    return job
end

function G.RestoreJob()
    local session=S.session
    local report=session and session.comparison
    if not report or report.single then return end
    local job=newJob("restore",report)
    for i=#session.order,1,-1 do
        local key=session.order[i]
        local current,prior=session.holds[key],report.prior[key]
        if current~=prior then
            local h=current or prior
            local slots=job.media[h.scope]
            enqueue(job,h.scope,key,shared(h.scope),slots and slots[h.path])
        end
    end
    return finishQueue(job)
end

local function plan(job)
    local now=_G.GetTimePreciseSec
    local deadline=now and now()+.008
    for _=1,deadline and 10 or 5 do
        local item=job.parts[job.at]
        if not item then break end
        local source=job.report.source
        if job.report.picked then source=job.report.tray.themes[G.Key(item)] end
        local piece=planPiece(item,source,job.report,job.cache)
        if job.report.invalid then return nil,job.report.invalid end
        if piece then queuePiece(job,piece) end
        job.at=job.at+1
        if deadline and now()>=deadline then break end
    end
    if job.at<=#job.parts then return false end
    job.parts,job.cache=nil,nil
    finishQueue(job)
    job.phase,job.at="apply",1
    local ok,why=S.CompareLooks(function() return true,job.report end)
    if not ok then return nil,why end
    return #job.groups==0
end

local function applyGroup(job,group)
    return S.ComparisonBatch(job.report,"Apply."..group.scope,function()
        for _,piece in ipairs(group.items) do
            local done,problem=writePiece(piece,job.report,not group.all,true)
            if not done then return false,problem end
        end
        return true
    end)
end

-- On these hosts InfoPanel and Nameplates refresh the entire module
-- after each path. Preserve every notification and path-specific action,
-- but paint their final state just once before this update returns.
-- Daylight validates each Wrap by scanning globals and its own tables.
-- Register once per scope per pass. Between updates the wrappers simply
-- forward calls. Never keep one while comparing the finished look.
local styleEpoch=0
local tested=host.VERSION=="3.0.2" or host.VERSION=="3.0.1" or host.VERSION=="3.0" or host.VERSION=="2.8.6"
if tested and type(host.On)=="function" then
    host.On("StyleChanged",function() styleEpoch=styleEpoch+1 end)
end

local function collect(draw,original,...)
    local session=draw.session
    if not session or session~=S.session or session.hudDispatch~=draw.tag then
        return original(...)
    end
    local mod,path,hold=...
    local n=select("#",...)
    if (draw.scope=="Nameplates" and n==0) or (draw.scope=="InfoPanel" and n==1 and mod==draw.mod) then
        draw.paint=true
        return
    end
    if draw.slots and mod==draw.mod and type(path)=="string" and (n==2 or n==3 and hold==true) then
        -- UnitFrames already queues the reach of each path with hold=true.
        -- A real media write has also scheduled a complete style redraw.
        -- Let that redraw flush the accumulated work, even for the last
        -- path in this batch. A planned but skipped slot doesn't qualify.
        if draw.slots[path] then draw.media=true end
        if draw.media and not hold and draw.epoch==styleEpoch and not host.Options.sliderHeld then
            draw.wait=true
            return original(mod,path,true)
        end
    end
    return original(...)
end

-- The chat follows InfoPanel via SettingChanged, even when changing a
-- meter's text color. Let each event run, sharing only its no-arg layout
-- call. Chat's own changes still take their usual path.
local function watchChat(draw)
    local mod=host:GetModule("Chat")
    local chat=mod and mod.enabled and mod.ns and mod.ns.Chat
    if type(chat)~="table" or type(chat.Layout)~="function" then return end
    local ok,handle=pcall(me.Wrap,chat,"Layout",function(original,...)
        local session=draw.session
        if session and session==S.session and session.hudWriting==draw.tag and select("#",...)==0 then
            draw.layout=true
            return
        end
        return original(...)
    end)
    if ok and handle then draw.chat,draw.chatHandle=chat,handle end
end

local function drawLabel(draw) return draw.tag end
local install=S.Watch("LookPreview","HUD.Wrap",function(draw)
    local ok,handle=pcall(me.Wrap,draw.target,"Refresh",function(original,...)
        return collect(draw,original,...)
    end)
    if not ok or not handle then return end
    draw.handle=handle
    if draw.scope=="InfoPanel" then watchChat(draw) end
end,drawLabel)

local function watchDraw(job,draws,group,restoring)
    local scope=group.scope
    if scope~="InfoPanel" and scope~="Nameplates" and not group.slots then return end
    if not tested or type(me.Wrap)~="function" or type(me.Unhook)~="function"
        or type(host.Batch)~="function" or type(host.SafeCall)~="function" then return end
    local draw=job.redraws[scope]
    if draw and (draw.session or not draw.handle) then return end
    -- An isolated panel or plate edit has no second redraw to combine.
    -- Angled ends can write two paths. The media pass runs separately.
    if not draw and not group.slots and #group.items==1 then
        local piece=not restoring and group.items[1]
        local following=job.groups[job.at+1]
        if not (piece and (#piece.pending>1 or piece.pending[1].row.type=="ends"))
            and not (following and following.scope==scope and not following.all) then return end
    end
    local mod=host:GetModule(scope)
    local ns=mod and mod.ns
    if type(ns)~="table" or not mod.enabled then return end
    if group.slots then
        if type(mod.OnSettingsChanged)~="function" or type(mod.OnStyleChanged)~="function"
            or not host.Options or type(host.On)~="function" or type(host.NotifyStyleChanged)~="function"
            or not _G.C_Timer or type(_G.C_Timer.After)~="function" then return end
    elseif mod.OnSettingsChanged then return end
    local target=ns
    if scope=="Nameplates" then target=ns.Manager end
    if type(target)~="table" or type(target.Refresh)~="function" then return end
    if not draw then
        draw={scope=scope,mod=mod,target=target,slots=group.slots,tag=(restoring and "Restore." or "Apply.")..scope}
        job.redraws[scope]=draw
        install(draw)
        if not draw.handle then return end
    elseif mod~=draw.mod or target~=draw.target then
        return
    end
    draw.session,draw.epoch=S.session,styleEpoch
    draw.paint,draw.layout,draw.media,draw.wait=nil,nil,nil,nil
    draws[#draws+1]=draw
end

local refresh=S.Watch("LookPreview","HUD.Refresh",function(draw)
    if draw.paint or draw.wait then
        if draw.scope=="Nameplates" then host.SafeCall(draw.target.Refresh)
        else host.SafeCall(draw.target.Refresh,draw.mod) end
    end
    if draw.layout then host.SafeCall(draw.chat.Layout) end
end,drawLabel)

-- Shared by normal completion and all exits through Gallery.clearJob,
-- including a cancel between updates. A restore owns a separate set.
function G.ReleaseDraws(job)
    local redraws=job and job.redraws
    if not redraws then return end
    job.redraws=nil
    for _,draw in pairs(redraws) do
        draw.session=nil
        if draw.chatHandle then pcall(me.Unhook,draw.chatHandle) end
        if draw.handle then pcall(me.Unhook,draw.handle) end
    end
end

local function finishDraws(draws)
    -- Disarm every scope before painting. No writes, dispatch flags or
    -- delayed refresh requests accumulate across frames.
    for _,draw in ipairs(draws) do draw.session=nil end
    for _,draw in ipairs(draws) do
        if draw.paint or draw.layout then refresh(draw) end
        if draw.wait then
            -- The normal style timer was queued before this check. If it
            -- never fires, refresh the current module from its live data.
            local function fallback()
                if draw.epoch==styleEpoch and draw.mod.enabled and host:GetModule(draw.scope)==draw.mod then
                    refresh(draw)
                end
            end
            if not pcall(_G.C_Timer.After,0,fallback) then fallback() end
        end
    end
end

local function advance(job,draws)
    local restoring=job.phase=="restore"
    local now=_G.GetTimePreciseSec
    local deadline=now and now()+(restoring and .006 or .010)
    local n=0
    while job.at<=#job.groups do
        local group=job.groups[job.at]
        watchDraw(job,draws,group,restoring)
        local ok,why
        if restoring then
            ok,why=S.RestoreKeys(job.report,group.scope,group.items)
        else
            ok,why=applyGroup(job,group)
        end
        if not ok then return nil,why end
        if restoring or group.all or group.items[1].done then job.at=job.at+1 end
        local following=job.groups[job.at]
        if not following then break end
        -- Let small apply batches share an update across module boundaries.
        -- Keep coalesced redraws separate and finish all media together.
        -- Every batch closes before control can return to the client.
        n=n+1
        if not group.media and (group.all or following.all or restoring and following.scope~=group.scope
            or n>=6 or not deadline or now()>=deadline) then return false end
    end
    return true
end

function G.StepHUD(job)
    if job.report.picked and job.phase~="restore" and (job.report.tray~=S.session.tray
        or job.report.revision~=job.report.tray.revision) then
        return nil,"Picks changed. Try them again."
    end
    if job.phase=="plan" then
        local done,why=plan(job)
        if done then job.report.finished=true end
        return done,why
    end
    local draws={}
    local ran,done,why=pcall(advance,job,draws)
    if not ran or done~=false then G.ReleaseDraws(job) end
    finishDraws(draws)
    if not ran then error(done,0) end
    if not done then return done,why end
    if job.phase=="restore" then
        local ok,reason=S.EndComparison()
        if not ok then return nil,reason end
    else
        job.report.finished=true
    end
    return true
end
