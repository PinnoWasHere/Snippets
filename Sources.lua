-- Follow a color selector through Daylight's own settings. The regular menu
-- can select a new mode. The adjacent button always refers to the current one.
local addon, S = ...
local api, host = S.api, _G.DaylightUI
if not api then return end
local secret = _G.issecretvalue or function() return false end

local function rgb(c)
    if secret(c) or type(c) ~= "table" then return end
    for i = 1, 3 do
        local n = c[i]
        if secret(n) or type(n) ~= "number" or not (n >= 0 and n <= 1) then return end
    end
    return { c[1], c[2], c[3] }
end

-- In API 1.28 the gradient rows have no setting key. Use the same item
-- getter/setter as Daylight's Gradients page. Never mutate its cached pair.
local function readPair(key)
    local g, report = host.Gradients, host.APIReport
    if not (g and g.Has and g.Item and g.Has(key) and report and report.HeldBy and host.WithSource) then return end
    local item = g.Item(key)
    if not (item and item.type == "gradient" and item.get and item.set and item.label) then return end
    local value = item.get()
    local lo, hi = rgb(value.lo), rgb(value.hi)
    if not lo or not hi then return end
    local path = "gradients.colors." .. key
    return { scope = "general", path = path, type = item.type, pair = key, label = item.label,
        value = { lo = lo, hi = hi }, set = item.set, heldBy = report.HeldBy("general", path)
            or report.HeldBy("general", "gradients.colors") or report.HeldBy("general", "gradients") }
end

function S.PairInfo(key)
    local ok, row = pcall(readPair, key)
    if ok then return row end
end

function S.SetPair(row, value)
    if type(value) ~= "table" or not rgb(value.lo) or not rgb(value.hi) then return false, "invalid pair" end
    local ok, result = pcall(host.WithSource, "plugin:" .. addon, row.set, value)
    if not ok or result == false then return false, "gradient unavailable" end
    return true
end

-- Link only the host's own choices to actual color rows. In inherited modes
-- a custom row is often hidden until its mode is selected.
local customField = {
    accent = "accentColor", health = "healthColor", power = "powerColor",
    colorHealth = "colorHealthCustom", colorPower = "colorPowerCustom",
    backHealth = "backHealthColor", backPower = "backPowerColor",
    nameColor = "nameCustom", percentColor = "percentCustom", levelColor = "levelCustom",
    borderColor = "borderCustom", shadowColor = "shadowCustom", glowColor = "glowCustom",
    healthColor = "healthCustom", powerColor = "powerCustom", backMode = "backColor",
    guildColor = "guildCustom", roleColor = "roleCustom", mobTargetColor = "mobTargetCustom",
    threatPctColor = "threatPctCustom", targetArrowPaint = "targetArrowColor",
    barColor = "barCustom", nameColorBy = "nameColor", numberColor = "numberCustom", colorBy = "color",
    windowTint = "windowTintColor", headerMode = "header", headerLineMode = "headerLine",
    zoneMode = "zone", focusMode = "focus", barMode = "bar", arrowColorMode = "arrowColor",
    microIconColor = "microIconCustom", zoneTitleColor = "zoneTitleColorCustom",
    zoneTitleLineColor = "zoneTitleLineColorCustom", zoneTitlePvPColor = "zoneTitlePvPColorCustom",
    zoneTitleSubColor = "zoneTitleSubColorCustom",
    targetMarkColor = "targetMarkCustom", color = "colorCustom", buff = "color", paint = "custom",
}
local gradientField = {
    barColor = "barGradient", barMode = "barGradient", colorMode = "customGradient",
    accent = "accentGradient", health = "healthGradient", power = "powerGradient",
    colorHealth = "colorHealthGradient", colorPower = "colorPowerGradient",
    healthColor = "healthGradient", powerColor = "powerGradient", castFill = "castGradient",
}

local function fields(mode, key, get, size)
    local path = mode.path
    local prefix, name = path:match("^(.-)([^.]+)$")
    if key == "customGradient" or path == "xp.color" and key == "custom" then
        local base = (path == "casts.fill" or path == "swing.fill" or path == "xp.color") and "customGradient"
            or gradientField[name]
        if not base then return end
        local start = prefix .. base .. "."
        local count = get(mode.scope, start .. "count")
        if not count or count.type ~= "slider" then return end
        local n = size or count.value
        if type(n) ~= "number" or n < 2 or n > 5 or n % 1 ~= 0
            or n < (count.min or 2) or n > (count.max or 5) then return end
        local paths = {}
        for i = 1, n do paths[i] = start .. "c" .. i end
        return paths, count
    elseif key == "custom" then
        if path == "orbs.color" then return { "orbs.custom" } end
        if path == "friendly.nameColor" then return { "friendly.namePlayer", "friendly.nameNpc", "friendly.nameOther" } end
        if name == "colors" then return { prefix .. "colorA", prefix .. "colorB" } end
        if customField[name] then return { prefix .. customField[name] } end
    elseif key == "color" and path == "combo.colorMode" then return { "combo.color" }
    elseif key == "one" and path == "colors.titleMode" then return { "colors.title" }
    elseif key == "plain" then
        if path == "swing.fill" then return { "swing.colors.main", "swing.colors.off", "swing.colors.ranged" } end
        if path == "castFill" then return { "castColor" } end
        if path == "casts.fill" then return { "casts.cast", "casts.channel", "casts.interrupted", "casts.locked" } end
        if path == "threatFill" then return { "threatAggro", "threatWarn", "threatLost", "threatOffTank" } end
    elseif key == "custom2" and name == "glowColor" then
        return { prefix .. "glowCustom", prefix .. "glowCustom2" }
    end
end

local function choice(mode, key)
    for _, option in ipairs(mode.choices or {}) do
        if option.key == key then return option.text end
    end
end

local function paletteFor(mode, key, get, seed)
    local label = choice(mode, key)
    if not label then return end
    local paths, count = fields(mode, key, get, seed and #seed)
    if not paths or (seed and #seed ~= #paths) then return end
    local p = { mode = mode, selector = mode, key = key, label = label, options = {}, count = count,
        stops = count ~= nil or key == "custom2" or (key == "custom" and mode.path:match("%.colors$") ~= nil),
        shared = mode.shared, copy = seed ~= nil }
    for i, path in ipairs(paths) do
        local stored = get(mode.scope, path)
        if not (stored and stored.type == "color" and rgb(stored.value)) then return end
        local row = stored
        if seed then
            local value = rgb(seed[i])
            if not value then return end
            value[4] = stored.value[4]
            row = { label = stored.label, scope = stored.scope, path = path, type = stored.type,
                value = value, alpha = stored.alpha }
        end
        p.options[i] = { key = path, text = row.label, row = row, stored = stored }
    end
    return p
end

local function token(fn, unit)
    if not unit or not fn then return end
    local ok, _, key = pcall(fn, unit)
    if ok and not secret(key) and type(key) == "string" then return key end
end

-- Only the unit and power gradients depend on the clicked unit. Accent
-- and Class glow always refer to the player's class, even on a target.
local function dynamicKey(kind, unit)
    local g = host.Gradients
    if kind == "class" then return token(_G.UnitClass, "player") end
    if not unit or not g then return end
    if kind == "power" then
        local key = token(_G.UnitPowerType, unit)
        if key and g.PowerKey then return g.PowerKey(key) end
    elseif kind == "unit" and g.KeyFor then
        local key = g.KeyFor(unit)
        if not secret(key) and key ~= "FALLBACK" then return key end
    end
end

local function pairPalette(source, unit, get, kind, shared)
    local g = host.Gradients
    local base = get("general", "gradients.palette")
    if not g or not base then return end
    local p = { options = {}, base = base, label = choice(source, source.value) }
    local keys
    if kind == "cast" then
        keys = source.scope == "Nameplates" and { "CAST", "CHANNEL" } or g.Keys("cast")
    elseif kind == "threat" or kind == "swing" then
        keys = g.Keys(kind)
    else
        local key = dynamicKey(kind, unit)
        if not key then return end
        p.current = function() return dynamicKey(kind, unit) == key end
        keys = { key }
    end
    for _, key in ipairs(keys) do
        local row = S.PairInfo(key)
        if row then
            p.options[#p.options + 1] = { key = row.path, row = row, text = row.label .. " gradient" }
        end
    end
    if #p.options == 0 then return end
    p.shared = shared == "Accent" and "Accent + class gradient" or "Daylight gradients"
    return p
end

local function baseColor(source, unit, name)
    local style, key = host.Style, source.value
    if key == "shell" and name == "borderColor" then return style.BORDER end
    if key == "dark" and source.path:match("%.tab%.color$") then return style.BACKGROUND end
    if key == "tan" and name == "roleColor" then return style.INK.LABEL end
    if key == "black" then return { 0, 0, 0 } end
    if key == "white" then return { 1, 1, 1 } end
    if key == "daylight" and source.scope == "general" then return style.ACCENT end
    if key == "type" then
        local power = token(_G.UnitPowerType, unit)
        if not power then return end
        local function current() return token(_G.UnitPowerType, unit) == power end
        local color = style.POWER and style.POWER[power]
        if color then return color, current end
        local bar = _G.PowerBarColor and _G.PowerBarColor[power]
        if bar then return { bar.r, bar.g, bar.b }, current end
    elseif key == "class" and style.RawClassColor then
        local own = source.scope == "general" or name == "glowColor" or name == "borderColor"
            or name == "shadowColor" or name == "buff" or source.path:match("%.tab%.color$")
        if own then unit = "player" end
        local class = token(_G.UnitClass, unit)
        if class and (own or dynamicKey("unit", unit) == class) then
            return { style.RawClassColor(class) }, function() return token(_G.UnitClass, unit) == class end
        end
    elseif key == "dark" and (name == "colorHealth" or source.path == "colors.health") then
        local mod = host:GetModule("UnitFrames")
        local uf = mod and mod.ns and mod.ns.UF
        return uf and uf.DARK_FILL
    end
end

-- A preset never becomes a custom mode until the player applies the copy.
-- Use the actual preset stops and keep the destination's old rows for Rewind.
local function copyPalette(source, dest, unit, get, name)
    local key, style = source.value, host.Style
    local seed, note, current
    if source.path == "accent" and key == "gradient" then
        seed = style.SWEEP
    elseif key == "daylight" and source.path ~= "accent" then
        if name == "glowColor" then seed = style.GRADIENT_SHAPE
        elseif name == "colorHealth" or name == "castFill" or source.path == "casts.fill" or source.path == "swing.fill" then seed = style.SWEEP end
    elseif key == "gradient" and (name == "colorHealth" or name == "healthColor" or source.path == "colors.health") then
        seed = {}
        for i, stop in ipairs(host.Health.GRADIENT) do seed[i] = stop[2] end
        note = "Custom gradient runs across the bar. It no longer changes with health."
    elseif source.path == "accent" and style.PLUGIN_ACCENTS and style.PLUGIN_ACCENTS[key] then
        local plugin = style.PLUGIN_ACCENTS[key]
        if plugin.one then seed = { plugin.one } else seed = style.StopsOf(plugin.saved).stops end
        current = function() return style.PLUGIN_ACCENTS[key] == plugin end
    else
        local c
        c, current = baseColor(source, unit, name)
        if c then seed = { c } end
        if key == "type" then note = "Copy uses one color, even when the power type changes." end
        if key == "class" and source.scope ~= "general" then note = "Copy keeps one color across different classes." end
    end
    if not seed or #seed == 0 then return end
    local mode = #seed == 1 and "custom" or (name == "glowColor" and "custom2" or "customGradient")
    local p = paletteFor(dest, mode, get, seed)
    if p then p.note, p.current = note, current end
    return p
end

local globals = { colorHealth = "colors.health", colorPower = "colors.power", nameColor = "colors.name",
    backHealth = "colors.backMode", backPower = "colors.backMode" }

local function fillPath(row)
    if row.scope == "Nameplates" then
        if row.path == "barFx.cast.colors" then return "castFill" end
        if row.path == "barFx.power.colors" then return "powerColor" end
        if row.path == "barFx.health.colors" then return "healthColor" end
    elseif row.scope == "UnitFrames" then
        local frame, part = row.path:match("^([^.]+)%.barFx%.([^.]+)%.colors$")
        if part == "health" then return frame .. ".colorHealth" end
        if part == "power" then return frame .. ".colorPower" end
        if row.path == "swing.barFx.colors" then return "swing.fill" end
        if row.path:match("Castbar%.barFx%.colors$") then return "casts.fill" end
    end
end

-- Daylight's "Match the border" glow uses the resting border. Its default
-- dark outline uses the accent. Transient hover and aggro colors are ignored.
local function glowBorder(row, get, chain)
    local own, localPath, useGeneral
    local prefix = row.path:match("^(.-%.shell%.)glowColor$")
    if prefix then
        own, localPath = get(row.scope, prefix .. "own"), prefix .. "borderColor"
        useGeneral = own and not own.value
    elseif row.scope == "Nameplates" and row.path == "plateGlow.glowColor" then
        own, localPath = get(row.scope, "frameStyle.global"), "frameStyle.borderColor"
        useGeneral = own and own.value
    elseif row.path:match("frameStyle%.glowColor$") then
        prefix = row.path:match("^(.-frameStyle%.)")
        own, localPath = get(row.scope, prefix .. "global"), prefix .. "borderColor"
        useGeneral = own and own.value
    end
    if not own then return end
    chain[#chain + 1] = own
    local border
    if useGeneral then border = get("general", "borderColor") else border = get(row.scope, localPath) end
    if border and border.value == "shell" then
        chain[#chain + 1] = border
        return get("general", "accent"), "Accent"
    end
    return border, useGeneral and "General border" or "Border and glow"
end

local function inherited(row, name, get, chain)
    if row.value == "accent" then return get("general", "accent"), "Accent" end
    if row.value == "border" and name == "glowColor" then return glowBorder(row, get, chain) end
    if row.value == "bar" and name == "colors" then
        local path = fillPath(row)
        if path then return get(row.scope, path), "Bar fill and effects" end
    end
    if row.value == "threat" and row.path == "threatPctColor" then
        return get("Nameplates", "threatFill"), "Nameplate threat"
    end
    if row.scope == "UnitFrames" then
        if row.value == "global" and globals[name] then
            return get("UnitFrames", globals[name]), "Unit Frames Look"
        elseif row.value == "player" and row.path:match("^personal%.") then
            return get("UnitFrames", "player." .. name), "Player frame"
        end
    end
end

local reactions = { HOSTILE = "hostile", NEUTRAL = "neutral", FRIENDLY = "friendly", TAPPED = "tapped" }
local function sharedColor(row, current)
    if not (row and row.type == "color" and rgb(row.value)) then return end
    return { label = row.label, shared = "Unit Frames Look", current = current,
        options = { { row = row, key = row.path, text = row.label } } }
end

local function reactionColor(source, unit, get)
    if source.scope ~= "UnitFrames" or source.value ~= "class" or not unit then return end
    local kind = source.path:match("[^.]+$")
    if kind ~= "colorHealth" and kind ~= "nameColor" and kind ~= "percentColor"
        and source.path ~= "colors.health" and source.path ~= "colors.name" then return end
    local key = dynamicKey("unit", unit)
    local field = reactions[key]
    if not field then return end
    return sharedColor(get("UnitFrames", "colors." .. field), function() return dynamicKey("unit", unit) == key end)
end

-- Stance coloring takes priority over every player rage fill mode. Daylight
-- derives both ends from one stance color, including on a gradient bar.
local function rageColor(source, unit, get, chain)
    if unit ~= "player" or source.scope ~= "UnitFrames"
        or not (source.path == "colors.power" or source.path:match("%.colorPower$")) then return end
    if token(_G.UnitPowerType, unit) ~= "RAGE" then return end
    local enabled = get("UnitFrames", "colors.rageStance")
    if not enabled then return end
    chain[#chain + 1] = enabled
    if not enabled.value then return end
    local mod = host:GetModule("UnitFrames")
    local uf = mod and mod.ns and mod.ns.UF
    if not (uf and uf.StanceColor and uf.STANCE_KEYS and uf.Stance) then return end
    local function active()
        if uf.StanceColor(token(_G.UnitPowerType, unit), unit) then return uf.STANCE_KEYS[uf.Stance()] end
    end
    local key = active()
    if not key then return end
    local p = sharedColor(get("UnitFrames", "colors." .. key), function() return active() == key end)
    if p then p.note = "Daylight derives your rage fill from this stance color." end
    return p
end

local function resolve(mode, target, get)
    local source, shared, chain = mode, mode.shared, {}
    local name = source.path:match("[^.]+$")
    for _ = 1, 3 do
        local parent, title = inherited(source, name, get, chain)
        if not title then break end
        if not parent or parent.type ~= "dropdown" then return end
        chain[#chain + 1] = source
        source, shared = parent, title
        name = source.path:match("[^.]+$")
    end
    local key = source.value
    if not choice(source, key) then return end
    local unit = target.unit
    if target.key == "partyPet" and (key == "class" or key == "classGradient") and name ~= "glowColor" then
        local owner = get("UnitFrames", "partyPet.color")
        if owner and owner.value == "owner" then
            unit = target.ownerUnit
            chain[#chain + 1] = owner
        end
    end
    local p = rageColor(source, unit, get, chain) or paletteFor(source, key, get) or reactionColor(source, unit, get)
    if not p then
        local kind
        if key == "classGradient" then
            kind = (name == "accent" or name == "glowColor") and "class" or "unit"
        elseif key == "class" and name == "colors" then kind = "class"
        elseif key == "unit" and name == "glowColor" then kind = "unit"
        elseif key == "gradient" and (name == "colorPower" or source.path == "colors.power") then kind = "power"
        elseif key == "pair" and (source.path == "casts.fill" or name == "castFill") then kind = "cast"
        elseif key == "pair" and source.path == "swing.fill" then kind = "swing"
        elseif key == "pair" and name == "threatFill" then kind = "threat" end
        if kind then
            p = pairPalette(source, unit, get, kind, shared)
        else
            -- Copy inherited fixed looks locally, except an explicit Accent:
            -- the user chose to keep following the profile's accent.
            local dest = source.path == "accent" and source or mode
            p = copyPalette(source, dest, unit, get, name)
            if dest == mode then shared = mode.shared end
        end
    end
    if not p then return end
    chain[#chain + 1] = source
    if p.base then chain[#chain + 1] = p.base end
    p.guards = {}
    for _, r in ipairs(chain) do
        if r ~= p.selector then p.guards[#p.guards + 1] = r end
    end
    p.mode, p.shared = mode, p.shared or shared
    return p
end

function S.PaletteReason(p)
    local reason = S.LockedRow(p.mode) or S.ReadOnly(p.mode)
    if p.selector then reason = reason or S.LockedRow(p.selector) or S.ReadOnly(p.selector) end
    for _, r in ipairs(p.guards or {}) do reason = reason or S.ReadOnly(r) end
    local latent = p.selector and p.selector.value ~= p.key
    for _, option in ipairs(p.options) do
        local r = option.stored or option.row
        reason = reason or S.LockedRow(r)
        if not latent or r.heldBy or r.locked or r.reload or r.restart then
            reason = reason or S.ReadOnly(r)
        end
    end
    return reason
end

-- Enumerate links only when the player asks. Follow the same inheritance
-- rules as Pick, including bar effects, the player frame and shared casts.
-- Some gradients depend on the current unit. Mark possible consumers
-- separately from the selectors that definitely point at this source.
function S.SharedUsers(p,edited)
    local G=S.Gallery
    local cache,lookups,seen,list={},{},{},{}
    local function get(scope,path)
        local key=scope.."/"..path
        if not lookups[key] then
            lookups[key]={scope=scope,path=path,type="dropdown",value=api.GetSetting(scope,path)}
        end
        return lookups[key]
    end
    local function add(t,part,conditional)
        local d=G.EditorPart(t,part)
        local row=seen[d.id]
        if not row then
            row={key=d.id,text=d.label,conditional=conditional}
            list[#list+1]=row
            seen[d.id]=row
        elseif not conditional then row.conditional=nil end
    end
    local function pairLink(r,name,unit)
        local value,key=r.value,edited.pair
        local kind
        if value=="classGradient" then
            kind=(name=="accent" or name=="glowColor") and "class" or "unit"
        elseif value=="class" and name=="colors" then kind="class"
        elseif value=="unit" and name=="glowColor" then kind="unit"
        elseif value=="gradient" and (name=="colorPower" or r.path=="colors.power") then kind="power"
        elseif value=="pair" then
            local group=(name=="castFill" or r.path=="casts.fill") and "cast"
                or r.path=="swing.fill" and "swing" or name=="threatFill" and "threat"
            if group then
                for _,v in ipairs(host.Gradients.Keys(group) or {}) do if v==key then return true end end
            end
        end
        if not kind then return end
        local current=dynamicKey(kind,unit)
        if current==key then return true end
        if kind~="class" and (not unit or unit~="player" or not current) then
            local function contains(group)
                for _,v in ipairs(host.Gradients.Keys(group) or {}) do if v==key then return true end end
            end
            if kind=="power" and contains("power") or kind=="unit" and (contains("class") or reactions[key]) then
                return true,true
            end
        end
    end
    local function linked(r,t)
        local selector=p.selector
        for _=1,4 do
            if selector and r.scope==selector.scope and r.path==selector.path then return true end
            local name=r.path:match("[^.]+$")
            if edited.pair then
                local match,maybe=pairLink(r,name,t.unit)
                if match then return true,maybe end
            elseif r.scope=="UnitFrames" and edited.scope=="UnitFrames" then
                if edited.path:match("^colors%.rage") and (r.path=="colors.power" or name=="colorPower")
                    and t.unit=="player" then return true end
                if r.value=="class" and (name=="nameColor" or name=="colorHealth" or
                    r.path=="colors.health" or r.path=="colors.name") then
                    local field=reactions[dynamicKey("unit",t.unit)]
                    if field and edited.path=="colors."..field then return true end
                end
            end
            r=inherited(r,name,get,{})
            if not r then break end
        end
    end
    local powerPair=G.PairGroup(edited.pair)=="power"
    add(S.view.target,S.view.part)
    for _,t in ipairs(G.TargetList()) do
        local refs=G.PreviewRows(cache,t)
        local function check(path,page)
            local r=get(t.scope,path)
            if type(r.value)~="string" then return end
            r.page=page
            local part=S.ComponentPart(t,r)
            if part then
                local yes,conditional=linked(r,t)
                if yes then add(t,part,conditional) end
            end
        end
        if t.family=="cast" then check("casts.fill") end
        -- Plate power uses Daylight's type palette even without an
        -- individual friendly selector. Form bars follow the player.
        if powerPair and t.family=="plate" then
            local mode=G.PowerMode(t)
            if mode~="custom" and mode~="customGradient" then add(t,"power",true) end
        elseif powerPair and t.family=="hud" and t.key=="druid" then
            local mode=G.PowerMode(t)
            if mode=="global" then mode=api.GetSetting("UnitFrames","colors.power") end
            if mode=="gradient" then add(t,t.part,true) end
        end
        for _,ref in ipairs(refs) do
            if ref.dropdown or ref.type=="dropdown" then check(ref.path,ref.page) end
        end
    end
    table.sort(list,function(a,b)
        if (not a.conditional)~=(not b.conditional) then return not a.conditional end
        return a.text<b.text
    end)
    for _,item in ipairs(list) do if item.conditional then item.text=item.text.." (by unit)" end end
    return list
end

function S.ResolveColors(target, rows, byPath)
    -- The full module is already enumerated once for the flyout. Only look
    -- up a General setting if a visible selector actually refers to it.
    local general = {}
    local function get(scope, path)
        if scope == target.scope then return byPath[path] end
        if scope ~= "general" then return end
        if general[path] == nil then general[path] = api.SettingInfo(scope, path) or false end
        return general[path] or nil
    end
    for _, row in pairs(rows) do
        if row.type == "dropdown" then
            if row.path == "casts.fill" then row.shared = "All unit cast bars" end
            for _, option in ipairs(row.choices or {}) do
                local key = option.key
                if key == "custom" or key == "customGradient" or key == "custom2" or key == "plain"
                    or key == "color" or key == "one" then
                    local p = paletteFor(row, key, get)
                    if p then
                        row.palettes = row.palettes or {}
                        row.palettes[key] = p
                        if row.value == key then row.palette = p end
                    end
                end
            end
            local power = target.unit == "player" and row.path:match("%.colorPower$")
            if (not row.palette or power) and (row.palettes or choice(row, "accent") or choice(row, "classGradient")) then
                local ok, p = pcall(resolve, row, target, get)
                if ok then row.palette = p end
                if not row.palette then
                    row.colorNote = "Daylight has no accessible color editor or matching copy for this choice."
                end
            end
        end
    end
end
