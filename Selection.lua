-- A lock belongs to one named draft. Only component ids are saved.
-- Picks are session-local snapshots. Never put imports or picks in the book.
local _, S = ...
local G, api = S.Gallery, S.api
if not G then return end
local host=_G.DaylightUI

local function split(id)
    if type(id) ~= "string" or id:find("[|%c]") then return end
    return id:match("^(%a+)/(.*)/(%a+)$")
end

function S.ValidLocks(locks)
    if type(locks)~="table" then return false end
    for id,on in pairs(locks) do
        local family,_,slot = split(id)
        if not family or on~=true or not (slot=="whole" or slot=="power" or slot=="health" or slot=="auras") then
            return false
        end
    end
    return true
end

local function locks()
    local active = S.session
    if active and not active.invalid then return active.draft.locks end
end

function G.LockLabel(id)
    local family,key,slot = split(id)
    local t = family and S.DraftTarget({family=family,key=key})
    local d = t and G.Describe(t,slot)
    return d and d.label or "Unavailable component"
end

-- Quick Edit recognizes each health bar, even on frames where a click in
-- Explore normally selects the entire frame.
function G.EditorPart(target,part)
    if (target.family=="unit" or target.family=="plate") and (part=="health" or part=="percent") then
        return G.Describe(target,"health")
    end
    return G.Clicked(target,part)
end

function G.Locked(d)
    local set = locks()
    if not set or not d then return end
    local parent = d.family.."/"..d.key.."/whole"
    if set[parent] then return parent end
    if set[d.id] then return d.id end
end

function G.LockList()
    local list={}
    for id in pairs(locks() or {}) do list[#list+1]={id=id,label=G.LockLabel(id)} end
    table.sort(list,function(a,b) return a.label<b.label end)
    return list
end

function G.ToggleLock(d)
    local session=S.session
    if not session or session.invalid or not S.CheckDraft() or S.Blocked() or session.comparison
        or session.busy or S.gallery and S.gallery.work then return false,"Return to your draft to change locks." end
    local set=locks() or {}
    local id=d.id
    if set[id] then
        set[id]=nil
    else
        local t=S.DraftTarget(d)
        local actual=t and G.Describe(t,d.slot)
        if not actual or actual.id~=id or session.conflict then return false,"This component is unavailable." end
        local parent=G.Locked(d)
        if parent then return false,"Unlock "..G.LockLabel(parent).." first." end
        set[id]=true
    end
    session.draft.locks=next(set) and set or nil
    session.lockOwners=nil
    S.Library.store(session)
    return true,(set[id] and "Locked " or "Unlocked ")..G.LockLabel(id).."."
end

-- Resolve the owner once per lock change. A path can be exposed by more
-- than one panel (shared meter controls, all casts, personal display).
local function owners()
    local session=S.session
    if session.lockOwners and session.lockOwners.slot==session.draft then return session.lockOwners end
    local result={slot=session.draft}
    for id in pairs(locks()) do
        local f,k,slot=split(id)
        local t=S.DraftTarget({family=f,key=k})
        if t then result[#result+1]={target=t,slot=slot,id=id} end
    end
    session.lockOwners=result
    return result
end

-- Only some global gradient groups have a bounded set of consumers.
-- Class gradients and accents also paint implicit skins, so keep those
-- protected when their full reach cannot be established.
function G.PairGroup(key)
    if not key or not host.Gradients or not host.Gradients.Keys then return end
    for _,group in ipairs({"power","swing","cast","threat"}) do
        for _,v in ipairs(host.Gradients.Keys(group) or {}) do if v==key then return group end end
    end
end

local function formBars(t) return t.family=="hud" and t.key=="druid" end

function G.PowerMode(t)
    if t.family=="plate" then
        local own=t.key=="friendly" and api.GetSetting(t.scope,"friendly.powerColor")
        return own or api.GetSetting(t.scope,"powerColor")
    end
    local mode=api.GetSetting("UnitFrames",t.key..".colorPower")
    if formBars(t) or (t.key=="personal" and mode=="player") then
        mode=api.GetSetting("UnitFrames","player.colorPower")
    end
    return mode or "global"
end

local function globalHit(t,slot,r)
    local group=G.PairGroup(r.pair)
    if group=="power" then
        if slot~="whole" and slot~="power" then return false end
        if t.family~="unit" and t.family~="plate" and not formBars(t) then return false end
        local mode=G.PowerMode(t)
        if t.family=="plate" then return mode~="custom" and mode~="customGradient" end
        if mode=="global" then mode=api.GetSetting("UnitFrames","colors.power") end
        return not mode or mode=="gradient"
    end
    if group=="swing" then return t.family=="hud" and t.key=="swing" end
    if group=="cast" then return t.family=="cast" or (t.family=="plate" and slot=="whole") end
    if group=="threat" then return t.family=="plate" and slot=="whole" end
    return true
end

local function matches(t,slot,r)
    local part=S.ComponentPart(t,r)
    if not part then return false end
    return slot=="whole" or G.EditorPart(t,part).slot==slot
end

local function hits(owner,r)
    local t,slot,path=owner.target,owner.slot,r.path
    if r.scope=="general" then return globalHit(t,slot,r) end
    if t.scope~=r.scope then return false end
    if t.family=="plate" and t.key=="friendly" and not path:match("^friendly%.") then
        -- Friendly plates use the enemy setting when they lack their own
        -- top-level override. This includes the power fill and its media.
        local field=path:match("^[^.]+")
        return api.GetSetting(t.scope,"friendly."..field)==nil and matches(S.PlateTarget(false),slot,r)
    end
    if t.family=="unit" and t.key:match("^raid%d+$") and path:match("^raid[.AT]") then
        local mod=host:GetModule("UnitFrames")
        local shared=mod and mod.ns and mod.ns.RAID_SHARED
        if not shared or shared[path:match("^raid%.([^.]+)") or ""] or api.GetSetting(t.scope,t.key..".follow")~=false then
            return matches(S.UnitTarget("raid"),slot,r)
        end
    end
    if t.key=="personal" or formBars(t) then
        -- These slots inherit player textures and fonts when set to General.
        local media=host.Media
        if media and path:match("^player%.media%.") then
            for _,s in pairs(media.SLOTS or {}) do
                local parent=media.SLOTS[s.parent]
                if parent and parent.key==path and s.scope==t.scope and s.key:sub(1,#t.key+1)==t.key.."." then
                    local value=api.GetSetting(t.scope,s.key)
                    if (not value or value==media.GENERAL or value=="") and
                        (formBars(t) or matches(t,slot,{scope=t.scope,path=s.key,type="dropdown"})) then return true end
                end
            end
        end
    end
    if formBars(t) and (path:match("^player%.colorPower") or path:match("^colors%.power") or path:match("^colors%.rage")) then
        return true
    end
    if t.family=="unit" then
        if path:match("^colors%.") then
            if path:match("^colors%.power") then
                return (slot=="whole" or slot=="power") and G.PowerMode(t)=="global"
            elseif path:match("^colors%.rage") then
                return (slot=="whole" or slot=="power") and t.unit=="player"
            elseif path:match("^colors%.health") then return slot=="whole" or slot=="health" end
            return true
        end
        if t.key=="personal" and path:match("^player%.color") then
            local part=path:match("^player%.colorPower") and "power" or "health"
            return (slot=="whole" or slot==part) and
                api.GetSetting("UnitFrames",part=="power" and "personal.colorPower" or "personal.colorHealth")=="player"
        end
    end
    if t.family=="cast" and path:match("^casts%.") then return true end
    return matches(t,slot,r)
end

function S.LockedRow(r)
    if not locks() then return end
    for _,owner in ipairs(owners()) do
        if hits(owner,r) then return "Unlock "..G.LockLabel(owner.id).." first.",owner.id end
    end
end

function S.EntryLocked(entry)
    local set=locks()
    if not set then return end
    if entry.members then
        for _,child in ipairs(entry.members) do
            local why=S.EntryLocked(child)
            if why then return why end
        end
        return
    end
    if entry.family and entry.key then
        local id=entry.family.."/"..entry.key.."/whole"
        if set[id] then return "Unlock "..G.LockLabel(id).." first." end
    end
    for _,step in ipairs(entry.steps) do
        if not S.Equal(step.before,step.after) then
            local r=step
            -- Undo steps omit UI metadata. Several HUD pages can share
            -- one module with different owners, including UnitFrames
            -- (swing) and ActionBars (micro menu). Check by owner type.
            for _,owner in ipairs(owners()) do
                local t=owner.target
                if t.scope==step.scope and (t.family=="hud" or t.family=="meter" or t.family=="plate") then
                    r=S.CurrentRow(step.scope,step.path) or step
                    break
                end
            end
            local why=S.LockedRow(r)
            if why then return why end
        end
    end
end

function G.Tray()
    local session=S.session
    if not session.tray then
        session.tray={items={},checked={},chosen={},themes={},revision=0}
    end
    return session.tray
end

function G.Key(item) return item.source.."|"..item.id end

local function erase(tray,i)
    local item=table.remove(tray.items,i)
    local key=G.Key(item)
    tray.checked[key],tray.themes[key]=nil,nil
    if tray.chosen[item.id]==key then tray.chosen[item.id]=nil end
    tray.revision=tray.revision+1
end

function G.Pick(item,source)
    local tray=G.Tray()
    local k=G.Key(item)
    if tray.checked[k] then
        for i,it in ipairs(tray.items) do if G.Key(it)==k then erase(tray,i) return end end
    end
    tray.checked[k]=true
    tray.items[#tray.items+1]=item
    tray.themes[k]=source~=false
    tray.revision=tray.revision+1
end

function G.ClearPicks()
    S.session.tray=nil
    return G.Tray()
end

-- A successful trial consumes only the versions that actually changed
-- the draft. Keep alternatives and locked or unchanged picks available.
function G.FinishPicks(report)
    local tray,used=report.tray,{}
    for _,entry in ipairs(report.entries) do
        local id=entry.family.."/"..entry.key.."/"..entry.look
        used[id]=tray.chosen[id] or true
    end
    for i=#tray.items,1,-1 do
        local item=tray.items[i]
        local key=used[item.id]
        if key==true or key==G.Key(item) then erase(tray,i) end
    end
    return #tray.items
end

function G.PickTheme(item,source)
    local tray=G.Tray()
    local k=G.Key(item)
    if tray.checked[k] and tray.themes[k]~=source then
        tray.themes[k]=source
        tray.revision=tray.revision+1
    end
end

function G.ChooseVersion(item)
    local tray=G.Tray()
    tray.chosen[item.id]=G.Key(item)
    tray.revision=tray.revision+1
end

-- The active draft can still have an older pointer in history after a
-- Clear. Visit its live tray once and only read history for other drafts.
local function eachTray(fn)
    local session=S.session or S.suspended
    if not session then return end
    if session.tray then fn(session.tray,true) end
    for id,h in pairs(session.history) do
        if h.tray and (not session.draft or id~=session.draft.id) then fn(h.tray,false) end
    end
end

function G.Dropping(doc)
    local count,other=0,0
    local kept={}
    for _,it in ipairs(G.AllKept()) do kept[G.Key(it)]=true end
    eachTray(function(tray,current)
        for _,item in ipairs(tray.items) do
            if item.source==doc.id and not kept[G.Key(item)] then
                count=count+1
                if not current then other=other+1 end
            end
        end
    end)
    if count==0 then return 0 end
    local warning="Close again to release "..count..(count==1 and " unkept pick" or " unkept picks")
    return count,warning..(other>0 and " across drafts." or ".")
end

-- A kept copy can stand in for a closed import and vice versa. Discard
-- picks which no longer exist, including those in temporarily closed drafts.
function G.PrunePicks()
    local available={}
    for _,doc in ipairs(G.imports) do
        for _,it in ipairs(doc.pieces) do available[G.Key(it)]=it end
    end
    for _,it in ipairs(G.AllKept()) do available[G.Key(it)]=it end
    local function prune(tray)
        if not tray then return end
        for i=#tray.items,1,-1 do
            local item=tray.items[i]
            local kept=available[G.Key(item)]
            if kept then tray.items[i]=kept
            elseif not item.source:match("^self/") then erase(tray,i) end
        end
    end
    eachTray(prune)
end

-- Collection can hold every variation. A trial needs one explicit winner
-- per destination. A selected child owns its rows even when its values
-- equal the draft, so the parent can never paint over it.
function G.Mix()
    local tray=G.Tray()
    local mix={parts={},counts={},chosen=tray.chosen,children={},locked=0,overlap=false}
    for _,item in ipairs(tray.items) do
        mix.counts[item.id]=(mix.counts[item.id] or 0)+1
    end
    for _,item in ipairs(tray.items) do
        local id=item.id
        if G.Locked(item) then
            mix.locked=mix.locked+1
        elseif mix.counts[id]>1 and not tray.chosen[id] then
            mix.conflict=mix.conflict or id
        elseif mix.counts[id]==1 or tray.chosen[id]==G.Key(item) then
            mix.parts[#mix.parts+1]=item
            mix.children[id]=true
        end
    end
    for _,item in ipairs(mix.parts) do
        if item.slot=="whole" then
            local prefix=item.family.."/"..item.key.."/"
            if mix.children[prefix.."health"] or mix.children[prefix.."power"] then mix.overlap=true end
        end
    end
    return mix
end
