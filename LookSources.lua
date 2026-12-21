-- Imports are open documents in memory. Only explicitly kept, detached HUD
-- pieces have a SavedVariables lifetime. No codes, profiles or live UI objects.
local _, S = ...
local G, api, host = S.Gallery, S.api, _G.DaylightUI
if not G then return end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local function nameOf(s)
    if type(s) ~= "string" or s:find("[|%c]") then return end
    s = s:match("^%s*(.-)%s*$")
    local _, count = s:gsub("[^\128-\191]", "")
    if count > 0 and count <= 32 and #s <= 128 then return s end
end

local function book(create)
    local db = _G.SnippetsCollection
    if db == nil then
        db = { version = 1, items = {} }
        if create then _G.SnippetsCollection = db end
    end
    if type(db) == "table" and db.version == 1 and S.Library.array(db.items) then return db end
end

local function itemOK(item)
    return type(item) == "table" and type(item.source) == "string" and nameOf(item.name)
        and type(item.id) == "string" and type(item.key) == "string" and type(item.slot) == "string"
        and type(item.family) == "string" and type(item.label) == "string" and not item.label:find("[|%c]")
        and type(item.values) == "table" and type(item.localize) == "table"
end

function G.AllKept()
    local db = book()
    local result = {}
    if not db then return result, "Newer or damaged Collection. Existing data left intact." end
    for _, item in ipairs(db.items) do
        if itemOK(item) then result[#result+1] = item end
    end
    return result
end

function G.Saved(piece)
    local db = book()
    if db then
        for i, item in ipairs(db.items) do
            if itemOK(item) and item.source == piece.source and item.id == piece.id then return i end
        end
    end
end

function G.List(d, collection)
    local list = {}
    if collection then
        local db = book()
        if not db then return list, "Newer or damaged Collection. Existing data left intact." end
        for _, item in ipairs(db.items) do
            if itemOK(item) and item.id == d.id then list[#list + 1] = item end
        end
    else
        for _, doc in ipairs(G.imports) do
            local item = doc.index[d.id]
            if item then list[#list + 1] = item end
        end
    end
    return list
end

function G.Keep(items)
    local db = book(true)
    if not db then return false, "Collection is unavailable. Existing data left intact." end
    -- A multi-page selection should walk the library just once, even when
    -- it contains repeated pieces and hundreds of saved variants.
    local known,n = {},0
    local function first(item)
        if not itemOK(item) then return end
        local source = known[item.source]
        if not source then source = {} known[item.source] = source end
        if source[item.id] then return end
        source[item.id] = true
        return true
    end
    for _, item in ipairs(db.items) do first(item) end
    for _, item in ipairs(items) do
        if first(item) then
            db.items[#db.items + 1] = copy(item)
            n = n + 1
        end
    end
    return true, n
end

function G.Unkeep(item)
    local db, index = book(), G.Saved(item)
    if not db or not index then return false end
    table.remove(db.items, index)
    G.PrunePicks()
    return true
end

function G.Drop(doc)
    for i, source in ipairs(G.imports) do
        if source == doc then table.remove(G.imports, i) G.PrunePicks() return true end
    end
end

-- A comparison uses the inherited value only if it has an independent local
-- representation. The replacement keys are derived here, never from an import.
local function fromProfile(profile, scope, path)
    local tbl = scope == "general" and profile.general or profile.modules[scope]
    if tbl then return host.DB.GetPath(tbl, path) end
end
local media = { health = "barTexture", power = "barTexture", bar = "barTexture",
    healthBack = "barBack", powerBack = "barBack", barBack = "barBack", font = "font",
    healthFont = "font", powerFont = "font", nameFont = "font", levelFont = "font", meterFont = "font" }

local function resolve(t, path, value, read)
    local stem, field = path:match("^(.-)([^.]+)$")
    if value == "general" and (stem == "media." or stem:match("%.media%.$")) and media[field] then
        local pick = read("general", media[field])
        if pick and pick ~= "general" then return { [path] = pick } end
    end
    if t.family ~= "unit" then return end
    local function unit(k) return read("UnitFrames", "colors." .. k) end
    if value == "global" and field == "nameColor" then return { [path] = unit("name") } end
    if value == "global" and (field == "backHealth" or field == "backPower") then
        local mode = unit("backMode")
        local out = { [path] = mode, [path .. "Alpha"] = unit("backAlpha") }
        if mode == "custom" then out[path .. "Color"] = unit("backColor")
        elseif mode == "dim" then out[path .. "Bright"] = unit("backBrightness")
        else return end
        return out
    end
    if field ~= "colorHealth" and field ~= "colorPower" then return end
    local k = field == "colorPower" and "power" or "health"
    local mode, gradient, color
    if value == "global" then
        mode, gradient, color = unit(k), unit(k .. "Gradient"), unit(k .. "Color")
    elseif value == "accent" then
        mode = read("general", "accent")
        color, gradient = read("general", "accentColor"), read("general", "accentGradient")
        if mode ~= "custom" and mode ~= "customGradient" then return end
    else return end
    if not mode or mode == "global" then return end
    local out = { [path] = mode }
    if mode == "custom" then
        if not color then return end
        out[path .. "Custom"] = color
    elseif mode == "customGradient" then
        local n = type(gradient) == "table" and gradient.count
        if type(n) ~= "number" or n < 2 or n > 5 or n ~= math.floor(n) then return end
        out[path .. "Gradient.count"] = n
        for i = 1, n do
            if not gradient["c" .. i] then return end
            out[path .. "Gradient.c" .. i] = gradient["c" .. i]
        end
    end
    return out
end

local function resolvedOK(t, slot, set, map)
    if not next(set) then return false end
    for path, value in pairs(set) do
        local r = map[path]
        if not r or not G.Owns(t, slot, r) or not S.ValidValue(r, value, r.definition) then return false end
    end
    return true
end

function G.Themed(item, d, t, source, map)
    local values, changed, unavailable = {}, false, 0
    for path, value in pairs(item.values) do values[path] = value end
    for path, set in pairs(item.localize) do
        -- Compare with today's draft, even when this item survived a reload.
        local r = map[path]
        if r and type(set) == "table" and resolvedOK(t, d.slot, set, map) then
            local current = resolve(t, path, values[path], api.GetSetting)
            if not S.Equal(current, set) then
                changed = true
                if source then for k,v in pairs(set) do values[k] = v end end
            end
        else unavailable = unavailable + 1 end
    end
    return values, changed, unavailable
end

function G.SampleChoice(item)
    local t=S.DraftTarget(item)
    if not t then return false end
    for path,set in pairs(item.localize) do
        if type(path)=="string" and type(set)=="table" and not S.Equal(resolve(t,path,item.values[path],api.GetSetting),set) then
            return true
        end
    end
    return false
end

local function fingerprint(code)
    -- For deduplicating pastes, never for trusting their contents.
    local a, b = 17, 73
    for i = 1, #code do
        local c = code:byte(i)
        a, b = (a * 131 + c) % 2147483647, (b * 263 + c) % 2147483629
    end
    return #code .. "-" .. a .. "-" .. b
end

local function add(owner, doc, d, row, value, marked, localSet, invalid)
    local item = doc.index[d.id]
    if not item then
        item = { id = d.id, family = d.family, key = d.key, slot = d.slot, part = d.part, label = d.label,
            values = {}, localize = {}, source = doc.id, name = doc.name, skipped = 0 }
        doc.index[d.id] = item
        doc.pieces[#doc.pieces + 1] = item
    end
    if invalid then item.skipped = item.skipped + 1 return end
    item.values[row.path] = value
    if marked then item.custom = true end
    if localSet and resolvedOK(owner, d.slot, localSet, doc.map) then item.localize[row.path] = localSet end
end

local decodeProfile = S.Watch("LookSources","Import.Decode",function(code) return host.Profiles.Decode(code) end)
local buildProfile = S.Watch("LookSources","Import.Build",function(subset)
    return host.Profiles.Build(subset,nil,{modules={}})
end)
local function extract(job, t, rows)
    local doc = job.doc
    local mod, raw = job.full.modules[t.scope], job.shared.modules[t.scope]
    doc.map = rows.map
    local defs = {}
    for _, slot in ipairs(G.Variants(t)) do defs[slot] = G.Describe(t, slot) end
    for _, r in ipairs(G.Candidates(rows,t)) do
        local primary, child = r.primary, r.child
        if not primary then primary, child = G.Slots(t,r) end
        if primary then
            local mapping = S.RawValues(r, r.value, r.definition)
            if mapping then
                local explicit = host.DB.GetPath(raw, r.path)

                local value = G.Value(mod, r, mapping)
                local invalid = not S.ValidValue(r, value, r.definition)
                if explicit ~= nil and type(explicit) ~= type(host.DB.GetPath(mod, r.path)) then invalid = true end
                local localSet
                if not invalid then localSet = resolve(t, r.path, value, job.read) end
                if job.only then
                    -- A code fills each listed component completely.
                    local function listed(slot) return slot and defs[slot] and job.parts[defs[slot].id] end
                    if value ~= nil then
                        if listed(primary) then add(t, doc, defs[primary], r, value, explicit ~= nil, localSet, invalid) end
                        if listed(child) then add(t, doc, defs[child], r, value, explicit ~= nil, localSet, invalid) end
                    end
                elseif value ~= nil or explicit ~= nil then
                    add(t, doc, defs[primary], r, value, explicit ~= nil, localSet, invalid)
                    if child then add(t, doc, defs[child], r, value, explicit ~= nil, localSet, invalid) end
                end
            end
        end
    end
    doc.map = nil
end
extract = S.Watch("LookSources","Import.Extract",extract,function(_,t) return t.scope end)

-- Locally collected pieces have no source code. Identify them only by the
-- validated appearance fields. An edited copy can coexist with its original.
local function localID(item)
    local out = {}
    local function append(v)
        if type(v) ~= "table" then
            local s = tostring(v)
            out[#out+1] = type(v):sub(1,1)..#s..":"..s
            return
        end
        local keys = {}
        for k in pairs(v) do keys[#keys+1] = k end
        table.sort(keys)
        out[#out+1] = "{"
        for _,k in ipairs(keys) do append(k) append(v[k]) end
        out[#out+1] = "}"
    end
    append(item.values)
    append(item.localize)
    return "self/" .. fingerprint(table.concat(out))
end

local function prepare(id, label, shared, full, mine)
    local targets = {}
    for _,t in ipairs(G.TargetList()) do
        if type(shared.modules[t.scope])=="table" and type(full.modules[t.scope])=="table" then
            targets[#targets+1] = t
        end
    end
    return { at = 1, targets = targets, cache = {}, shared = shared, full = full, mine = mine,
        doc = { id = id, name = label, pieces = {}, index = {} },
        read = function(scope,path) return fromProfile(full,scope,path) end }
end

function G.DraftJob()
    local profile = S.Profile()
    if not profile or not S.session or S.session.profile~=profile then return nil,"The profile changed." end
    return prepare("draft",S.session.draft.name,profile,profile,true)
end

local function complete(job)
    local doc = job.doc
    for i = #doc.pieces, 1, -1 do
        local item = doc.pieces[i]
        if not next(item.values) then
            doc.index[item.id] = nil
            table.remove(doc.pieces, i)
        end
    end
    table.sort(doc.pieces, function(a,b)
        if a.custom ~= b.custom then return not not a.custom end
        return G.Order(a,b)
    end)
    if #doc.pieces == 0 then
        return nil, job.only and "None of this code's looks match your enabled Daylight HUD modules."
            or "No compatible component looks in this profile."
    end
    for _, item in ipairs(doc.pieces) do item.by, item.remix = doc.by, doc.remix end
    if not job.mine then table.insert(G.imports, 1, doc) end
    return doc
end

-- Incremental and synchronous imports share the same reader. The job owns
-- its scratch tables. Nothing enters the library until the last owner passes.
local function advance(job, limit)
    if job.done then return job.doc end
    local now = _G.GetTimePreciseSec
    local untilTime = limit and now and (now() + .004)
    local last = limit and math.min(job.at + limit - 1, #job.targets) or #job.targets
    while job.at <= last do
        local t = job.targets[job.at]
        local rows = G.ForTarget(job.cache,t)
        local n = #job.doc.pieces
        extract(job,t,rows)
        if job.mine then
            for i = n+1,#job.doc.pieces do
                local piece = job.doc.pieces[i]
                piece.values, piece.localize = copy(piece.values), copy(piece.localize)
                piece.source = localID(piece)
            end
        end
        job.at = job.at+1
        if untilTime and now() >= untilTime then break end
    end
    if job.at <= #job.targets then return false end
    job.done = true
    return complete(job)
end
local unreadable = "This profile could not be read safely. Check the code and your Daylight version."

function G.Advance(job,limit)
    local ok,doc,why = pcall(advance,job,limit)
    if not ok then return nil, unreadable end
    return doc,why
end

-- Single-owner snapshot for the eyedropper and comparison renderer. A
-- draft is already visible through Daylight. Don't capture a trial or
-- traverse the rest of the HUD when the player needs just one frame.
function G.Snapshot(t)
    local profile,name = S.Profile()
    local session=S.session
    if not session or session.name~=name or session.profile~=profile or session.comparison
        or session.conflict or not t or not api.IsModuleEnabled(t.scope) or S.Blocked() then
        return nil,"Return to your draft first."
    end
    local job={at=1,targets={t},cache={},shared=profile,full=profile,mine=true,
        doc={id="draft",name=session.draft.name,pieces={},index={}},
        read=function(scope,path) return fromProfile(profile,scope,path) end}
    return G.Advance(job)
end

-- Daylight can replace a wrong-kind field with a default. A missing group
-- means "use defaults", but a broken group must not look like a clean import.
local function intact(t, defaults)
    if type(defaults) ~= "table" then return true end
    if type(t) ~= "table" then return false end
    for k, v in pairs(t) do
        if type(defaults[k]) == "table" and not intact(v, defaults[k]) then return false end
    end
    return true
end

local function freeLabel(id, label, fallback)
    if label ~= nil and not label:match("^%s*$") then return nameOf(label) end
    local taken = {}
    for _, doc in ipairs(G.imports) do taken[doc.name] = true end
    local db = book()
    for _, item in ipairs(db and db.items or {}) do
        if itemOK(item) then
            if item.source == id then return item.name end
            taken[item.name] = true
        end
    end
    fallback = fallback and nameOf(fallback)
    if fallback and not taken[fallback] then return fallback end
    local n = #G.imports + 1
    while taken["Import " .. n] do n = n + 1 end
    return "Import " .. n
end

-- Meter windows travel by slot, never by the sender's own window ids. The
-- panel's windows keep their names; a player's windows number by kind.
local function meterSlots()
    local byId, byToken, counts = {}, {}, {}
    for _, e in ipairs(api.MeterWindows and api.MeterWindows() or {}) do
        local token = e.id
        if token ~= "main" and token ~= "threat" then
            counts[e.kind] = (counts[e.kind] or 0) + 1
            token = e.kind .. "#" .. counts[e.kind]
        end
        if type(e.path) == "string" then
            byId[e.id] = { token = token, prefix = e.path .. "." }
            byToken[token] = { id = e.id, prefix = e.path .. "." }
        end
    end
    return byId, byToken
end

-- The baseline is what a paste starts from: an empty profile built the way
-- the paste builds one. Daylight's upgrades can read a missing setting
-- differently from API.GetDefault, so the built profile is the reference.
-- A player's own meter windows aren't in it; those use API.GetDefault.
local function baseline()
    local empty = { v = host.Profiles.VERSION, modules = {} }
    for _, scope in ipairs(S.hudScopes) do empty.modules[scope] = {} end
    return buildProfile(empty)
end

local function isDefault(base, scope, path, value)
    local default = fromProfile(base, scope, path)
    if default == nil and api.GetDefault then default = api.GetDefault(scope, path) end
    return default ~= nil and S.Equal(default, value)
end

-- A code lists each look's component, then only the settings whose stored
-- value differs from Daylight's built-in default. The recipient's paste
-- fills the rest of each listed component from the same defaults.
function G.ShareRecords(items)
    local records, seen, cache = {}, {}, {}
    local slots, base = meterSlots(), baseline()
    for _, item in ipairs(items) do
        local t = S.DraftTarget(item)
        local window = "-"
        if t and t.family == "meter" then
            local slot = slots[t.key]
            if slot then window = slot.token else t = nil end
        end
        if t then
            local part = item.family .. "/" .. (window ~= "-" and window or item.key) .. "/" .. item.slot
            -- One version per component. A second version of the same part is
            -- left out whole, never blended into the first.
            if seen["@\t" .. part] then t = nil else
                seen["@\t" .. part] = true
                records[#records + 1] = { scope = "@", path = part, type = "part", value = true }
            end
        end
        if t then
            local rows = {}
            for _, r in ipairs(G.Candidates(G.ForTarget(cache, t), t)) do rows[r.path] = r end
            for path, value in pairs(item.values) do
                local r = rows[path]
                local raw = r and S.RawValues(r, value, r.definition)
                local changed = false
                for _, pair in ipairs(raw or {}) do
                    if not isDefault(base, r.scope, pair[1], pair[2]) then changed = true end
                end
                if changed then
                    local w, p = "-", path
                    if r.scope == "InfoPanel" then
                        for _, slot in pairs(slots) do
                            if path:sub(1, #slot.prefix) == slot.prefix then w, p = slot.token, path:sub(#slot.prefix + 1) end
                        end
                    end
                    local key = r.scope .. "\t" .. w .. "\t" .. p
                    if not seen[key] then
                        seen[key] = true
                        records[#records + 1] = { scope = r.scope, window = w, path = p, type = r.type, value = value }
                    end
                end
            end
        end
    end
    -- Number only the windows this code uses, densely per kind.
    local used = {}
    local function note(token)
        local kind, n = token:match("^(%a+)#(%d+)$")
        if kind then used[kind] = used[kind] or {} used[kind][tonumber(n)] = true end
    end
    for _, r in ipairs(records) do
        if r.scope == "@" then note(r.path:match("^meter/([^/]+)/") or "") else note(r.window or "-") end
    end
    local remap = {}
    for kind, set in pairs(used) do
        local list = {}
        for n in pairs(set) do list[#list + 1] = n end
        table.sort(list)
        for i, n in ipairs(list) do remap[kind .. "#" .. n] = kind .. "#" .. i end
    end
    for _, r in ipairs(records) do
        if r.scope == "@" then
            local token = r.path:match("^meter/([^/]+)/")
            if token and remap[token] then r.path = r.path:gsub("^meter/[^/]+/", "meter/" .. remap[token] .. "/") end
        elseif remap[r.window] then r.window = remap[r.window] end
    end
    return records
end

-- head = { title, by, remix }. Returns the code and its length.
function G.ShareCode(items, head)
    local records = G.ShareRecords(items)
    local h = { api = api.major .. "." .. api.minor, title = head and head.title, by = head and head.by,
        remix = head and head.remix }
    return S.Codes.Encode(h, records)
end

-- A Snippet code becomes a small profile holding only its own settings, so
-- it reads through the same owner checks as a pasted Daylight profile.
local function loadSnippet(code, label)
    local P = host.Profiles
    if not (P and P.Build and host.DB.SetPath and host.DB.GetPath) then
        return nil, "This Daylight version cannot read Snippet codes here."
    end
    local head, records = S.Codes.Decode(code)
    if not head then return nil, records end
    local id = fingerprint((code:gsub("%s+", "")))
    for _, doc in ipairs(G.imports) do
        if doc.id == id then return {done=true,doc=doc} end
    end
    label = freeLabel(id, label, head.title ~= "" and head.title or nil)
    if not label then return nil, "Use a name up to 32 characters without chat codes." end
    local enabled = {}
    for _, scope in ipairs(S.hudScopes) do enabled[scope] = api.IsModuleEnabled(scope) end
    -- Codes carry values as the controls show them. Turn each one back into
    -- the settings Daylight stores, through the same rows a draft edit uses.
    -- Meter slots bind to the recipient's own windows of the same kind.
    local _, windows = meterSlots()
    local shared, skipped, cache, parts = { v = P.VERSION, modules = {} }, 0, {}, {}
    for _, r in ipairs(records) do
        if r.scope == "@" then
            local family, key, slot = r.path:match("^(%a+)/([^/]*)/(%a+)$")
            if family == "meter" then
                local w = windows[key]
                key = w and w.id
            end
            if key then parts[family .. "/" .. key .. "/" .. slot] = true else skipped = skipped + 1 end
        else
            local path, meter = r.path, nil
            if r.window ~= "-" then
                local w = windows[r.window]
                if w then path, meter = w.prefix .. r.path, w.id end
            end
            local row = (r.window == "-" or meter) and r.value ~= S.Codes.UNKNOWN
                and (r.scope == "general" or enabled[r.scope])
                and G.Rows(cache, { scope = r.scope, meter = meter }).map[path]
            local raw = row and row.type == r.type and S.ValidValue(row, r.value, row.definition)
                and S.RawValues(row, r.value, row.definition)
            if not raw then
                -- Missing meter windows, newer row types and unknown settings stay out.
                skipped = skipped + 1
            else
                local key = r.scope == "general" and "general" or r.scope
                local into = r.scope == "general" and shared or shared.modules
                into[key] = into[key] or {}
                for _, pair in ipairs(raw) do host.DB.SetPath(into[key], pair[1], pair[2]) end
            end
        end
    end
    -- A code may hold only default looks, so every listed module is read.
    for id in pairs(parts) do
        local t = S.DraftTarget({ family = id:match("^(%a+)/"), key = id:match("^%a+/([^/]*)/") })
        if t and enabled[t.scope] then shared.modules[t.scope] = shared.modules[t.scope] or {} end
    end
    if not next(shared.modules) then
        return nil, "None of this code's looks match your enabled Daylight HUD modules."
    end
    local full = buildProfile(shared)
    if not shared.general then full.general = nil end
    local job = prepare(id, label, shared, full)
    job.only, job.parts, job.skipped = true, parts, skipped
    job.doc.by, job.doc.remix, job.doc.code = head.by, head.remix, true
    return job
end

local function loadSource(code, label)
    local kind = S.Codes and S.Codes.Kind(code)
    if kind == "snippet" then return loadSnippet(code, label) end
    if kind == "newer" then return nil, "This code needs a newer version of Snippets." end
    local P = host.Profiles
    if not (P and P.Decode and P.Build and host.DB.GetPath and P.PREFIX == "!DUI1_") then
        return nil, "This Daylight version cannot read profile codes here."
    end
    if type(code) ~= "string" or #code == 0 then return nil, "Paste a Snippet code or a Daylight profile code first." end
    if #code > (P.MAX_TEXT or 200000) * 2 then return nil, "Profile code is too long." end
    code = code:gsub("%s+", "")
    if code:lower():find("daylightui.com/",1,true) or code:match("^https?://") then
        return nil, "That is a link. Use Copy profile on daylightui.com/profiles."
    end
    if code:sub(1, #P.PREFIX) ~= P.PREFIX then return nil, "Paste a Snippet code, or use Copy profile and paste the full !DUI1_ code." end
    if #code > (P.MAX_TEXT or 200000) then return nil, "Profile code is too long." end
    local id = fingerprint(code)
    for _, doc in ipairs(G.imports) do
        if doc.id == id then return {done=true,doc=doc} end
    end
    local n = #G.imports + 1
    if label == nil or label:match("^%s*$") then
        local taken = {}
        for _, doc in ipairs(G.imports) do taken[doc.name] = true end
        local db = book()
        for _, item in ipairs(db and db.items or {}) do
            if itemOK(item) then
                if item.source == id then label = item.name break end
                taken[item.name] = true
            end
        end
        if not label or label:match("^%s*$") then
            while taken["Import " .. n] do n = n + 1 end
            label = "Import " .. n
        end
    end
    label = nameOf(label)
    if not label then return nil, "Use a name up to 32 characters without chat codes." end
    local shared, why = decodeProfile(code)
    if not shared then return nil, "Daylight could not read this code. " .. tostring(why or "Copy it again.") end
    if shared.v ~= P.VERSION or type(shared.modules) ~= "table" then
        return nil, "This export has no supported HUD modules."
    end
    -- Build only the transferred scopes. The host fills defaults even for
    -- omitted modules, so membership must be checked before and after Build.
    local subset = { v = shared.v, modules = {}, general = shared.general }
    if shared.general ~= nil and not intact(shared.general,host.DB.GENERAL_DEFAULTS) then
        return nil, "Damaged theme settings in this profile."
    end
    for _, scope in ipairs(S.hudScopes) do
        local part = shared.modules[scope]
        if part ~= nil and type(part) ~= "table" then return nil, "Damaged module in this profile." end
        if part and api.IsModuleEnabled(scope) then
            local mod = host:GetModule(scope)
            if not mod or not intact(part,mod.defaults) then
                return nil, "Damaged " .. scope .. " settings in this profile."
            end
            subset.modules[scope] = part
        end
    end
    if not next(subset.modules) then return nil, "No shared components match the enabled Daylight HUD modules." end
    local full = buildProfile(subset)
    if not shared.general then full.general = nil end
    return prepare(id,label,subset,full)
end

function G.ImportJob(code,label)
    local blocked = S.Blocked()
    if blocked then return nil, blocked end
    local ok, job, why = pcall(loadSource, code, label)
    if not ok then return nil, unreadable end
    return job,why
end

function G.Import(code, label)
    local job, why = G.ImportJob(code,label)
    if not job then return nil,why end
    if job.done then return job.doc,"Already open." end
    return G.Advance(job)
end
