-- A gallery destination is a group of Daylight rows on a specific HUD owner.
-- The profile never gets to choose the scope, frame, row type or setter.
local _, S = ...
if not S.api then return end
local G = { imports = {} }
S.Gallery = G
local host, api = _G.DaylightUI, S.api

local function keys(words)
    local t = {}
    for word in words:gmatch("%S+") do t[word] = true end
    return t
end
local aura = keys("auras buffs debuffs cc a1 a2 a3 a4")
local title = { power = "power bar", health = "health bar", auras = "auras" }
local default = { unit = "health", cast = "cast", plate = "health", bar = "layout" }
local function ownerLabel(t)
    if t.family == "unit" and (t.key == "target" or t.key == "player" or t.key == "pet" or t.key == "focus") then
        return t.title .. " frame"
    end
    if t.family == "cast" then return t.title .. " bar" end
    return t.title
end

function G.Describe(t, slot)
    if not t then return end
    slot = slot or "whole"
    if slot ~= "whole" and not (title[slot] and (t.family == "unit" or t.family == "plate")) then return end
    local label = slot == "whole" and ownerLabel(t) or t.title .. " " .. title[slot]
    return { family = t.family, key = t.key, slot = slot, id = t.family .. "/" .. t.key .. "/" .. slot,
        label = label, part = slot == "whole" and (t.part or default[t.family]) or slot == "auras" and "buffs" or slot }
end

function G.Clicked(t, part)
    if t.family == "unit" or t.family == "plate" then
        if part == "power" or part == "powerText" then return G.Describe(t, "power") end
        if aura[part] then return G.Describe(t, "auras") end
        if t.key == "player" and (part == "health" or part == "percent") then return G.Describe(t, "health") end
    end
    return G.Describe(t)
end

function G.Variants(t)
    if t.family == "unit" or t.family == "plate" then return { "whole", "health", "power", "auras" } end
    return { "whole" }
end

-- Do not transfer activation, clicks, bindings, paging, data sources, filters,
-- attachment or mover state. Text and icon offsets within a component are local.
local skip = keys([[enabled enabledInRaid shown visible visibility at from x y anchor attach attachY attachX
    detached dock side strata clickThrough unlocked follow powerAt powerWidth powerX powerY powerAnchor
    showPower showHealth showSolo hideSelf sortBy showInRaid privateAuras followPlayer autoPage
    prowlBar predictHeals predictAbsorbs showThreat showDispel dispelOnlyMine hideBlizzardFrames
    classFilter target focus hideOutOfCombat hideInCombat tooltips inCombat inInstance inGroup mode
    anchorTo snap lock matchInfo matchBars scaleWithUI matchMap useServer hideDone
    fitFrame ownFade portraitOwnFade powerOwnFade leaderHideInCombat roleHideInCombat roleHideDamage
    hideFullHealth hideFullPower executePct stopCue buffTips debuffTips buffHide debuffHide buffOnly
    debuffOnly buffBoss debuffBoss buffMaxTime debuffMaxTime showMe costPreview druidMana]])
local avoid = keys([[paging filters history links behavior whispers messages visibility allMeters
    journal navigation reminder raidBuffs selfBuffs consumables]])
local chat = keys([[width height lineSpacing outline align tabSize inputSizeOwn inputSize topLine tabDots
    sideWidth sideHeight sideLineSpacing sideFontSize fontSize textSize backgroundOpacity opacity]])
local bar = keys([[size icons rows pad height vertical scale buttonSize gap spacing columns reverse
    hideBorder textSize keybindSize countSize cooldownSize]])
local frame = keys([[style slant slantLeft slantOuter ownAngle lean separatorPx frameStyle showSeparator
    fillVertical spacing perLine groupSpacing rows direction growLeft growUp borderPx cornerPx]])
local mapKeys = keys("size shape noBox")
local function begins(s,p) return s:sub(1,#p) == p end
local function visual(t, r, part, k)
    if not part or not S.parts[part] or avoid[part] then return false end
    local p = r.path
    local tail = p:match("([^.]+)$")
    if r.reload or r.restart or not tail or skip[tail] and not p:match("%.tab%.") then return false end
    if p:match("[Ff]ade%.") or p:match("[Ss]ound") or p:match("[Cc]licks?%.")
        or p:match("[Bb]inding") or p:match("[Mm]acro") or p:match("[Ff]ilter") or p:match("[Ll]ist$")
        or p:match("[Mm]over") or p:match("[Dd]etach") or p:match("[Aa]ttach") then return false end
    if t.family == "unit" then
        if p:match("%.indicators%.i%d+%.spell$") or p:match("%.indicators%.i%d+%.show$") then return false end
        if (tail == "buffs" or tail == "debuffs") and aura[part] then return false end
        if part == "frame" then return frame[k] end
        if part == "group" then return frame[k] end
        return part ~= "raidPets" and part ~= "threat"
    end
    if t.family == "cast" then return begins(p,t.key .. ".") and tail ~= "spot" end  -- casts.fill is shared
    if t.family == "bar" then return bar[k] end
    if t.family == "plate" then
        -- The shared plate border also initializes hidden state on first use.
        -- It has no reversible per-side representation.
        if begins(p, "frameStyle.") or p == "buffs" or p == "debuffs" or p == "cc" or p == "defensives"
            or p == "powerShow" or p == "casterBar" or p == "comboPoints" then return false end
        return part ~= "frame" and part ~= "others" and part ~= "threat" or frame[k]
    end
    if t.family == "meter" then return begins(p,t.prefix) end
    local key = t.key
    if t.scope == "Chat" then
        if (key == "chatSide") ~= begins(p,"side") then return false end
        return chat[p] or part == "shell" or p == "media.font"
    elseif key == "map" then
        return part ~= "map" or mapKeys[k]
    elseif key == "quests" then
        return part == "colors" or part == "text" or part == "shell" or p == "width" or p == "maxHeight"
            or p:match("[Ss]pacing$") or p:match("[Gg]ap$") or p:match("[Pp]adding$")
    elseif key == "swing" then
        return p ~= "swing.inCast" and p ~= "swing.mainHand" and p ~= "swing.offHand"
            and p ~= "swing.ranged" and p ~= "swing.queue"
    elseif key == "buffs" or key == "debuffs" then
        return p ~= "settings.consolidateOnlyGroup" and p ~= "settings.consolidateOnlyRaid"
            and not p:match("sortOrder$") and not p:match("privateAuras$")
    elseif key == "reminders" then
        return part ~= "reminder" and part ~= "consumables" and part ~= "raidBuffs" and part ~= "selfBuffs"
            or p:match("^settings%.reminder%.[^.]+$") and (p:match("[Ss]ize$") or p:match("[Cc]olor$")
            or p:match("[Ff]ont$") or p:match("[Gg]ap$") or p:match("shape$") or p:match("borderPx$"))
    end
    if part == "slots" then return false end
    -- Other HUD pages mix presentation and gameplay. Restrict them to visual rows.
    local suffix = tail:lower()
    return part == "shell" or part == "effects" or part == "colors" or r.type == "color"
        or r.type == "gradient" or begins(p,"media.") or p:find(".media.",1,true)
        or suffix:match("height$") or suffix:match("width$") or suffix:match("size$")
        or suffix:match("spacing$") or suffix:match("font$") or suffix:match("texture$")
        or suffix:match("alpha$") or suffix:match("color$") or suffix:match("gap$") or suffix:match("opacity$")
end

-- A row can belong to the whole frame and one child. Classify once when
-- reading a profile instead of repeating the same work for every slot.
function G.Slots(t, r)
    local part, k = S.ComponentPart(t, r)
    if not visual(t, r, part, k) then return end
    if t.family == "unit" or t.family == "plate" then
        if aura[part] then return "auras" end
        if part == "power" or part == "powerText" then return "whole","power" end
        if (part == "health" or part == "percent") and k ~= "width" and k ~= "height" then
            return "whole","health"
        end
    end
    return "whole"
end

function G.Owns(t, slot, r)
    local a,b = G.Slots(t,r)
    return slot and (slot == a or slot == b) or false
end

local priority = { ["unit/player/power"] = 1, ["unit/player/health"] = 2, ["unit/target/whole"] = 3,
    ["unit/party/whole"] = 4, ["cast/playerCastbar/whole"] = 5, ["unit/raid/whole"] = 6 }
function G.TargetList()
    local list, seen = {}, {}
    for _, category in ipairs(S.HUDMenu()) do
        for _, item in ipairs(category.children) do
            local t = item.target
            local owner = t.family .. "/" .. t.key
            if not seen[owner] then
                seen[owner] = true
                list[#list + 1] = t
            end
        end
    end
    return list
end

function G.Order(a, b)
    local x, y = priority[a.id] or 9, priority[b.id] or 9
    if x ~= y then return x < y end
    if a.label ~= b.label then return a.label < b.label end
    return a.id < b.id
end

local rowsFor = S.Watch("LookParts","Settings.Rows",function(scope,meter)
    return api.SettingRows(scope,meter)
end,function(scope) return scope end)
local function unitOwner(path)
    local group=path:match("^([^.]+)%.")
    if group then return (group:gsub("Auras$",""):gsub("Text$","")) end
end
function G.Rows(cache, t)
    local key = t.scope .. "/" .. (t.meter or "")
    if not cache[key] then
        local rows = rowsFor(t.scope,t.meter)
        local map, groups = {}, {}
        for _, r in ipairs(rows) do
            if r.path and r.scope == t.scope then
                map[r.path] = r
                local group
                if t.scope == "UnitFrames" then
                    group = unitOwner(r.path)
                elseif t.scope == "ActionBars" then group = r.path:match("^(bars%.[^.]+)%.") end
                if group then
                    local list = groups[group]
                    if not list then list = {} groups[group] = list end
                    list[#list+1] = r
                end
            end
        end
        cache[key] = { list = rows, map = map, groups = groups }
    end
    return cache[key]
end

-- Snapshot only host paths and their order. Visibility, ownership, choices
-- and values are always read from Daylight when the component is tried.
local pathsFor = S.Watch("LookParts","Settings.Index",function(scope,prefix,reader)
    local index={list={},map={},groups={}}
    local definitions=host.Options.Rows(scope,prefix)
    if reader then reader.definitions=definitions end
    for order,def in ipairs(definitions) do
        local path,item=def.path,def.item
        if path and item and def.scope==scope then
            local ref={path=path,order=order,raw=not (item.get or item.invert or item.ends),
                dropdown=item.type=="dropdown",page=def.page.id}
            index.map[path]=ref
            local owner
            if scope=="UnitFrames" then owner=unitOwner(path)
            elseif scope=="ActionBars" then owner=path:match("^(bars%.[^.]+)%.") end
            if owner then
                local group=index.groups[owner]
                if not group then group={} index.groups[owner]=group end
                group[#group+1]=ref
            end
            index.list[#index.list+1]=ref
        end
    end
    return index
end,function(scope) return scope end)

local function layout(cache,t,reader)
    local owner=S.session or cache
    if not owner.lookPaths then owner.lookPaths={} end
    local prefix=t.family=="meter" and t.prefix or nil
    local key=t.scope.."/"..(prefix or "")
    if reader or not owner.lookPaths[key] then owner.lookPaths[key]=pathsFor(t.scope,prefix,reader) end
    return owner.lookPaths[key]
end

-- The temporary reader borrows definitions from Daylight's ordered catalog.
-- Only the path index outlives the import. The document receives plain values,
-- never definitions, widgets, functions or live availability decisions.
local sourceRows = S.Watch("LookParts","Settings.Rows",function(reader,t)
    local index=reader.index
    local refs=t.scope=="UnitFrames" and (index.groups[t.key] or {}) or G.Candidates(index,t)
    local list,map={},{}
    for _,ref in ipairs(refs) do
        local def=reader.definitions[ref.order]
        local item=def.item
        local r={scope=t.scope,path=ref.path,page=def.page.id,order=ref.order,
            type=item.ends and "ends" or item.type, reload=item.reload==true, restart=item.restart~=nil}
        local primary,child=G.Slots(t,r)
        if primary then
            r.primary,r.child,r.definition=primary,child,def
            r.invert,r.alpha=item.invert==true,item.alpha==true
            r.min,r.max=item.min,item.max
            host.Options.Within(def,function()
                r.value=host.Options.Get(def.page,item)
                S.ReadChoices(r,item)
            end)
            list[#list+1]=r
            map[r.path]=r
        end
    end
    return {list=list,map=map,groups={[t.key]=list}}
end,function(_,t) return t.scope end)

function G.ForTarget(cache,t)
    local O=host.Options
    if not (O and O.Rows and O.Within and O.Get and O.Saves) then return G.Rows(cache,t) end
    local key="source/"..t.scope.."/"..(t.meter or "")
    local reader=cache[key]
    if not reader then
        reader={}
        reader.index=layout(cache,t,reader)
        cache[key]=reader
    end
    return sourceRows(reader,t)
end

-- A power bar often changes only a few of the player's hundreds of
-- controls. Use cheap storage comparisons for plain paths and materialize
-- only the changed rows plus the ones needed to resolve inheritance.
function G.PreviewRows(cache,t)
    if not (host.Options and host.Options.Rows) then
        local rows=G.ForTarget(cache,t)
        return G.Candidates(rows,t),rows.map
    end
    local index=layout(cache,t)
    local map=setmetatable({},{__index=function(self,path)
        local ref=index.map[path]
        if not ref then return end
        local r=S.CurrentRow(t.scope,path,ref.order)
        if r then r.order=ref.order self[path]=r end
        return r
    end})
    local refs=t.scope=="UnitFrames" and (index.groups[t.key] or {}) or G.Candidates(index,t)
    return refs,map
end

function G.Candidates(rows,t)
    if t.family == "unit" or t.family == "cast" or t.family == "bar" then
        return rows.groups[t.key] or {}
    end
    return rows.list
end

-- Profiles store booleans for both angled ends and inverted toggles. Use
-- the same host mapping that the temporary-write path uses in reverse.
function G.Value(module, r, mapping)
    local value = host.DB.GetPath(module, r.path)
    if r.type == "ends" then
        local rev = mapping and mapping[1][1]
        local option = r.definition or host.Options.FindRow(r.scope, r.path)
        local ends = option and option.item.ends
        if not rev or not ends or type(value) ~= "boolean" or not host.Style.EndGlyph then return end
        return host.Style.EndGlyph(ends.side, value, host.DB.GetPath(module, rev))
    end
    if r.invert then
        if type(value) ~= "boolean" then return end
        return not value
    end
    return value
end
