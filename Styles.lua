-- Account-wide recent styles. Only validated appearance values leave the
-- source. Pasting walks the destination's live catalog, never clipboard keys.
local _,S=...
local G,api=S.Gallery,S.api
if not G then return end
local C={limit=12}
S.Styles=C

local function words(s)
    local out={}
    for k in s:gmatch("%S+") do out[k]=true end
    return out
end

-- Keep dimensions, positions, counts of game elements, visibility, text
-- content and bindings at the destination. A stop count belongs to a color.
local fields=words([[
    slant slantLeft slantOuter powerSlant powerSlantBoth powerOwnAngle powerLean
    ownAngle lean flip outline style frameStyle gradientBorder heavyBorder shadowColor
    colorHealth colorPower healthColor powerColor backHealth backPower backMode
    nameColorBy numberColor colorBy barMode fill castFill glowPart windowTint
    shape portraitShape portraitLook borderColor executeStyle gradient colors paint
    headerMode headerLineMode windowTintColor colorMode
]])
local function visual(path,r)
    local tail=path:match("([^.]+)$")
    if not tail then return false end
    if r.type=="color" or r.type=="gradient" or r.type=="ends" then return true end
    if path:match("^media%.") or path:find(".media.",1,true) then return true end
    if tail=="count" then return path:match("[Gg]radient%.count$")~=nil end
    local k=tail:lower()
    if k:match("color$") or k:match("alpha$") or k:match("brightness$") or k:match("bright$")
        or k:match("opacity$") or k:match("texture$") or k:match("font$") or k:match("strength$") then return true end
    if tail=="own" and path:match("shell%.own$") then return true end
    return fields[tail] or false
end

local function relative(t,path)
    local prefix
    if t.family=="hud" then return path end
    if t.family=="meter" then prefix=t.prefix
    elseif t.family=="plate" and t.key=="" then prefix=""
    elseif t.family=="unit" and path:sub(1,#t.key+6)==t.key.."Auras." then
        return "auras."..path:sub(#t.key+7)
    else prefix=t.key.."." end
    if path:sub(1,#prefix)==prefix then return path:sub(#prefix+1) end
end

local function compatible(style,d)
    return style.family==d.family and style.slot==d.slot and (d.family~="hud" or style.key==d.key)
end
C.Compatible=compatible

local function valid(item)
    if type(item)~="table" or type(item.family)~="string" or type(item.key)~="string"
        or type(item.slot)~="string" or type(item.values)~="table" or not next(item.values)
        or type(item.label)~="string" or item.label:find("[|%c]") or #item.label>200 then return false end
    for path,v in pairs(item.values) do
        if type(path)~="string" or path:find("[|%c]") then return false end
        local kind=type(v)
        if kind=="table" then
            if not S.ValidValue({type="color",alpha=true},v) and not S.ValidValue({type="gradient"},v) then return false end
        elseif kind=="string" then
            if v:find("[|%c]") or #v>256 then return false end
        elseif kind~="number" and kind~="boolean" then return false end
    end
    return true
end

function C.Items()
    local db=_G.SnippetsClipboard
    if db==nil then return {} end
    if type(db)=="table" and db.version==1 and S.Library.array(db.items) and #db.items<=C.limit then
        for _,item in ipairs(db.items) do
            if not valid(item) then return {},"Damaged style data. Clipboard left intact." end
        end
        return db.items
    end
    return {},"Unsupported clipboard. Saved styles left intact."
end

local function sourceName(d)
    if d.family=="meter" then return "Meter" end
    return d.label
end

local function capture(t,d)
    local doc,why=G.Snapshot(t)
    local piece=doc and doc.index[d.id]
    if not piece then return nil,why or "No copyable appearance on this component." end
    local item={family=d.family,key=d.key,slot=d.slot,label=sourceName(d),values={}}
    if d.family=="meter" then item.prefix=t.prefix end
    -- Local copies of inherited gradients and media make the clipboard
    -- useful on another character. Leave unresolvable host modes intact.
    local values=piece.values
    for _,set in pairs(piece.localize) do
        for path,v in pairs(set) do values[path]=v end
    end
    for path,v in pairs(values) do
        if relative(t,path) then
            local r=S.CurrentRow(t.scope,path)
            if r and G.Owns(t,d.slot,r) and visual(path,r) and S.ValidValue(r,v) then
                item.values[path]=v
            end
        end
    end
    if not valid(item) then return nil,"No copyable styling here. Size, position and visibility stay yours." end
    return item
end

function C.Copy(t,d)
    local items,why=C.Items()
    if why then return false,why end
    local item
    item,why=capture(t,d)
    if not item then return false,why end
    for i,other in ipairs(items) do
        if other.family==item.family and other.key==item.key and other.slot==item.slot
            and S.Equal(item.values,other.values) then table.remove(items,i) break end
    end
    table.insert(items,1,item)
    if #items>C.limit then table.remove(items) end
    _G.SnippetsClipboard={version=1,items=items}
    return true,"Copied "..item.label..". Click a destination."
end

function C.Remove(item)
    local items,why=C.Items()
    if why then return false,why end
    for i,other in ipairs(items) do
        if item==other then
            table.remove(items,i)
            if #items==0 then _G.SnippetsClipboard=nil end
            return true,"Removed from Clipboard."
        end
    end
    return false,"Choose the style again."
end

-- Derive portable field names from the approved owner prefix. Unknown or
-- unrelated paths in old clipboard data never become candidate settings.
local function transfer(style,t,d)
    if not valid(style) or not compatible(style,d) then return nil,"Choose a matching component." end
    local lock=G.Locked(d)
    if lock then return nil,"Unlock "..G.LockLabel(lock).." first." end
    if not S.CheckDraft() or S.Blocked() or not api.IsModuleEnabled(t.scope) then
        return nil,"This destination is unavailable."
    end
    local source={family=style.family,key=style.key,prefix=style.prefix}
    if style.family=="meter" then
        -- Meter ids can differ across characters. The source prefix is
        -- only used to read the stored copy, never to build a write.
        if type(style.prefix)~="string" then return nil,"Missing meter style." end
    end
    local normalized={}
    for path,v in pairs(style.values) do
        local k=relative(source,path)
        if k then normalized[k]=v end
    end
    local item={family=d.family,key=d.key,slot=d.slot,id=d.id,part=d.part,
        label=d.label,name="Style from "..style.label,values={},localize={},skipped=0}
    local rows=G.ForTarget({},t)
    for _,r in ipairs(G.Candidates(rows,t)) do
        local key=relative(t,r.path)
        local v=normalized[key]
        if v~=nil and visual(r.path,r) and G.Owns(t,d.slot,r) then
            if S.ValidValue(r,v,r.definition) and S.RawValues(r,v,r.definition) then
                item.values[r.path]=v
            else item.skipped=item.skipped+1 end
        end
    end
    if not next(item.values) then return nil,"No matching Daylight style controls." end
    return item
end

function C.Try(style,t,d)
    if S.gallery or not S.session or S.session.conflict then return false,"Return to Quick Edit first." end
    if S.session.comparison then
        local ok,why=S.EndComparison()
        if not ok then return false,why end
    end
    local item,why=transfer(style,t,d)
    if not item then return false,why end
    return G.Preview({item},true,true)
end
