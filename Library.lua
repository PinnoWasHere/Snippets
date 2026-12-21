-- Per-character SavedVariables, one book per Daylight profile. A slot holds
-- plain edits only. A rename must not change the profile or the slot's id.
local _, S = ...
if not S.api then return end
local L = { limit = 32 }
S.Library = L

local function copy(value)
    if type(value) ~= "table" then return value end
    local t = {}
    for k, v in pairs(value) do t[k] = copy(v) end
    return t
end

local function normalize(name)
    if type(name) ~= "string" or name:find("[|%c]") then return end
    name = name:match("^%s*(.-)%s*$")
    local _, length = name:gsub("[^\128-\191]", "")
    if length > 0 and length <= L.limit and #name <= 4 * L.limit then return name end
end

local function integer(n)
    return type(n) == "number" and n > 0 and n < 2^52 and n == math.floor(n)
end

function L.array(t)
    if type(t) ~= "table" then return false end
    local length = #t
    for i in pairs(t) do if not integer(i) or i > length then return false end end
    for i = 1, length do if t[i] == nil then return false end end
    return true
end

function L.find(book, id)
    for i, draft in ipairs(book.drafts) do
        if draft.id == id then return draft, i end
    end
end

function L.empty(edits)
    local draft = { id = 1, name = "Draft 1", edits = edits or {} }
    return { version = 2, active = 1, nextID = 2, drafts = { draft } }, draft
end

function L.open(record, valid)
    if record == nil then return L.empty() end
    if type(record) ~= "table" then return end
    if record.version == 1 and valid(record.edits) then return L.empty(record.edits) end
    if record.version ~= 2 or not L.array(record.drafts) or not integer(record.nextID) then return end
    local seen, names = {}, {}
    for _, slot in ipairs(record.drafts) do
        if type(slot) ~= "table" or not integer(slot.id) or slot.id >= record.nextID or seen[slot.id]
            or not normalize(slot.name) or normalize(slot.name) ~= slot.name or names[slot.name:lower()] then return end
        seen[slot.id], names[slot.name:lower()] = true, true
    end
    local active = L.find(record, record.active)
    if active then return record, active end
end

function L.store(session)
    local book, slot = session.book, session.draft
    if session.badBook then return end
    if not session.invalid then slot.edits = S.undo end
    -- Don't create saved data just for opening the picker on a new profile.
    if book.nextID == 2 and slot.name == "Draft 1" and not session.invalid and #S.undo == 0
        and not slot.locks then
        if _G.SnippetsDrafts then _G.SnippetsDrafts[session.name] = nil end
        return
    end
    _G.SnippetsDrafts = _G.SnippetsDrafts or {}
    _G.SnippetsDrafts[session.name] = book
end

function L.name(book, name, except)
    name = normalize(name)
    if not name then return nil, "Use 1 to " .. L.limit .. " characters without chat codes." end
    for _, d in ipairs(book.drafts) do
        if d ~= except and d.name:lower() == name:lower() then return nil, "That draft name is taken." end
    end
    return name
end

function L.suggest(session, action)
    if action == "rename" or action == "profile" then return session.draft.name end
    local base = session.draft.name .. " copy"
    if action == "duplicate" and L.name(session.book, base) then return base end
    local id = session.book.nextID
    while not L.name(session.book, "Draft " .. id) do id = id + 1 end
    return "Draft " .. id
end

function L.add(book, name, edits, locks)
    local slot = { id = book.nextID, name = name, edits = edits and copy(edits) or {}, locks = copy(locks) }
    book.drafts[#book.drafts + 1] = slot
    book.nextID = book.nextID + 1
    return slot
end

-- Redo and the last saved reversal belong to a single draft. Neither is
-- serialized. They survive a round trip through another draft or the picker.
-- Picks, look themes and bookmarks belong to the gallery, so every draft
-- shares them.
function L.stash(session)
    session.history[session.draft.id] = { redo = S.redo, lastSave = S.lastSave }
    session.history.gallery = { tray = session.tray, bookmarks = session.bookmarks, themes = session.themes }
end

function L.select(session, slot, valid)
    local history, shared = session.history[slot.id], session.history.gallery
    session.book.active, session.draft = slot.id, slot
    if shared then
        session.tray, session.bookmarks, session.themes = shared.tray, shared.bookmarks, shared.themes
    end
    session.bookmarks, session.themes = session.bookmarks or {}, session.themes or {}
    S.lastSave, S.redo = history and history.lastSave, history and history.redo or {}
    session.conflict, session.reason, session.invalid = nil, nil, nil
    if not valid(slot.edits) or (slot.locks ~= nil and not S.ValidLocks(slot.locks)) then
        S.undo, S.redo, S.lastSave = {}, {}, nil
        session.conflict, session.invalid = "Unsupported draft. Discard its edits to reset it.", true
        return
    end
    S.undo = slot.edits
    return true
end
