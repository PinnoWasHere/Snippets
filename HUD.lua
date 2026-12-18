-- Clickable HUD components and the same components in the flyout. Store these
-- stable keys in a draft, never the host frame or any live unit/quest data.
local _, S = ...
local api = S.api
if not api then return end

local labels = {
    swing = "Swing timer", swingMain = "Main hand", swingOff = "Off hand", swingRanged = "Ranged",
    bars = "Bars", effects = "Bar animation", colors = "Colors", text = "Text", tabs = "Tabs & buttons",
    input = "Chat input", messages = "Messages", filters = "Filters & alerts", history = "History",
    whispers = "Whispers", bubbles = "Chat bubbles", secondary = "Second panel", links = "Link tooltips",
    tracker = "Tracker layout", behavior = "Behavior", progress = "Progress pop-up", navigation = "Navigation",
    arrow = "Quest arrow", journal = "Quest log", map = "Minimap", location = "Location", clock = "Clock",
    fps = "Framerate", coords = "Coordinates", slots = "Slots", meter = "Meter bars", window = "Window",
    visibility = "Visibility & mode", allMeters = "All meters", orbs = "XP orbs", xp = "Experience bar",
    rep = "Reputation bar", reminder = "Missing buffs", raidBuffs = "Raid buffs", selfBuffs = "Self buffs",
    consumables = "Consumables", barText = "Timers & stacks", a1 = "Extra aura group 1", a2 = "Extra aura group 2",
    a3 = "Extra aura group 3", a4 = "Extra aura group 4", options = "Settings", group = "Group layout", raidPets = "Raid pets",
}
for k, v in pairs(labels) do S.parts[k] = v end

-- module, title, default part, optional mover and the page for simple targets
local catalog = {
    swing = { "UnitFrames", "Swing timer", "swing", "unitframes.swing", "UnitFrames.swing" },
    combo = { "UnitFrames", "Combo points", "combo", "unitframes.combo" },
    druid = { "UnitFrames", "Druid form bars", "bars", "unitframes.druidBars", "UnitFrames.druidbars" },
    leader = { "UnitFrames", "Leader tools", "options", "unitframes.leader", "UnitFrames.leader" },
    chat = { "Chat", "Chat", "frame", "chat", "Chat.chat" },
    chatSide = { "Chat", "Second chat panel", "secondary", "chat.side", "Chat.chat" },
    quests = { "Quests", "Quest tracker", "tracker", "quests.tracker" },
    gameTracker = { "InfoPanel", "Game quest tracker", "tracker", "infopanel.tracker", "InfoPanel.tracker" },
    map = { "InfoPanel", "Minimap", "map", nil, "InfoPanel.map" },
    panel = { "InfoPanel", "Info panel", "shell", "infopanel", "InfoPanel.panel" },
    data = { "InfoPanel", "Data texts", "text", nil, "InfoPanel.data" },
    databar = { "InfoPanel", "Data bar", "frame", "infopanel.databar", "InfoPanel.databar" },
    xp = { "InfoPanel", "Experience bar", "xp", "infopanel.xp", "InfoPanel.xp" },
    rep = { "InfoPanel", "Reputation bar", "rep", "infopanel.rep", "InfoPanel.xp" },
    buffs = { "Buffs", "Buffs", "buffs", nil, "Buffs.buffs" },
    debuffs = { "Buffs", "Debuffs", "debuffs", nil, "Buffs.debuffs" },
    reminders = { "Buffs", "Buff reminders", "reminder", nil, "Buffs.buffs" },
    procs = { "Procs", "Proc alerts", "options" },
    micro = { "ActionBars", "Micro menu", "options", "actionbars.microMenu" },
    bags = { "ActionBars", "Bag bar", "options", "actionbars.bagBar" },
    totems = { "ActionBars", "Totem timers", "options", "actionbars.totemtimers" },
    cooldowns = { "ActionBars", "Cooldown manager", "options", nil, "cdm.layout" },
    flight = { "QoL", "Flight timer", "options", "qol.flight", "QoL.flight" },
    bg = { "QoL", "Battleground timers", "options", "qol.bg" },
    zone = { "QoL", "Zone title", "options", nil, "QoL.zone" },
}
S.hudCatalog = catalog

function S.HUDTarget(key)
    local def = catalog[key]
    if def then return { family = "hud", scope = def[1], key = key, title = def[2], part = def[3] } end
end

function S.MeterTarget(id, window)
    if type(id) ~= "string" then return end
    if not window then
        for _, e in ipairs(api.MeterWindows()) do if e.id == id then window = e break end end
    end
    if not window or window.id ~= id or type(window.path) ~= "string" then return end
    return { family = "meter", scope = "InfoPanel", key = id, meter = id, title = window.name or id,
        prefix = window.path .. ".", part = window.kind == "summary" and "visibility" or "meter" }
end

local function lookup(groups)
    local out = {}
    for id, paths in pairs(groups) do
        for key in paths:gmatch("%S+") do out[key] = id end
    end
    return out
end
local chat = lookup({
    fade = "hides idleAfter ignoreGains lineTime lineFadeIn",
    text = "media.font outline lineSpacing align",
    input = "inputSizeOwn inputSize inputAt boxInputAt typeLift",
    tabs = "topLine tabDots mentionGlow hideButtons copyButton menuButton voiceButton tabSize",
    messages = "shortTags channelNumbers tagLetters worldChannelsFirst classColors levels timestamps links",
    links = "linkTooltips linkTooltipSpot linkTooltipCompare linkTooltipDelay",
    filters = "spamRepeats spamAds alertName alertSound groupLines",
    history = "arrowHistory history historyLogout historyLines",
    whispers = "whisperSound guildSound whisperTabs whispersIn whispersButton whisperPreview whisperSide tilesMax tileArt tileSize previewTime cardAt cardWidth cardHeight awayOn awayWhen",
})
local quest = lookup({
    text = "media.font capsTitles questLevels questTags tagLetter questParty hideDone",
    progress = "progress progressScale progressHold media.progress media.progressBack",
    behavior = "tracker filter filterRow sort hereFirst foldReady readyLast fightFocus instances hoverDim rowTips rowTipKind emptyHeader",
})
local swing = lookup({
    bars = "mainHand offHand ranged stopCue rangeText showText queue",
    colors = "fill classColor cleaveOwn",
})
local swingParts = { main = "swingMain", off = "swingOff", ranged = "swingRanged" }
S.swingParts = swingParts
local map = { clock = "clock", location = "location", fps = "fps", coords = "coords" }
local reminders = { raid = "raidBuffs", self = "selfBuffs", items = "consumables" }
local meter = lookup({
    visibility = "enabled mode session inGroup inCombat inInstance clickThrough auto at unit rows belowRows",
    window = "detached width height",
    text = "textSize nameColorBy nameColor classText",
    colors = "barColor barCustom gradient trackAlpha pullLine pullColor",
    fade = "ownFade",
})
local shared = lookup({ allMeters = "meter.numbers meters.sameFight meters.backToCurrent meter.onJoin meter.onInstance media.meter media.meterBack media.meterFont" })
local function look(p)
    if p:match("^fade%.") or p:match("%.fade%.") then return "fade" end
    if p:match("^shell%.") or p:match("^frameStyle%.") or p:match("%.shell%.") or p:match("%.frameStyle%.") then return "shell" end
    if p:match("^barFx%.") or p:match("%.barFx%.") then return "effects" end
end

function S.HUDSection(target, row)
    local key, page, p = target.key, row.page, row.path
    if target.family == "meter" then
        if page ~= "InfoPanel.meter" then return end
        if shared[p] then return "allMeters", p end
        if key == "main" and p == "map.meterSide" then return "window", p end
        if p:sub(1, #target.prefix) ~= target.prefix then return end
        local field = p:sub(#target.prefix + 1)
        return look(field) or meter[field] or (field:match("^columns%.") and "visibility")
            or (field:match("^barGradient%.") and "colors") or "meter", field
    end
    local def = catalog[key]
    if not def or def[5] and page ~= def[5] then return end
    local style = look(p)
    if key == "swing" then
        local field = p:match("^swing%.(.+)$")
        if not field then return end
        return style or swing[field] or swingParts[field:match("^bars%.([%a]+)%.")]
            or (field:match("^colors%.") or field:match("^customGradient%.")) and "colors" or "swing", field
    elseif key == "combo" then
        if p:match("^combo%.") then return "combo", p:sub(7) end
    elseif key == "chat" or key == "chatSide" then
        return style or chat[p] or (p:match("^side") and "secondary") or (p:match("^bubble") and "bubbles") or "frame", p
    elseif key == "quests" then
        if page == "Quests.colors" then return "colors", p end
        if page == "Quests.map" then return "journal", p end
        if page == "Quests.navigation" then return p:match("^nav%.arrow") and "arrow" or "navigation", p end
        if page == "Quests.tracker" then
            return style or quest[p] or (p:match("^sizes%.") and "text") or (p:match("^clicks%.") and "behavior") or "tracker", p
        end
    elseif key == "map" then
        return style or map[p:match("^map%.([%a]+)%.")] or "map", p:sub(5)
    elseif key == "data" or key == "databar" then
        return style or (p:match("^data%.slot") or p:match("^databar%.left") or p:match("^databar%.right")
            or p == "databar.center") and "slots" or target.part, p
    elseif key == "xp" or key == "rep" then
        if (key == "rep") ~= (p:match("^rep%.") ~= nil) then return end
        return style or (p:match("^orbs%.") and "orbs") or target.part, p
    elseif key == "reminders" then
        if p:match("^settings%.reminder%.") then
            return reminders[p:match("^settings%.reminder%.([%a]+)%.")] or "reminder", p
        end
    elseif key == "buffs" or key == "debuffs" then
        if p:match("^settings%.reminder%.") then return end
        local field = p:match("([^.]+)$")
        if field:find("List") or field == "filter" or field == "bossOnly" or field == "maxTime" then return "filters", field end
        if field:find("ime") or field == "countSize" or field == "expiring" or field == "textOutline" then return "barText", field end
        return style or key, field
    elseif key == "bg" then
        if p:match("^bg") then return "options", p end
    elseif key == "micro" or key == "bags" or key == "totems" then
        if key == "micro" and (p:match("^micro") or p == "skinMenus") or key == "bags" and p:match("^bagBar")
            or key == "totems" and p:match("^totemTimers") then return p:find("Fade%.") and "fade" or "options", p end
    else
        return style or target.part, p
    end
end

-- Navigation only. Resolve each target's settings on selection, never on
-- hover. Don't require a target, a cast in progress or a full raid to edit.
function S.HUDMenu()
    local categories, group = {}
    local function category(key, title)
        group = { key = key, text = title, children = {} }
    end
    local function add(t, part, label)
        if not t or not api.IsModuleEnabled(t.scope) then return end
        if #group.children == 0 then categories[#categories + 1] = group end
        local entry = { key = #group.children + 1, text = label or t.title,
            target = t, part = part or t.part }
        group.children[#group.children + 1] = entry
    end
    local function components(keys)
        for k in keys:gmatch("%S+") do add(S.HUDTarget(k)) end
    end
    category("casts", "Cast bars & swing timer")
    components("swing")
    for _, k in ipairs({ "player", "target", "focus", "party" }) do add(S.CastTarget(k), "cast") end
    category("group", "Party & raid")
    add(S.UnitTarget("party"), "health")
    add(S.UnitTarget("raid"), "health")
    if api.IsModuleEnabled("UnitFrames") then
        for _, k in ipairs({ "raid20", "raid40" }) do
            if api.GetSetting("UnitFrames", k .. ".follow") == false then add(S.UnitTarget(k), "health") end
        end
    end
    add(S.UnitTarget("partyPet"), "health")
    add(S.UnitTarget("partyTarget"), "health")
    add(S.UnitTarget("arena"), "health")
    components("leader")
    category("auras", "Buffs, debuffs & auras")
    components("buffs debuffs reminders procs")
    for _, k in ipairs({ "target", "player", "party", "raid", "focus", "pet" }) do
        local target = S.UnitTarget(k)
        add(target, "buffs", target.title .. " auras")
    end
    category("map", "Chat, quests & minimap")
    components("chat chatSide quests map")
    add(S.HUDTarget("quests"), "journal", "Quest log on the map")
    if api.IsModuleEnabled("InfoPanel") then
        local tracker = S.CurrentRow("InfoPanel", "tracker.enabled")
        if tracker and not tracker.hidden then components("gameTracker") end
    end
    category("meters", "Meters & info panel")
    if api.IsModuleEnabled("InfoPanel") then
        for _, e in ipairs(api.MeterWindows()) do add(S.MeterTarget(e.id, e)) end
    end
    components("panel data databar xp rep")
    category("units", "Unit frames & nameplates")
    for _, k in ipairs({ "player", "target", "focus", "pet", "personal", "targettarget", "focustarget", "pettarget" }) do
        add(S.UnitTarget(k), "health")
    end
    add(S.PlateTarget(false), "health")
    add(S.PlateTarget(true), "health")
    components("combo druid")
    category("actions", "Action bars & cooldowns")
    for k in ("main bar2 left right bar5 bar6 bar7 bar8 stance pet possess totem"):gmatch("%S+") do
        add(S.ActionTarget(k), "layout")
    end
    components("micro bags totems cooldowns")
    category("other", "Other timers & titles")
    components("flight bg zone")
    return categories
end
