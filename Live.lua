-- One edit plan for temporary Daylight previews and the explicit Save action.
local addon, S = ...
local host = _G.DaylightUI
if not host or not host.API or not host.RegisterPlugin then return end

local plugin = host:RegisterPlugin(addon, {
    needs = { 1, 28 }, short = "Snippets", color = "73e5bb",
    blurb = "Design your HUD, browse component looks and switch between drafts.",
})
if not plugin or plugin.off then return end

local api, me = host.API, host.API.For(addon)
if not me or not me.SetSetting or not api.SettingRows then return end
S.api, S.me = api, me
S.undo, S.redo = {}, {}
-- A running client may still have the previous file list until restart.
function S.Watch(_, _, fn) return fn end

function S.Say(message)
    print("|cff73e5bbSnippets|r  " .. message)
end

function S.Profile()
    local db = host.DB
    if not (db and db.Active and db.ActiveName and db.Unsaved) or db.Unsaved() then return end
    return db.Active(), db.ActiveName()
end

S.hudScopes = { "UnitFrames", "Nameplates", "ActionBars", "InfoPanel", "Buffs", "Chat", "Quests", "Procs", "QoL" }

function S.Blocked()
    if InCombatLockdown() then return "Quick Edit is unavailable in combat." end
    if api.IsSetupShown() then return "Finish Daylight setup first." end
    if api.IsOptionsShown() or api.IsUnlocked() or host.testSolo then
        return "Close Daylight settings and Unlock mode first."
    end
    if not S.Profile() then return "Choose a saved Daylight profile first." end
    for _, scope in ipairs(S.hudScopes) do if api.IsModuleEnabled(scope) then return end end
    return "Enable a Daylight HUD module first."
end

local function equals(a, b)
    if a == b then return true end
    -- SavedVariables round-trips fractional colors as decimal text. Ignore
    -- only representation noise, far smaller than Daylight's smallest step.
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 1e-10 end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for k, v in pairs(a) do if not equals(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

S.Equal = equals

function S.ReadOnly(r)
    if S.session and S.session.conflict then return S.session.conflict end
    if not r or r.hidden then return "This setting is no longer visible." end
    if r.previewReason then return r.previewReason end
    if r.scope == "Nameplates" and r.path == "frameStyle.global"
        and api.GetSetting("Nameplates", "frameStyle.sized") ~= true then
        return "Initialize custom nameplate borders in Daylight first."
    end
    if r.heldBy and not S.Owns(r) then return "Controlled by " .. tostring(r.heldBy) .. "." end
    if r.locked then return "Locked by Daylight." end
    if r.disabled then return "Disabled by another Daylight setting." end
    if r.restart or r.reload then return "Requires a reload or restart. Use Daylight settings." end
end

-- Daylight's Bar Layout card exposes only the rows for its "Settings for"
-- choice. Select that card's bar in memory for the duration of an API call.
-- Preserve the previous choice, including a pending copy source. Never open
-- the options window, change a profile selector or override a row's flags.
local function barCard()
    local options = host.Options
    local page = options and options.GetPage and options.GetPage("ActionBars.barlayout")
    for _, group in ipairs(page and page.groups or {}) do
        if group.Picked and group.reveal then return group end
    end
end

function S.WithBar(scope, path, fn, ...)
    local bar = scope == "ActionBars" and (path:match("^bars%.([%w_]+)%.")
        or (path:match("^totemTimers") or path == "totems.size") and "totem")
    if not bar then return fn(...) end
    local card = barCard()
    local old = card and card.Picked()
    if not old or old == bar or api.IsOptionsShown() or InCombatLockdown() then return fn(...) end
    local copy, source
    for _, item in ipairs(card.items or {}) do
        if item.noSearch and item.type == "dropdown" and item.get and item.set then
            copy, source = item, item.get()
            break
        end
    end
    if not card.reveal("bars." .. bar .. ".size") and not (bar == "totem" and card.reveal("totemTimers")) then
        return fn(...)
    end
    local ok, result, reason = pcall(fn, ...)
    card.reveal("bars." .. old .. ".size")
    if source then copy.set(source) end
    if not ok then error(result, 0) end
    return result, reason
end

-- Shared by live validation and the gallery's read-only source scan.
-- Always run this inside Daylight's scope for the row.
function S.ReadChoices(r, item, wanted)
    if item.type == "dropdown" then
        local values, order = item.values, item.order
        if item.choices then values, order = item.choices() end
        -- A dynamic menu can exclude entries by leaving them out of its
        -- order. Only expose choices that Daylight would offer right now.
        r.choices = {}
        if type(values) == "table" then
            if order then
                for _, k in ipairs(order) do
                    if values[k] ~= nil and (wanted==nil or k==wanted or k==r.value) then
                        r.choices[#r.choices + 1] = {key = k}
                    end
                end
            else
                for k in pairs(values) do
                    if wanted==nil or k==wanted or k==r.value then r.choices[#r.choices + 1] = {key = k} end
                end
            end
        end
    end
end

-- Validation needs the current flags, range, choices and value. Asking for
-- display order as well via SettingInfo rebuilds an entire module's settings
-- list on every check, even if only one color stop changed. Look up one live
-- definition each time. No descriptors survive a write or come from a draft.
local function currentRow(scope, path, displayOrder, mode, wanted)
    if scope ~= "general" and not api.IsModuleEnabled(scope) then return end
    local O = host.Options
    if not (O and O.FindRow and O.Within and O.Get and O.IsHidden and O.IsDisabled
        and O.Locked and O.Getter and host.APIReport and host.APIReport.HeldBy and host.DB.Copy) then
        return api.SettingInfo(scope, path)
    end
    local def = O.FindRow(scope, path)
    if not def then return end
    local page, item = def.page, def.item
    if item.get or item.set then return api.SettingInfo(scope, path) end
    local row = O.Within(def, function()
        local v = O.Get(page, item)
        if type(v) == "table" then v = host.DB.Copy(v) end
        -- Readback still resolves the current definition and getter. It
        -- doesn't need to rebuild the menu or re-evaluate disabled hints.
        if mode=="value" then return { path = path, value = v } end
        local r = { path = path, scope = scope, page = page.id, type = item.ends and "ends" or item.type,
            value = v, order = displayOrder, reload = item.reload == true, restart = item.restart ~= nil }
        -- A plan only needs ownership, order and a difference from the
        -- current value. Selectors can change every other flag before use.
        if mode=="plan" then return r end
        r.hidden = O.IsHidden(page, item) or (page.hidden and page.hidden(O.Getter(page)) == true) or false
        r.disabled = O.IsDisabled(page, item)
        -- Try all only validates the old and proposed choices. A blocked
        -- row is looked up afresh if a subsequent selector enables it.
        if wanted~=nil and (r.hidden or r.disabled or equals(v,wanted)) then return r end
        r.heldBy,r.locked = host.APIReport.HeldBy(scope, path),O.Locked(page, item)
        r.invert,r.alpha,r.min,r.max = item.invert==true,item.alpha==true,item.min,item.max
        if displayOrder and item.type=="slider" and O.Label then r.label=O.Label(item) end
        S.ReadChoices(r, item, wanted)
        return r
    end)
    return row, def
end

function S.CurrentRow(scope, path, displayOrder)
    local row = currentRow(scope, path, displayOrder)
    return row
end

function S.PlanRow(scope, ref)
    local row = currentRow(scope, ref.path, ref.order, "plan")
    if row then row.order=ref.order end
    return row
end

local function lookup(step, valueOnly)
    if step.pair then return S.PairInfo(step.pair) end
    if valueOnly then return currentRow(step.scope, step.path, nil, "value") end
    return S.CurrentRow(step.scope, step.path)
end

local function check(step, expected, latent)
    local scope = step.scope
    if scope ~= "general" and not api.IsModuleEnabled(scope) then return nil, "Module is off." end
    local r = lookup(step)
    if not r or r.path ~= step.path or r.scope ~= scope or r.type ~= step.type
        or not equals(r.value, expected) then
        return nil, "Setting changed elsewhere. Pick again."
    end
    -- A destination can be hidden or disabled until its selector or count
    -- is written. Always check the complete flags again at the actual write.
    if latent and not (r.locked or r.restart or r.reload) and (not r.heldBy or S.Owns(r)) then return r end
    local reason = S.ReadOnly(r)
    if reason then return nil, reason end
    return r
end

local function ready()
    local blocked = S.Blocked()
    if blocked then return blocked end
    local profile, name = S.Profile()
    local session = S.session
    if not session or profile ~= session.profile or name ~= session.name then
        return "The active profile changed. Pick again."
    end
end

-- Preflight every original value, including guards for inherited modes,
-- before committing the first setting in a multi-component draft. Some
-- color controls only become visible after an earlier selector changes.
function S.CheckOriginals(entries)
    local seen = {}
    for _, entry in ipairs(entries) do
        for _, step in ipairs(entry.steps) do
            local key = step.scope .. "/" .. step.path
            if not seen[key] then
                local expect = step.before
                if entry.inverse then expect = step.after end
                local current, why = S.WithBar(step.scope, step.path, check, step, expect, true)
                if not current then return false, why end
                seen[key] = true
            end
        end
    end
    return true
end

-- Both normal edits and gallery comparisons verify Daylight's actual
-- result. The caller supplies a live, validated row from this same call.
local function writeValue(entry, step, to, preview, current, mapping)
    if InCombatLockdown() then return false, "Combat started." end
    local ok, why
    if preview then ok, why = S.PreviewStep(step, current, step[to], mapping)
    elseif step.pair then ok, why = S.SetPair(current, step[to])
    else
        local called
        called, ok, why = pcall(me.SetSetting, step.scope, step.path, step[to])
        if not called then return false, "Daylight could not save " .. entry.label .. "." end
    end
    if not ok then return false, "Daylight declined the edit (" .. tostring(why) .. ")." end
    local after = lookup(step, true)
    if not after or after.value == nil or ready() or after.path ~= step.path then
        return false, "Recheck the change in Daylight before continuing."
    end
    if preview and not equals(after.value, step[to]) then return false, "Daylight could not preview this value." end
    if equals(current.value, after.value) then return false, "No change." end
    -- Retain Daylight's actual value, including rounding and palette defaults.
    step[to] = after.value
    return true
end

local function checkedWrite(entry, step, from, to, preview)
    local why = ready()
    if why then return false, why end
    local current, reason = check(step, step[from])
    if not current then return false, reason end
    if not S.ValidChange(entry, current, step[to]) then return false, "Daylight no longer supports this change." end
    return writeValue(entry, step, to, preview, current)
end

-- A gallery candidate has no pre-existing history step. Read the current
-- row once after earlier selectors, validate both values and create a step
-- only on a successful write. nil means unavailable, false aborts the job.
function S.TryLookStep(entry, ref, want, staged)
    local why = ready()
    if why then return false, why end
    local wanted
    if staged then wanted=want end
    local r, def = currentRow(ref.scope, ref.path, nil, nil, wanted)
    if not r or r.type ~= ref.type or r.path ~= ref.path or r.scope ~= ref.scope or r.value == nil then
        return nil, "The setting is unavailable."
    end
    if equals(r.value, want) then return true end
    local lock = S.LockedRow(r)
    if lock then return nil,lock end
    local reason = S.ReadOnly(r)
    if reason then
        if r.disabled or r.hidden then return nil end
        return nil, reason
    end
    -- Reuse this live definition only until the first write. Both
    -- validation and the storage mapping describe the same control.
    local mapping = S.ValidChange(entry, r, want, def) and S.ValidValue(r, r.value, def)
        and S.RawValues(r, want, def)
    if not mapping then
        return nil, "A setting or texture is unavailable in this version."
    end
    local step = { scope=r.scope, path=r.path, type=r.type, before=r.value, after=want, latent=true }
    local ok, problem = writeValue(entry, step, "after", true, r, mapping)
    if not ok then return false, problem end
    return true, step
end

local function write(entry, step, from, to, preview)
    return S.WithBar(step.scope, step.path, checkedWrite, entry, step, from, to, preview)
end

local function add(entry, r, value, latent)
    entry.steps[#entry.steps + 1] = { scope = r.scope, path = r.path, pair = r.pair,
        type = r.type, before = r.value, after = value, latent = latent }
end

-- One Apply is one history entry. Unchanged modes and inherited sources
-- are checks only. Switch a copied mode first, then count, then stops.
-- Go backwards to restore settings before their controls become hidden.
function S.ApplyEntry(entry, forward, preview)
    if entry.inverse then forward = not forward end
    local from, to, delta, start = "before", "after", 1, 1
    if not forward then from, to, delta, start = to, from, -1, #entry.steps end
    local blocked = ready()
    if blocked then return false, blocked end
    if #entry.steps > 1 then
        for _, step in ipairs(entry.steps) do
            -- An entire look can both open and close dependent controls.
            -- Defer availability in either direction, then check it at the
            -- actual write once the previous selector has been restored.
            local deferred = step.latent and (forward or entry.look ~= nil)
            local ok, why = S.WithBar(step.scope, step.path, check, step, step[from], deferred)
            if not ok then return false, why end
        end
    end
    local changed = {}
    for n = 0, #entry.steps - 1 do
        local step = entry.steps[start + n * delta]
        if not equals(step.before, step.after) then
            local ok, why = write(entry, step, from, to, preview)
            if not ok then
                if preview then return false, why end
                for i = #changed, 1, -1 do
                    if not write(entry, changed[i], to, from) then
                        return false, "Partial change. Check the profile in Daylight."
                    end
                end
                return false, why
            end
            changed[#changed + 1] = step
        end
    end
    if #changed == 0 then return false, "Already set." end
    return true
end

local function planColor(entry, palette, row, value, stops)
    local mode = palette.mode
    if mode.palette ~= palette and (not mode.palettes or mode.palettes[palette.key] ~= palette) then
        return false, "Pick the color again."
    end
    if palette.current then
        local ok, same = pcall(palette.current)
        if not ok or not same then return false, "The unit or resource changed. Pick again." end
    end
    for _, r in ipairs(palette.guards or {}) do add(entry, r, r.value) end
    local selector, count = palette.selector, palette.count
    local switching = selector and selector.value ~= palette.key
    if selector then add(entry, selector, palette.key) end
    local resizing = count and count.value ~= #palette.options
    if count then add(entry, count, #palette.options, switching) end
    local linked = false
    for i, option in ipairs(palette.options) do
        local original = option.stored or option.row
        local nextValue = option.row.value
        if option.row == row then
            linked, nextValue = true, value
        elseif palette.stops and stops and stops[i] then
            nextValue = stops[i]
        end
        if option.row == row or palette.copy or (palette.stops and stops) then
            add(entry, original, nextValue, switching or resizing)
        end
    end
    if not linked then return false, "Pick the color again." end
    return true
end

-- One step of a live slider drag. The value is held for the HUD to show and
-- never enters history; the release stages the edit. Unchanged values and a
-- closed draft are skipped.
function S.LivePreview(r, value)
    local session = S.session
    if not session or session.busy or ready() or type(value) ~= "number" then return false end
    local step = { scope = r.scope, path = r.path, pair = r.pair, type = r.type }
    -- Busy like any draft write, so our own hold isn't read as an outside change.
    session.busy = true
    local ok, done, why = pcall(S.PreviewStep, step, r, value)
    session.busy = false
    return ok and done, why
end

function S.Apply(r, value, palette, stops)
    local view = S.view
    local owner = palette and palette.mode or r
    if not view or view.rowsByPath[owner.path] ~= owner then return false, "Pick the part again." end
    local session = S.session
    if not session or view.profile ~= session.profile or view.profileName ~= session.name then
        return false, "Open Quick Edit again."
    end
    local entry = { steps = {}, family = view.target.family, key = view.target.key, part = view.part,
        path = owner.path, label = owner.label }
    if palette then
        local planned, why = planColor(entry, palette, r, value, stops)
        if not planned then return false, why end
        if palette.shared then
            entry.control = owner.path
            entry.label = r.pair and (r.label .. " gradient") or palette.shared
            entry.path = r.path
        end
    else
        add(entry, r, value)
    end
    return S.Stage(entry)
end
