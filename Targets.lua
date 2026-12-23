-- Match the part under the pointer to whole groups of Daylight rows.
-- Keys here are filters only. Ranges, choices, state and values come from the host.
local _, S = ...
local api = S.api
if not api then return end

S.parts = {
    frame = "Frame", health = "Health bar", power = "Power bar",
    name = "Name", portrait = "Portrait", percent = "Health text", powerText = "Power text",
    level = "Level", role = "Role icon", leader = "Leader", marker = "Raid marker",
    crest = "Classification", rest = "Rest & combat", status = "Status icons",
    shell = "Border & glow", fade = "Fading", threat = "Threat", combo = "Combo points",
    buffs = "Buffs", debuffs = "Debuffs", cc = "Crowd control", auras = "Aura styling",
    cast = "Cast bar", icon = "Cast icon", spell = "Spell name", time = "Cast time",
    layout = "Bar layout", paging = "Bar paging", guild = "Guild", quest = "Quest",
    target = "Target style", others = "Other plates", execute = "Execute", indicators = "Indicators",
    t1 = "Extra text 1", t2 = "Extra text 2", t3 = "Extra text 3", t4 = "Extra text 4",
}

local titles = {
    player = "Player", target = "Target", focus = "Focus", pet = "Pet",
    targettarget = "Target of target", focustarget = "Focus target", pettarget = "Pet target",
    party = "Party frames", partyPet = "Party pets", partyTarget = "Party targets",
    raid = "Raid frames", raid20 = "Raid frames (20)", raid40 = "Raid frames (40)",
    arena = "Arena frames", personal = "Personal display",
}
local actions = {
    main = "Main action bar", bar2 = "Action bar 2", left = "Left action bar", right = "Right action bar",
    bar5 = "Action bar 5", bar6 = "Action bar 6", bar7 = "Action bar 7", bar8 = "Action bar 8",
    stance = "Stance bar", pet = "Pet bar", possess = "Possess bar", totem = "Totem bar",
}

function S.UnitTarget(key, unit)
    if not titles[key] then return end
    if key == "personal" then unit = "player"
    elseif not unit and not key:match("^party") and not key:match("^raid") and key ~= "arena" then unit = key end
    return { scope = "UnitFrames", family = "unit", key = key, title = titles[key], unit = unit }
end

function S.CastTarget(key)
    if key ~= "player" and key ~= "target" and key ~= "focus" and key ~= "party" then return end
    return { scope = "UnitFrames", family = "cast", key = key .. "Castbar", title = titles[key] .. " cast" }
end

function S.PlateTarget(friendly)
    return { scope = "Nameplates", family = "plate", key = friendly and "friendly" or "",
        title = friendly and "Friendly nameplates" or "Enemy nameplates" }
end

function S.ActionTarget(key)
    if not actions[key] then return end
    return { scope = "ActionBars", family = "bar", key = "bars." .. key, title = actions[key] }
end

local function starts(s, prefix)
    return s:sub(1, #prefix) == prefix
end

local function auraPart(k)
    local slot = k:match("^x([1-4])%.")
    if slot then return "a" .. slot end
    if starts(k, "debuff") or k == "maxDebuffs" then return "debuffs" end
    if starts(k, "buff") or k == "maxBuffs" or starts(k, "myBuff") or k == "maxMyBuffs" then return "buffs" end
    if starts(k, "cc") then return "cc" end
    return "auras"
end

local function castPart(k)
    if starts(k, "spell.") or starts(k, "castSpell.") then return "spell" end
    if starts(k, "time.") or starts(k, "castTime.") then return "time" end
    if k == "showIcon" or starts(k, "castIcon") then return "icon" end
    if starts(k, "shell.") then return "shell" end
    if starts(k, "fade.") then return "fade" end
    return "cast"
end

local function classify(k)
    if starts(k, "texts.") then return k:match("^texts%.(t[1-4])%.") end
    if k == "privateAuras" then return "debuffs" end
    if starts(k, "iconBorder.") then return "auras" end
    if starts(k, "auras.") then return auraPart(k:sub(7)) end
    if starts(k, "indicators.") then return "indicators" end
    if starts(k, "barFx.power.") or starts(k, "media.power") and k ~= "media.powerFont"
        or starts(k, "glowPower.") or starts(k, "colorPower") or starts(k, "backPower")
        or starts(k, "regen") or starts(k, "cost") or k == "showPower" or k == "ribbonGap"
        or k == "druidMana" then return "power" end
    if starts(k, "powerText") or k == "showPowerText" or k == "powerFormat" or k == "powerPercentSign"
        or k == "hideFullPower" or k == "media.powerFont" then return "powerText" end
    if starts(k, "power") then return "power" end
    if starts(k, "healthText") or starts(k, "percent") or k == "showPercent" or k == "hideFullHealth"
        or k == "bigNumber" or k == "media.healthFont" or k == "healthSize" or k == "healthFormat" then return "percent" end
    if starts(k, "portrait") or starts(k, "glowPortrait.") or starts(k, "classIcon") then return "portrait" end
    if starts(k, "name") or k == "showName" or k == "media.nameFont" or starts(k, "tab.")
        or k == "tabHeight" or k == "shortNames" then return "name" end
    if starts(k, "level") or k == "showLevel" or k == "media.levelFont" then return "level" end
    if starts(k, "role") or k == "showRole" then return "role" end
    if starts(k, "leader") or k == "showLeader" then return "leader" end
    if starts(k, "marker") or k == "showMarker" then return "marker" end
    if starts(k, "crest") or starts(k, "elite") or k == "showClassification" then return "crest" end
    if starts(k, "rest") or k == "showResting" or k == "showCombat" then return "rest" end
    if starts(k, "threat") or k == "showThreat" or k == "media.threatPctFont" then return "threat" end
    if starts(k, "combo") or starts(k, "media.combo") then return "combo" end
    if starts(k, "shell.") or starts(k, "frameStyle.") or starts(k, "plateGlow.") then return "shell" end
    if starts(k, "fade.") then return "fade" end
    if starts(k, "show") and k ~= "showHealth" or starts(k, "pvp") or starts(k, "dispel")
        or starts(k, "ready") or starts(k, "rez") or starts(k, "summon") then return "status" end
    if k == "width" or k == "height" or k == "fillVertical" or k == "reverseFill" or k == "showHealth"
        or starts(k, "health") or starts(k, "colorHealth") or starts(k, "backHealth")
        or starts(k, "barFx.health.") or starts(k, "media.health") or starts(k, "predict") then return "health" end
    return "frame"
end

local function platePart(k, page)
    if starts(k, "cast") or page == "Nameplates.cast" then return castPart(k) end
    if starts(k, "guild") then return "guild" end
    if starts(k, "quest") then return "quest" end
    if starts(k, "execute") or k == "media.execute" then return "execute" end
    if starts(k, "target") then return "target" end
    if starts(k, "others.") then return "others" end
    if starts(k, "back") then return "health" end
    if page == "Nameplates.auras" or starts(k, "myBuff") or k == "maxMyBuffs" then return auraPart(k) end
    return classify(k)
end

local sizes = { name = "name", power = "powerText", percent = "percent", big = "percent" }
local function section(target, row)
    local key, path = target.key, row.path
    if target.family == "hud" or target.family == "meter" then return S.HUDSection(target, row) end
    if target.family == "plate" and key == "" then
        if starts(path, "friendly.") then return end
        return platePart(path, row.page), path
    end
    if target.family == "cast" and path == "casts.fill" then
        row.label = "Fill (all casts)"
        return "cast", path
    end
    if not starts(path, key .. ".") then
        if target.family == "unit" then
            if starts(path, key .. "Text.") then return sizes[path:sub(#key + 6)], path end
            if starts(path, key .. "Auras.") then return auraPart(path:sub(#key + 7)), path end
        end
        return
    end
    local k = path:sub(#key + 2)
    if target.family == "plate" then return platePart(k, row.page), k end
    if target.family == "cast" then return castPart(k), k end
    if target.family == "bar" then
        if starts(k, "fade.") then return "fade", k end
        if starts(k, "paging.") or k == "autoPage" or k == "prowlBar" then return "paging", k end
        return "layout", k
    end
    if key == "party" or key:match("^raid") then
        if k == "perLine" or k == "spacing" or k == "groupSpacing" or k == "sortBy" or k == "hideSelf"
            or k == "showSolo" or k == "growUp" or k == "rows" or k == "growLeft" then return "group", k end
        if k:match("^pets%.") then return "raidPets", k end
    end
    return classify(k), k
end

-- Put high-frequency controls before the longer lists of effects.
local first = {
    health = "width height media.health colorHealth healthColor",
    power = "showPower power powerHeight powerAt powerWidth media.power colorPower powerColor",
    percent = "showPercent percent healthText healthFormat healthTextSize healthSize",
    name = "showName nameSize media.nameFont namePos nameColor",
    powerText = "showPowerText powerText powerTextSize powerFormat media.powerFont",
    portrait = "portrait portraitShape portraitLook portraitScale",
    cast = "enabled width height casts.fill castFill castHeight media.bar media.cast",
    layout = "size icons rows pad height vertical",
    swing = "enabled width height visibility attach inCast",
    map = "size shape enabled buttons drawer target focus",
    meter = "rowHeight rowGap icons rank header showTotal showRate showShare",
    frame = "width height style panelShown matchInfo databar.enabled databar.height",
    tracker = "matchMap width maxHeight growUp zoneNames compact",
    buffs = "iconSize spacing columns categoryGap attach attachY",
    debuffs = "iconSize spacing columns borderPx attach attachY",
    colors = "fill classColor barColor gradient",
    reminder = "settings.reminder.enabled settings.reminder.size settings.reminder.gap",
    xp = "xp.enabled xp.height xp.width xp.matchBars xp.detached",
    rep = "rep.enabled rep.height rep.width",
    text = "sizes.title sizes.objective sizes.header sizes.zone media.font",
}
-- Basic mode shows exactly these. Tests check every key still exists.
S.essentials = first
local rank = {}
for part, keys in pairs(first) do
    local i = 1
    rank[part] = {}
    for k in keys:gmatch("%S+") do rank[part][k], i = i, i + 1 end
end
local function earlier(a, b)
    if a.priority ~= b.priority then return a.priority < b.priority end
    return a.order < b.order
end

local supported = { slider = true, toggle = true, dropdown = true, ends = true, color = true, gradient = true }

-- Only store the layout key. A draft never stores a live frame, unit id,
-- character name, widget, or a reference to a Daylight profile table.
function S.DraftTarget(edit)
    local key = edit.key
    if type(key) ~= "string" then return end
    if edit.family == "hud" then return S.HUDTarget(key) end
    if edit.family == "meter" then return S.MeterTarget(key) end
    if edit.family == "unit" then return S.UnitTarget(key) end
    if edit.family == "cast" then return S.CastTarget(key:match("^(.-)Castbar$")) end
    if edit.family == "plate" and (key == "" or key == "friendly") then return S.PlateTarget(key == "friendly") end
    if edit.family == "bar" then return S.ActionTarget(key:match("^bars%.(.+)$")) end
end

function S.DraftRow(target, row)
    return target.scope == row.scope and supported[row.type] and section(target, row) ~= nil
end

-- Gallery pieces and the inspector share one authoritative owner for each setting.
function S.ComponentPart(target, row)
    if target.scope == row.scope and supported[row.type] then return section(target, row) end
end

local editorRows = S.Watch("Targets","Editor.Rows",function(scope,meter)
    return api.SettingRows(scope,meter)
end,function(scope) return scope end)

-- Headings group a part's rows by what they change. The kind comes from the
-- row itself, so every component gets the same headings without a table.
local kinds = { "Show", "Size", "Position", "Colour", "Texture", "Text", "Effects", "Other" }
local kindOrder = {}
for i, k in ipairs(kinds) do kindOrder[k] = i end
function S.RowKind(r)
    local p, t = r.path:lower(), r.type
    local leaf = p:match("([^.]+)$") or p
    if p:find("font") or p:find("text") or p:find("format") or leaf:find("^name") then return "Text" end
    if t == "color" or t == "gradient" or p:find("colo") or p:find("tint") then return "Colour" end
    if p:find("glow") or p:find("shadow") or p:find("barfx") or p:find("anim") or p:find("swipe") then return "Effects" end
    if p:find("media%.") then return "Texture" end
    if leaf:find("^x$") or leaf:find("^y$") or leaf:find("x$") and #leaf > 1 and leaf:sub(-2, -2):match("%l")
        and not leaf:find("max") or leaf:find("pos") or leaf:find("anchor") or leaf:find("align")
        or leaf:find("grow") or leaf:find("^at$") or leaf:find("spot") or leaf:find("attach") then return "Position" end
    if leaf:find("width") or leaf:find("height") or leaf:find("size") or leaf:find("scale") or leaf:find("gap")
        or leaf:find("spacing") or leaf:find("pad") or leaf:find("rows") or leaf:find("icons") or leaf:find("columns")
        or leaf:find("perrow") or leaf:find("px$") or leaf:find("^max") then return "Size" end
    if t == "toggle" and (leaf:find("^show") or leaf:find("^hide") or leaf:find("enabled")) then return "Show" end
    return "Other"
end

-- Group rows under headings, keeping Daylight's order inside each group.
-- Only lists longer than a page get headings; a short list reads at a glance.
local function sectioned(list)
    if #list <= 6 then return list end
    local groups, order = {}, {}
    for _, r in ipairs(list) do
        local k = S.RowKind(r)
        if not groups[k] then groups[k] = {} order[#order + 1] = k end
        local g = groups[k]
        g[#g + 1] = r
    end
    if #order < 2 then return list end
    table.sort(order, function(a, b) return kindOrder[a] < kindOrder[b] end)
    local out = {}
    for _, k in ipairs(order) do
        out[#out + 1] = { heading = true, label = k }
        for _, r in ipairs(groups[k]) do out[#out + 1] = r end
    end
    return out
end

-- The rows a part shows. Basic keeps the ranked essentials from `first`
-- plus any row reached through Find setting. A part with no essentials
-- shows everything, and says so.
function S.PartRows(v, part)
    local list = v.groups[part or v.part] or {}
    v.basicAll = nil
    if S.Mode() ~= "basic" then return sectioned(list) end
    local out = {}
    for _, r in ipairs(list) do
        if r.priority < 100 or v.revealed and v.revealed[r.path] then out[#out + 1] = r end
    end
    if #out == 0 then
        v.basicAll = true
        return sectioned(list)
    end
    return sectioned(out)
end

function S.Essential(r)
    return r.priority ~= nil and r.priority < 100
end

function S.ReadView(target, part)
    local profile, name = S.Profile()
    local rows, groups, menu = {}, {}, {}
    -- Never enumerate settings on mouse movement. A completed edit can change
    -- which rows exist, so re-read them after a commit and on an external change.
    local settings = S.WithBar(target.scope, target.key .. ".size", editorRows, target.scope, target.meter)
    local byPath = {}
    for _, r in ipairs(settings) do
        if r.scope == target.scope and r.path then byPath[r.path] = r end
        if r.scope == target.scope and supported[r.type] and not r.hidden and not rows[r.path] then
            local id, k = section(target, r)
            if id and S.parts[id] then
                if not groups[id] then
                    menu[#menu + 1] = { key = id, text = S.parts[id] }
                    groups[id] = {}
                end
                local group = groups[id]
                local priority = rank[id] and rank[id][k]
                if k == target.key .. "Text.name" or k == target.key .. "Text.percent"
                    or k == target.key .. "Text.power" then priority = 1.5 end
                if target.family == "unit" and k == "follow" then r.previewReason = "Change raid inheritance in Daylight." end
                r.priority = priority or 100
                group[#group + 1] = r
                rows[r.path] = r
            end
        end
    end
    if #menu == 0 then return nil, "Daylight exposes no settings for this selection." end
    S.ResolveColors(target, rows, byPath)
    for _, group in pairs(groups) do table.sort(group, earlier) end
    local missing
    if not groups[part] then
        missing = part
        if groups.health then part = "health" elseif groups.frame then part = "frame" else part = menu[1].key end
    end
    return { target = target, part = part, menu = menu, groups = groups, rowsByPath = rows,
        profile = profile, profileName = name, missing = missing }
end
