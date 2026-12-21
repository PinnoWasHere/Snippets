-- Draft edits are plain option values. Handles and the profile identity live
-- only in memory. Daylight owns the preview, its restoration and crash recovery.
local _, S = ...
local api, me, host = S.api, S.me, _G.DaylightUI
if not api then return end
local equal = S.Equal
local L = S.Library
if not L then return end
local remember = L.store

local function id(scope, path) return scope .. "/" .. path end
local function held(scope, path) return host.APIReport.HeldBy(scope, path) end

function S.Owns(r)
    local session = S.session
    local h = session and session.holds[id(r.scope, r.path)]
    return h and h.title == r.heldBy and not session.conflict
end

-- Validate saved draft input against the current host as strictly as fresh
-- clicks. Overrides take raw storage values and do not validate option types.
local function channel(v) return type(v) == "number" and v >= 0 and v <= 1 end
local function color(v, alpha)
    if type(v) ~= "table" or not channel(v[1]) or not channel(v[2]) or not channel(v[3]) then return false end
    for k in pairs(v) do
        if k ~= 1 and k ~= 2 and k ~= 3 and not (k == 4 and alpha and channel(v[4])) then return false end
    end
    return true
end

local function shared(row, target)
    local path = row.path
    if row.scope == "general" then
        if row.pair then return path == "gradients.colors." .. row.pair end
        return path == "accent" or path == "accentColor" or path == "accentGradient.count"
            or path:match("^accentGradient%.c[1-5]$") or path == "borderCustom"
    end
    if target.scope ~= "UnitFrames" or row.scope ~= "UnitFrames" then return false end
    if path:match("^colors%.") then
        return row.type == "color" and (path:match("Gradient%.c[1-5]$") or path:match("^colors%.rage")
            or path == "colors.hostile" or path == "colors.friendly" or path == "colors.neutral"
            or path == "colors.tapped" or path == "colors.healthColor" or path == "colors.powerColor"
            or path == "colors.backColor")
    end
    if target.key == "personal" and path:match("^player%.color") then return row.type == "color" end
    return target.family == "cast" and (path == "casts.customGradient.count" or
        row.type == "color" and (path:match("^casts%.customGradient%.c[1-5]$") or path == "casts.cast"
        or path == "casts.channel" or path == "casts.interrupted" or path == "casts.locked"))
end

function S.ValidChange(edit, row, value, definition)
    local target = S.DraftTarget(edit)
    if not target or not (S.DraftRow(target, row) or shared(row, target)) then return false end
    if edit.look and not (S.Gallery and S.Gallery.Owns(target, edit.look, row)) then return false end
    return S.ValidValue(row, value, definition)
end

function S.ValidValue(row, value, definition)
    if row.type == "toggle" then return type(value) == "boolean" end
    if row.type == "slider" then
        if type(value) ~= "number" or not (value >= row.min and value <= row.max) then return false end
        local snap = host.Widgets and host.Widgets.SnapValue
        local source = definition or (host.Options and host.Options.FindRow and host.Options.FindRow(row.scope, row.path))
        return snap and source and equal(value, snap(source.item, value))
    end
    if row.type == "color" then return color(value, row.alpha) end
    if row.type == "gradient" then
        if type(value) ~= "table" or not color(value.lo) or not color(value.hi) then return false end
        for k in pairs(value) do if k ~= "lo" and k ~= "hi" then return false end end
        return true
    end
    if row.type == "dropdown" or row.type == "ends" then
        for _, option in ipairs(row.choices or {}) do if option.key == value then return true end end
    end
    return false
end

local function rawValues(row, value, definition)
    if row.pair then return { { row.path, value } } end
    local options = host.Options
    if not (options and options.FindRow and options.Saves) then return end
    local source = definition or options.FindRow(row.scope, row.path)
    if not source or source.item.get or source.item.set then return end
    local scope, path, flip
    options.Within(source, function() scope, path, flip = options.Saves(source.page, source.item) end)
    if path ~= row.path or scope ~= row.scope then return end
    if row.type == "ends" then
        local ends = source.item.ends
        if not (ends and flip and host.Style and host.Style.EndFromGlyph) then return end
        local on, reverse = host.Style.EndFromGlyph(ends.side, value)
        if type(on) ~= "boolean" or type(reverse) ~= "boolean" then return end
        return { { flip, reverse }, { path, on } }
    end
    if row.invert then value = not value end
    return { { path, value } }
end
S.RawValues = rawValues

-- Each path can have only one owner. Remove just the old preview of a
-- re-edited setting, retaining unrelated previews and their original values.
local function drop(session, key)
    local h = session.holds[key]
    if not h then return end
    session.holds[key] = nil
    local module = h.scope ~= "general" and host:GetModule(h.scope)
    local attached = h.scope == "general" and host.DB.Active() == session.profile
        or module and module.db == h.storage
    if not attached or not equal(api.GetSetting(h.scope, h.path), h.value) then
        -- Never restore the old value into a replacement profile. Leave the
        -- old profile's recovery record with Daylight for its next activation.
        -- A parent setting replaced in place must also win over our hold.
        host.APIReport.DropOverride(h.handle, false)
    else
        api.Off(h.handle)
    end
end

local function release(session)
    for i = #session.order, 1, -1 do drop(session, session.order[i]) end
    session.order, session.keys, session.release, session.comparison = {}, {}, nil, nil
end
release = S.Watch("Draft","Draft.Release",release)

local function hold(session, scope, path, want, storage)
    local key = id(scope, path)
    local base = api.GetSetting(scope, path)
    local handle = me.Override(scope, path, want)
    if not handle then return false, "preview refused" end
    if not session.keys[key] then
        session.keys[key] = true
        session.order[#session.order + 1] = key
    end
    local title = held(scope, path)
    session.holds[key] = { handle = handle, title = title, scope = scope,
        path = path, value = want, storage = storage, base = base }
    if not title or not equal(api.GetSetting(scope, path), want) then return false, "preview unavailable" end
    return true
end

function S.PreviewStep(step, row, value, mapping)
    local session = S.session
    local module = step.scope ~= "general" and host:GetModule(step.scope)
    if module and session.profile.modules and module.db ~= session.profile.modules[step.scope] then
        return false, "module changed profiles"
    end
    local raw = mapping or rawValues(row, value)
    if not raw then return false, "no safe preview" end
    for _, part in ipairs(raw) do
        local key = id(step.scope, part[1])
        local owner = held(step.scope, part[1])
        local h = session.holds[key]
        if (h and owner ~= h.title) or (not h and owner) then return false, "setting in use" end
    end
    local replaced = false
    for _, part in ipairs(raw) do
        local key = id(step.scope, part[1])
        if session.holds[key] then
            drop(session, key)
            replaced = true
        end
    end
    if replaced then
        local original = row.pair and S.PairInfo(row.pair) or S.CurrentRow(row.scope, row.path)
        if original and equal(original.value, value) then return true end
    end
    for _, part in ipairs(raw) do
        local ok, why = hold(session, step.scope, part[1], part[2], module and module.db)
        if not ok then return false, why end
    end
    return true
end

-- Validate the list independently so a damaged slot cannot hide its siblings.
local function validDraft(edits, inside)
    if not L.array(edits) then return false end
    for _, edit in ipairs(edits) do
        local target = type(edit) == "table" and S.DraftTarget(edit)
        if not target or type(edit.path) ~= "string" or type(edit.label) ~= "string"
            or (edit.inverse ~= nil and type(edit.inverse) ~= "boolean")
            or not S.parts[edit.part] then
            return false
        end
        if edit.members ~= nil then
            if inside or edit.steps or edit.inverse or not validDraft(edit.members,true)
                or #edit.members < 2 then return false end
        else
            if inside and type(edit.look) ~= "string" then return false end
            if not L.array(edit.steps) or #edit.steps == 0 then return false end
            for _, step in ipairs(edit.steps) do
                if type(step) ~= "table" or type(step.path) ~= "string" or type(step.type) ~= "string"
                    or (step.pair ~= nil and type(step.pair) ~= "string")
                    or (step.scope ~= "general" and step.scope ~= target.scope) then return false end
            end
        end
    end
    return true
end

local function available(session)
    local profile, name = S.Profile()
    if not session or session.profile ~= profile or session.name ~= name then return "Profile changed. Reopen Quick Edit." end
    if session.conflict then return session.conflict end
    return S.Blocked()
end

-- Keep every click for Rewind. Review, resume and Save can collapse a run
-- of changes to one slider without changing the order of dependent edits.
function S.DraftList(grouped)
    local list = {}
    for _, entry in ipairs(S.undo) do
        local last = list[#list]
        local a, b = last and last.steps and last.steps[1], entry.steps and entry.steps[1]
        if entry.members and not grouped then
            for _, member in ipairs(entry.members) do list[#list+1] = member end
        elseif a and b and not last.look and not entry.look and not last.inverse and not entry.inverse and #last.steps == 1 and #entry.steps == 1
            and a.type == "slider" and b.type == "slider" and a.scope == b.scope
            and a.path == b.path and equal(a.after, b.before) then
            if equal(a.before, b.after) then table.remove(list)
            else
                local step = { scope = a.scope, path = a.path, type = a.type, before = a.before, after = b.after }
                list[#list] = { family = entry.family, key = entry.key, part = entry.part,
                    path = entry.path, label = entry.label, steps = { step } }
            end
        else
            list[#list + 1] = entry
        end
    end
    return list
end

local function restore(session)
    release(session)
    session.conflict, session.reason = nil, nil
    for _, entry in ipairs(S.DraftList()) do
        local ok, reason = S.ApplyEntry(entry, true, true)
        if not ok then
            release(session)
            session.conflict = "Draft paused at " .. entry.label .. "."
            session.reason = reason
            return false, reason
        end
    end
    return true
end

restore = S.Watch("Draft","Draft.Replay",restore)

-- The host repaints affected modules after our callback returns. Give the
-- callback its own section so the batch's self time exposes those repaints.
local batch = S.Watch("Draft","Daylight.Batch",function(fn) return host.Batch(fn) end,
    function(_,tag) return tag end)
local change = S.Watch("Draft","Draft.Work",function(fn,session) return pcall(fn,session) end)
local function run(fn,tag)
    local session = S.session
    if not session or session.busy then return false, "Open your draft first." end
    session.busy = true
    local done, ok, reason
    local function work()
        session.hudWriting = tag
        done, ok, reason = change(fn, session)
        session.hudWriting = nil
        -- Distinguish live writes (the chat follows each panel change)
        -- from the module notifications after a successful batch.
        session.hudDispatch = done and ok and tag or nil
    end
    if host.Batch then batch(work,tag) else work() end
    session.hudDispatch = nil
    if not done then
        pcall(release, session)
        session.conflict = "Draft paused. Check your profile."
        ok, reason = false, session.conflict
    end
    session.busy = false
    return ok, reason
end

function S.BeginDraft()
    if S.session then return true end
    local blocked = S.Blocked()
    if blocked then return false, blocked end
    if not (me.Override and api.Off and host.APIReport and host.APIReport.HeldBy and host.APIReport.DropOverride) then
        return false, "Daylight's temporary settings are unavailable."
    end
    local profile, name = S.Profile()
    local db = _G.SnippetsDrafts
    if db ~= nil and type(db) ~= "table" then return false, "Snippets draft storage is unavailable." end
    local session = { profile = profile, name = name, holds = {}, keys = {}, order = {}, history = {} }
    local previous = S.suspended
    S.session, S.suspended = session, nil
    if previous and previous.profile == profile and previous.name == name then session.history = previous.history end
    local record = db and db[name]
    local book, slot = L.open(record, validDraft)
    if not book then
        -- Keep an unrecognized record intact, even if the user just closes.
        session.book, session.draft = L.empty()
        session.bookmarks,session.themes={},{}
        session.badBook, session.invalid = true, true
        session.conflict = "Unsupported draft data. Discard to reset."
        S.undo, S.redo, S.lastSave = {}, {}, nil
        return true
    end
    session.book = book
    if L.select(session, slot, validDraft) then
        if record and record.version == 1 then remember(session) end
        if #S.undo > 0 then run(restore) end
    end
    return true
end

function S.PauseDraft()
    local session = S.session
    if not session then return end
    L.stash(session)
    S.suspended = { profile = session.profile, name = session.name, history = session.history }
    run(release)
    S.session, S.undo, S.redo, S.lastSave = nil, {}, {}, nil
end

-- Choosing another draft always starts from Daylight's unheld values.
-- A stale incoming draft stays selected and paused. Its siblings still work.
function S.DraftAction(action, value)
    if S.session and S.session.comparison then S.EndComparison() end
    local session = S.session
    local profile, name = S.Profile()
    if not session or session.badBook or session.profile ~= profile or session.name ~= name or S.Blocked() then
        return false, "Cannot change drafts here."
    end
    local book, current = session.book, session.draft
    local target, title, why
    if action == "switch" then
        target = L.find(book, value)
        if not target then return false, "That draft is unavailable." end
        if current == target then return true end
    elseif action == "delete" then
        if value ~= current.id then return false, "Select the draft again." end
        for _,entry in ipairs(S.undo) do
            local locked = S.EntryLocked(entry)
            if locked then return false,locked end
        end
    elseif action == "rename" or action == "new" or action == "duplicate" then
        if action == "duplicate" and session.invalid then return false, "Cannot copy this draft." end
        title, why = L.name(book, value, action == "rename" and current or nil)
        if not title then return false, why end
        if action == "rename" then
            current.name = title
            remember(session)
            return true
        end
    else return false, "Unknown draft action." end
    return run(function(active)
        L.stash(active)
        release(active)
        if action == "delete" then
            local _, index = L.find(book, current.id)
            table.remove(book.drafts, index)
            active.history[current.id] = nil
            target = book.drafts[index] or book.drafts[1]
            if not target then target = L.add(book, "Draft 1") end
        elseif not target then
            target = L.add(book, title, action == "duplicate" and S.undo or nil,
                action == "duplicate" and current.locks or nil)
        end
        local valid = L.select(active, target, validDraft)
        remember(active)
        if valid and #S.undo > 0 then restore(active) end
        return true
    end)
end

function S.HasDraft()
    return S.session and (S.session.conflict ~= nil or #S.undo > 0)
end

function S.RetryDraft()
    local session = S.session
    local profile, name = S.Profile()
    if not session or session.invalid or session.profile ~= profile or session.name ~= name or S.Blocked() then
        return false, "Cannot resume this draft."
    end
    local ok = run(restore)
    if not ok then return false, session.conflict end
    return true, "Draft resumed."
end

-- A comparison temporarily borrows the same Daylight handles as the current
-- draft. Neither undo stack nor SavedVariables gets a speculative entry.
-- Remember the actual handles. Only the comparison's handles are released,
-- even when the same look was layered over a large, independent draft.
local function replacePrior(session,report,key)
    local old=report.prior[key]
    if not old or old==session.holds[key] then return true end
    -- A preview may deliberately match the unheld value. Restore that
    -- draft hold too, but never over a changed base or owner.
    local mod=old.scope~="general" and host:GetModule(old.scope)
    if (old.storage and (not mod or mod.db~=old.storage or not api.IsModuleEnabled(old.scope)))
        or held(old.scope,old.path) or not equal(api.GetSetting(old.scope,old.path),old.base)
        or not hold(session,old.scope,old.path,old.value,old.storage) then return false end
    report.prior[key]=session.holds[key]
    return true
end

local function uncompare(session)
    local report = session.comparison
    session.comparison = nil
    for i = #session.order, 1, -1 do
        local key = session.order[i]
        if session.holds[key] ~= report.prior[key] then drop(session, key) end
        if i > report.orderSize then session.order[i], session.keys[key] = nil, nil end
    end
    for _, key in ipairs(session.order) do
        if not replacePrior(session,report,key) then return restore(session) end
    end
    return true
end

uncompare = S.Watch("Draft","Preview.Restore",uncompare)

function S.EndComparison()
    local session = S.session
    if not session or not session.comparison then return true end
    if available(session) then
        run(release)
        return false, "The preview stopped. Reopen your draft."
    end
    return run(uncompare)
end

function S.CompareLooks(plan)
    local reason = available(S.session)
    if reason then return false, reason end
    return run(function(session)
        if session.comparison then
            local ok, why = uncompare(session)
            if not ok then return false, why end
        end
        local prior, size = {}, #session.order
        for key,h in pairs(session.holds) do prior[key] = h end
        local ran, ok, result = pcall(plan)
        if not ran or not ok then
            restore(session)
            return false, ran and result or "Daylight could not preview that look."
        end
        result.prior, result.orderSize = prior, size
        session.comparison = result
        return true, result
    end)
end

-- A full comparison can span frames, but a Daylight batch must never do
-- so. Re-enter it for one unit of work and let the host paint on return.
-- The same snapshot guards each step, even while backing out on Cancel.
function S.ComparisonBatch(report,tag,fn)
    local session=S.session
    local reason=available(session)
    if reason then return false,reason end
    if not report or report.single or session.comparison~=report then
        return false,"The comparison ended."
    end
    return run(function(active)
        local ran,ok,why=pcall(fn,active)
        if not ran or not ok then
            restore(active)
            return false,ran and why or "Daylight could not preview that look."
        end
        return true
    end,tag)
end

-- Retain order and keys until EndComparison closes the snapshot. An
-- interruption at any time can still release every live handle normally.
function S.RestoreKeys(report,scope,keys)
    return S.ComparisonBatch(report,"Restore."..scope,function(session)
        for _,key in ipairs(keys) do
            if session.holds[key]~=report.prior[key] then drop(session,key) end
        end
        for i=#keys,1,-1 do
            if not replacePrior(session,report,keys[i]) then
                return false,"The draft changed during preview."
            end
        end
        return true
    end)
end

-- Keep the individual destinations intact for validation, replay, review
-- and rollback. Only the user's Rewind history treats the mix as one item.
local function group(entries)
    local first = entries[1]
    if #entries == 1 then return first end
    return {family=first.family, key=first.key, part=first.part, path=first.path, look=first.look,
        label=#entries .. " picked looks", members=entries}
end

function S.AdoptLook(report)
    local session = S.session
    local reason = available(session)
    if reason then return false, reason end
    local picked = report and report.picked and report.finished and session.tray == report.tray
        and report.revision == report.tray.revision and #report.entries > 0
    if not report or session.comparison ~= report or not (picked or report.single and #report.entries == 1) then
        return false, "Preview a single component first."
    end
    for _, entry in ipairs(report.entries) do
        local locked = S.EntryLocked(entry)
        if locked then S.EndComparison() return false, locked end
    end
    for _, h in pairs(session.holds) do
        if h.title ~= held(h.scope, h.path) or not equal(h.value, api.GetSetting(h.scope, h.path)) then
            S.EndComparison()
            return false, "This look changed. Preview it again."
        end
    end
    local entry = group(report.entries)
    session.comparison = nil
    S.undo[#S.undo + 1], S.redo = entry, {}
    remember(session)
    return true, "Added to " .. session.draft.name .. "."
end

local function preview(entry, forward)
    local stop = available(S.session)
    if stop then return false, stop end
    local locked = S.EntryLocked(entry)
    if locked then return false, locked end
    return run(function(session)
        if entry.members then
            for i=1,#entry.members do
                local member=entry.members[forward and i or #entry.members+1-i]
                local ok, why = S.ApplyEntry(member, forward, true)
                if not ok then restore(session) return false,why end
            end
            return true
        end
        local ok, why = S.ApplyEntry(entry, forward, true)
        if not ok then restore(session) end
        return ok, why
    end)
end

function S.Stage(entry)
    if S.session and S.session.comparison then return false, "Finish comparing looks first." end
    local ok, why = preview(entry, true)
    if not ok then return false, why end
    S.undo[#S.undo + 1] = entry
    S.redo = {}
    remember(S.session)
    return true, entry.label .. " previewed."
end

-- Rewind after Save is a new, reversible draft. It cannot change the saved
-- profile until the player reviews and saves it just like any other edit.
function S.CanRewindSave()
    return S.session and S.lastSave and S.session.profile == S.lastSave.profile and #S.undo == 0 and #S.redo == 0
end

local function rewindSave()
    local reason = available(S.session)
    if reason then return false, reason end
    local function inverse(entry)
        if entry.members then
            local list = {}
            for i=#entry.members,1,-1 do list[#list+1] = inverse(entry.members[i]) end
            return group(list)
        end
        return { family = entry.family, key = entry.key, part = entry.part, path = entry.path,
            label = entry.label, steps = entry.steps, inverse = not entry.inverse, look = entry.look }
    end
    for _,entry in ipairs(S.lastSave.edits) do
        local locked = S.EntryLocked(entry)
        if locked then return false,locked end
    end
    for i = #S.lastSave.edits, 1, -1 do
        S.undo[#S.undo + 1] = inverse(S.lastSave.edits[i])
    end
    local ok = run(restore)
    if not ok then
        S.session.conflict, S.undo = nil, {}
        remember(S.session)
        return false, "The saved settings changed elsewhere."
    end
    remember(S.session)
    return true, "Previous look drafted. Save to restore."
end

function S.Rewind(redo)
    if S.session and S.session.comparison then
        local ok, why = S.EndComparison()
        if not ok then return false, why end
    end
    if not redo and S.CanRewindSave() then return rewindSave() end
    local from, to, verb = S.undo, S.redo, "Undid "
    if redo then from, to, verb = to, from, "Redid " end
    local edit = from[#from]
    if not edit then return false, "No draft edits to " .. (redo and "redo." or "undo.") end
    local ok, why = preview(edit, redo)
    if not ok then return false, why end
    table.remove(from)
    to[#to + 1] = edit
    remember(S.session)
    return true, verb .. edit.label .. "."
end

function S.DiscardDraft()
    for _, entry in ipairs(S.undo) do
        local locked = S.EntryLocked(entry)
        if locked then return false, locked end
    end
    return run(function(session)
        release(session)
        if session.invalid then session.draft.locks = nil end
        S.undo, S.redo, session.conflict, session.invalid = {}, {}, nil, nil
        if session.badBook then session.history, session.badBook = {}, nil end
        remember(session)
        return true, "Draft discarded."
    end)
end

-- Apply through each original settings row, only on an explicit Save.
-- A rejection unwinds the completed edits before resuming temporary previews.
local function save(session)
    for _, h in pairs(session.holds) do
        if h.title ~= held(h.scope, h.path) or not equal(h.value, api.GetSetting(h.scope, h.path)) then
            release(session)
            session.conflict = "Draft paused. A setting changed."
            return false, session.conflict
        end
    end
    local changed = next(session.holds) ~= nil
    local entries = S.DraftList()
    release(session)
    if changed then
        local valid = S.CheckOriginals(entries)
        if not valid then
            session.conflict = "Draft paused. A setting changed."
            return false, session.conflict
        end
        for i, entry in ipairs(entries) do
            local ok, why = S.ApplyEntry(entry, true, false)
            if not ok then
                for j = i - 1, 1, -1 do
                    if not S.ApplyEntry(entries[j], false, false) then
                        session.conflict = "Partial save. Check Daylight."
                        return false, session.conflict
                    end
                end
                restore(session)
                return false, "Save stopped. " .. why
            end
        end
    end
    local total = #entries
    if changed then S.lastSave = { profile = session.profile, name = session.name, edits = S.DraftList(true) } end
    S.undo, S.redo = {}, {}
    remember(session)
    if not changed then return true, "No changes to save." end
    return true, ("Saved %d %s."):format(total, total == 1 and "edit" or "edits")
end

function S.SaveDraft()
    if S.session and S.session.comparison or S.gallery and S.gallery.work then
        return false, "Finish comparing looks before saving."
    end
    local reason = available(S.session)
    if reason then return false, reason end
    if #S.undo == 0 then return false, "No edits to save." end
    for _,entry in ipairs(S.undo) do
        local locked = S.EntryLocked(entry)
        if locked then return false, locked end
    end
    return run(save)
end

-- Save as new profile. Daylight lets a plugin add a profile, never replace
-- one, so the draft goes into a fresh copy of the saved profile and the
-- current one stays exactly as saved. The draft keeps its edits.
-- Internals: Profiles.CheckName, Profiles.Create, DB.Root, DB.ActiveName.
local function saveAs(_, name)
    local P, DB = host.Profiles, host.DB
    -- Map every edit first. A plugin can't delete a profile, so nothing may
    -- fail once the new one exists.
    local writes = {}
    for _, entry in ipairs(S.DraftList()) do
        for _, step in ipairs(entry.steps or {}) do
            local row = api.SettingInfo(step.scope, step.path)
            local raw = row and S.RawValues(row, step.after)
            if not raw then return false, "Could not save " .. tostring(entry.label or step.path) .. " into a profile." end
            for _, pair in ipairs(raw) do writes[#writes + 1] = { step.scope, pair[1], pair[2] } end
        end
    end
    -- Create copies Daylight's saved profile data. A draft's held values
    -- aren't in it, so the preview stays up while the copy is made.
    local created, why = P.Create(name, nil, DB.ActiveName())
    local profile = created and DB.Root().profileData[created]
    if type(profile) == "table" then
        profile.general, profile.modules = profile.general or {}, profile.modules or {}
        for _, w in ipairs(writes) do
            local into = w[1] == "general" and profile.general
            if not into then
                profile.modules[w[1]] = profile.modules[w[1]] or {}
                into = profile.modules[w[1]]
            end
            DB.SetPath(into, w[2], w[3])
        end
    end
    if not created then return false, why end
    if type(profile) ~= "table" then return false, "Daylight did not create the profile." end
    return true, ("Saved as %s. Choose it in DaylightUI under Profiles."):format(created)
end

function S.SaveAsProfile(name)
    if S.session and S.session.comparison or S.gallery and S.gallery.work then
        return false, "Finish comparing looks before saving."
    end
    local reason = available(S.session)
    if reason then return false, reason end
    local P, DB = host.Profiles, host.DB
    if not (P and P.Create and P.CheckName and DB and DB.Root and DB.ActiveName and api.SettingInfo) then
        return false, "This Daylight version cannot add profiles here."
    end
    if #S.undo == 0 then return false, "No edits to save." end
    local checked, why = P.CheckName(name)
    if not checked then return false, why end
    local result, message
    local ok, err = run(function(session)
        result, message = saveAs(session, checked)
        return result, message
    end)
    if not ok then return false, message or err end
    return true, message
end

function S.DraftChanged(scope, path, source)
    local session = S.session
    if not session or session.busy or type(scope) ~= "string" or source == "plugin:Snippets" then return end
    session.lookPaths=nil
    if type(path) ~= "string" then path = nil end
    local affected = path and session.holds[id(scope, path)]
    if path and not affected then
        for _, entry in ipairs(S.DraftList()) do
            for _, step in ipairs(entry.steps) do
                if scope == step.scope and (path == step.path or step.path:sub(1, #path + 1) == path .. ".") then
                    affected = true
                    break
                end
            end
            if affected then break end
        end
    end
    if affected then
        session.conflict = "Draft paused. A setting changed."
        session.reason = "Resolve the change in Daylight or discard this draft."
        session.release = true
    end
    if S.view and S.view.target and (scope == S.view.target.scope or scope == "general") then S.dirty = true end
    if S.gallery or S.focus and (scope==S.focus.target.scope or scope=="general") then S.dirty = true end
end

function S.CheckDraft()
    local session = S.session
    if not session then return end
    if session.release then
        session.release = nil
        run(release)
        S.dirty = true
    end
    local profile, name = S.Profile()
    return profile == session.profile and name == session.name
end
