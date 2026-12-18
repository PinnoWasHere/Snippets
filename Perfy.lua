-- Optional section markers for !!!Perfy. Never change another addon's
-- functions or start a recording on login. Only clock active captures.
local _, S = ...
if not S.api then return end
local running, clock, trace = _G.Perfy_Running, _G.Perfy_GetTime, _G.Perfy_Trace
local enabled = type(running) == "function" and type(clock) == "function" and type(trace) == "function"
local P = { available = enabled, stats = {} }
S.Perf = P
local parent

local function failed()
    P.available = false
    P.fault = true
end

local function recording()
    if not P.available then return false end
    local ok, on = pcall(running)
    if not ok then failed() return false end
    return on
end

-- Short, recording-only observation windows. A Daylight batch can finish
-- before other addons or the client process its effects. Record the game's
-- elapsed frame time separately from our call tree. LastTime is the most
-- recent profiler tick, so proximity is evidence, never proof of causation.
local frames = { slow = {}, count = 0, paints = 0, paintPeak = 0 }
P.frames = frames

local function plainName(name)
    if type(name) ~= "string" or name == "" then return "unknown" end
    return (name:sub(1,64):gsub("[^%w_.!%-]", "_"))
end

local function getMetric(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and type(value) == "number" and value >= 0 and value < 1e9 then return value end
end

local function frameMetrics()
    local api, metrics = _G.C_AddOnProfiler, _G.Enum and _G.Enum.AddOnProfilerMetric
    local last = metrics and metrics.LastTime
    if not api or not last or api.IsEnabled and not api.IsEnabled() then return end
    local info = {}
    local function add(label, value)
        if value then info[#info+1] = ("%s %.1f"):format(label,value) end
    end
    add("App", getMetric(api.GetApplicationMetric,last))
    add("Addons", getMetric(api.GetOverallMetric,last))
    local ok, top
    if type(api.GetTopKAddOnsForMetric) == "function" then
        ok, top = pcall(api.GetTopKAddOnsForMetric,last,3)
    end
    if ok and type(top) == "table" and #top > 0 then
        for i=1,math.min(#top,3) do
            local r = top[i]
            local ms = r and r.metricValue
            if type(ms) == "number" and ms >= 1 and ms < 1e9 then
                add(plainName(r.addOnName), ms)
            end
        end
    else
        for _, name in ipairs({"Snippets","DaylightUI","DaylightUI_UnitFrames"}) do
            add(name, getMetric(api.GetAddOnMetric,name,last))
        end
    end
    if #info > 0 then return table.concat(info,"   ") end
end

local function stopFrames()
    if frames.driver then frames.driver:SetScript("OnUpdate",nil) end
    frames.remaining, frames.context, frames.paintStart = nil, nil, nil
end

-- Daylight queues global style changes for a later update. Its core
-- emits RepaintCore before notifying the modules and StyleChanged after.
-- These two observers time that interval, not the entire game frame.
-- Record one completed sample so a stopped trace cannot leave a span open.
local host = _G.DaylightUI
if enabled and type(host.On) == "function" then
    host.On("RepaintCore",function()
        frames.paintStart=nil
        if not frames.remaining or not recording() then return end
        local ok,now=pcall(clock)
        if ok and type(now)=="number" then
            frames.paintStart,frames.paintContext=now,frames.phase or frames.context
        end
    end)
    host.On("StyleChanged",function()
        local start=frames.paintStart
        frames.paintStart=nil
        if not start or not recording() then return end
        local ok,now=pcall(clock)
        if not ok or type(now)~="number" or now<start then return end
        local ms=(now-start)*1000
        frames.paints=frames.paints+1
        frames.paintPeak=math.max(frames.paintPeak,ms)
        local line=("%.2f ms near %s"):format(ms,frames.paintContext)
        pcall(trace,now,"OnEvent","SNIPPETS_STYLE",line)
    end)
end

local function observe(_, elapsed)
    if not recording() then return stopFrames() end
    if type(elapsed) == "number" and elapsed >= .05 and elapsed < 1e6 then
        local ms = elapsed * 1000
        local ok, metrics = pcall(frameMetrics)
        local detail = ok and metrics or "Addon timings unavailable"
        local line = ("%.1f ms near %s   /   %s"):format(ms,frames.context,detail)
        frames.count = frames.count + 1
        local slow = frames.slow
        slow[#slow+1] = {ms=ms, line=line}
        table.sort(slow, function(a,b) return a.ms>b.ms end)
        slow[7] = nil
        -- Perfy's regular OnEvent record accepts a string payload. Never
        -- report names of profiles, characters, drafts or imported pieces.
        local timed, now = pcall(clock)
        if timed and type(now) == "number" then pcall(trace,now,"OnEvent","SNIPPETS_FRAME",line) end
    end
    frames.remaining = frames.remaining - 1
    if frames.remaining <= 0 then stopFrames() end
end

local function observeAfter(span, ms)
    if span.label:match("^Daylight%.Batch") then span.batch = span.label end
    if span.label:match("^HUD%.Step%.") then span.phase = span.label end
    if span.parent then
        if span.batch then
            -- A full HUD update can finish several modules in one frame.
            -- Don't label that frame with just the last module it touched.
            local outer=span.parent
            if (outer.label=="HUD.Step.apply" or outer.label=="HUD.Step.restore")
                and outer.batch and outer.batch~=span.batch then
                outer.batch=outer.label
            else outer.batch=span.batch end
        end
        if span.phase then span.parent.phase = span.phase end
        return
    end
    if not span.batch and ms < 8 then return end
    local label = span.batch and span.batch ~= "Daylight.Batch" and span.batch or span.label
    if not frames.driver then frames.driver = CreateFrame("Frame") end
    if not frames.remaining then frames.driver:SetScript("OnUpdate",observe) end
    frames.context, frames.remaining, frames.phase = plainName(label), 5, span.phase
end

local function printFrames()
    if frames.paints>0 then
        S.Say(("Daylight style repaints near Snippets    %dx    %.2f ms peak between callbacks."):format(
            frames.paints,frames.paintPeak))
    end
    if frames.count==0 then
        S.Say("No frames of 50 ms or more sampled near Snippets actions. Record a HUD change with Perfy.")
        return
    end
    S.Say(("%d slow frames sampled. Timings in ms from WoW's latest tick."):format(frames.count))
    for _,row in ipairs(frames.slow) do S.Say(row.line) end
    S.Say("Nearby actions and addon timings can overlap. They do not establish the cause.")
end

local function leave(span, ok, ...)
    parent = span.parent
    local timed, endTime = pcall(clock)
    if timed and type(endTime) == "number" and pcall(trace, endTime, "Leave", span.name) then
        local ms = math.max(0, (endTime - span.start) * 1000)
        if parent then parent.children = parent.children + ms end
        -- A sampling failure must never interrupt a preview or restore.
        pcall(observeAfter, span, ms)
        local row = P.stats[span.label]
        if not row then
            row = { label = span.label, count = 0, total = 0, peak = 0, own = 0, peakOwn = 0 }
            P.stats[span.label] = row
        end
        local own = math.max(0, ms - span.children)
        row.count, row.total, row.own = row.count + 1, row.total + ms, row.own + own
        row.peak, row.peakOwn = math.max(row.peak, ms), math.max(row.peakOwn, own)
    else failed() end
    if not ok then error((...), 0) end
    return ...
end

-- Use the Perfy function name / addon path convention. Line 0 denotes
-- a logical section, which may include work done inside Daylight itself.
function S.Watch(file, label, fn, split)
    if not enabled then return fn end
    local suffix = " Snippets/" .. file .. ".lua:0:0"
    local base = "Snippets." .. label .. suffix
    return function(...)
        if not recording() then return fn(...) end
        local key, name = label, base
        if split then
            local known,part = pcall(split,...)
            if known and type(part)=="string" then
                key = label .. "." .. part
                name = "Snippets." .. key .. suffix
            end
        end
        local timed, start = pcall(clock)
        if not timed or type(start) ~= "number" or not pcall(trace, start, "Enter", name) then
            failed()
            return fn(...)
        end
        local span = { parent = parent, start = start, label = key, name = name, children = 0 }
        parent = span
        return leave(span, pcall(fn, ...))
    end
end

function P.Top(cumulative)
    local rows = {}
    local column = cumulative and "own" or "peakOwn"
    for _, row in pairs(P.stats) do rows[#rows+1] = row end
    table.sort(rows, function(a,b)
        if a[column] == b[column] then return a.label < b.label end
        return a[column] > b[column]
    end)
    return rows
end

function P.Command(action)
    if not P.available then
        S.Say(P.fault and "Perfy stopped responding. Check it and reload the UI."
            or "Enable !!!Perfy and restart WoW to record Snippets.")
        return
    end
    if action == "reset" then
        stopFrames()
        frames.slow,frames.count,frames.paints,frames.paintPeak={},0,0,0
        P.stats = {}
        S.Say("Cleared the Snippets timing summary. Perfy recordings are unchanged.")
        return
    end
    if action == "frames" then return printFrames() end
    local total = action == "total"
    if action ~= "" and not total then
        S.Say("Use /perfy start 10 to record. Try /snip perf, /snip perf frames, /snip perf total or /snip perf reset.")
        return
    end
    local rows = P.Top(total)
    local on = recording()
    if #rows == 0 then
        S.Say(on and "Perfy is recording. Use Snippets, then run /snip perf again."
            or "Run /perfy start 10, reproduce the delay, then use /snip perf.")
        return
    end
    local longest=rows[1]
    for _,row in ipairs(rows) do if row.peak>longest.peak then longest=row end end
    S.Say(("%s this session. Longest call    %s    %.2f ms"):format(
        on and "Recording" or "Recorded",longest.label,longest.peak))
    for i = 1, math.min(7,#rows) do
        local r = rows[i]
        if total then
            S.Say(("%s    %.2f ms self total    %.2f ms avg self    %dx"):format(r.label,r.own,r.own/r.count,r.count))
        else
            S.Say(("%s    %.2f ms self    %.2f ms peak    %dx"):format(r.label,r.peakOwn,r.peak,r.count))
        end
    end
    if frames.count>0 or frames.paints>0 then S.Say("See /snip perf frames for slow frames and style repaints.") end
    S.Say(total and "Self excludes nested Snippets work. /snip perf reset clears this summary."
        or "Peak includes nested Snippets work. Self excludes it. /snip perf total shows cumulative time.")
end
