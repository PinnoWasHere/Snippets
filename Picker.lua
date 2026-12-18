-- Screen-space inspection only. No scripts, hooks, attributes, or anchors on
-- another addon's regions. GetCursorPosition and our candidate boxes use pixels.
local _, S = ...
local api = S.api
if not api then return end
local secret = _G.issecretvalue or function() return false end

local function number(n)
    return not secret(n) and type(n) == "number" and n == n and n > -1e7 and n < 1e7
end

local function visible(region)
    local shown = region:IsVisible()
    if secret(shown) or not shown then return false end
    if region.GetEffectiveAlpha then
        local alpha = region:GetEffectiveAlpha()
        if not number(alpha) or alpha <= 0.01 then return false end
    end
    return true
end

local function bounds(region, x, y)
    if not visible(region) then return end
    local owner = region.GetEffectiveScale and region or region:GetParent()
    local scale = owner:GetEffectiveScale()
    local l, r, b, t = region:GetLeft(), region:GetRight(), region:GetBottom(), region:GetTop()
    if not (number(scale) and scale > 0 and number(l) and number(r) and number(b) and number(t)) then return end
    if r <= l or t <= b then return end
    if x and (x < l * scale or x > r * scale or y < b * scale or y > t * scale) then return end
    -- A two-anchor FontString may occupy a whole bar. Narrow it to its ink
    -- without ever reading its contents. Skip restricted measurements.
    if region:GetObjectType() == "FontString" then
        local w, h = region:GetStringWidth(), region:GetStringHeight()
        if not number(w) or not number(h) or w < 1 or h < 1 then return end
        local dx, dy = math.max(0, r - l - w - 3), math.max(0, t - b - h - 2)
        local align, valign = region:GetJustifyH(), region:GetJustifyV()
        if secret(align) or secret(valign) then return end
        if align == "LEFT" then r = r - dx
        elseif align == "RIGHT" then l = l + dx
        else l, r = l + dx / 2, r - dx / 2 end
        if valign == "TOP" then b = b + dy
        elseif valign == "BOTTOM" then t = t - dy
        else b, t = b + dy / 2, t - dy / 2 end
        if x and (x < l * scale or x > r * scale or y < b * scale or y > t * scale) then return end
    end
    return l * scale, r * scale, b * scale, t * scale
end

local function consider(scan, target, part, region, priority)
    if not target or secret(region) or type(region) ~= "table" or not region.GetLeft then return end
    if scan.watch then
        local watched = scan.watch[target.family .. "/" .. target.key]
        if watched then
            local ok, l,r,b,t = pcall(bounds, region)
            if ok and l then
                if watched.observe then watched.observe(part,l,r,b,t,target)
                else S.Gallery.Observe(watched,part,l,r,b,t) end
            end
        end
        return
    end
    local ok, l, r, b, t = pcall(bounds, region, scan.x, scan.y)
    if not ok or not l then return end
    local area = (r - l) * (t - b)
    local best = scan.best
    if best and (best.priority > priority or (best.priority == priority and best.area <= area)) then return true end
    scan.best = { target = target, part = part, l = l, r = r, b = b, t = t, area = area, priority = priority }
    return true
end

local function unitKey(kind, unit, uf)
    if kind == "party" then return "party" end
    if kind == "partypet" then return "partyPet" end
    if kind == "raid" then
        -- The layout actually in use may follow the ten-player style.
        local key = uf and uf.Raid and uf.Raid.laidKey
        if key == "raid20" or key == "raid40" or key == "raid" then return key end
        local raid = uf and uf.Raid
        local db = uf and uf.module and uf.module.db
        if raid and raid.KeyFor and raid.ShownSize and db then return raid.KeyFor(db, raid.ShownSize()) end
        return "raid"
    end
    if type(unit) ~= "string" then return end
    if unit:match("^arena%d+$") then return "arena" end
    return unit
end

local function auraRegion(scan, target, part, container, uf)
    if not container then return end
    consider(scan, target, part, container, 6)
    if uf and uf.Auras and uf.Auras.HolderFor then
        local h = uf.Auras.HolderFor(container)
        consider(scan, target, part, h, 6)
    end
end

local function auraSet(scan, target, set, uf)
    if type(set) ~= "table" then return end
    auraRegion(scan, target, "buffs", set.buffs, uf)
    auraRegion(scan, target, "debuffs", set.debuffs, uf)
    auraRegion(scan, target, "cc", set.cc, uf)
    if set.extra then
        for i = 1, 4 do
            local slot = set.extra["x" .. i]
            if slot then
                auraRegion(scan, target, "a" .. i, slot.buffs, uf)
                auraRegion(scan, target, "a" .. i, slot.debuffs, uf)
            end
        end
    end
end

local function unitExtras(scan, target, frame, parts, uf)
    -- Additional geometry absent from API.Parts in 1.28. A missing optional
    -- region simply leaves that group available in the flyout's parts menu.
    consider(scan, target, "marker", frame.marker, 6)
    consider(scan, target, "role", frame.roleIcon, 6)
    consider(scan, target, "leader", frame.leaderIcon, 6)
    consider(scan, target, "name", frame.tab, 2)
    consider(scan, target, "name", frame.nameTag, 2)
    consider(scan, target, "status", frame.readyIcon, 6)
    consider(scan, target, "status", frame.summonIcon, 6)
    consider(scan, target, "status", frame.rezIcon, 6)
    local badges = parts.badges
    if type(badges) == "table" then
        consider(scan, target, "role", badges.role, 6)
        consider(scan, target, "leader", badges.leader, 6)
        consider(scan, target, "rest", badges.rest, 6)
        consider(scan, target, "rest", badges.combat, 6)
        consider(scan, target, "status", badges.pvp, 6)
    end
    if type(parts.texts) == "table" then
        for i = 1, 4 do consider(scan, target, "t" .. i, parts.texts[i], 5) end
    end
    local set = frame.auraSet
    if not set and uf then
        local key = target.key
        if key == "target" then set = uf.auras
        elseif key == "player" or key == "focus" or key == "pet" then set = uf[key .. "Auras"] end
    end
    auraSet(scan, target, set, uf)
    if frame.sampleSet ~= set then auraSet(scan, target, frame.sampleSet, uf) end
end

local function inspectUnit(scan, target, frame, p, uf)
    if not target then return end
    -- Detached bars can be visible even when the body is faded out.
    consider(scan, target, "power", p.power, 3)
    consider(scan, target, "powerText", frame.powerText, 5)
    if not visible(frame) then return end
    consider(scan, target, "frame", frame, 1)
    consider(scan, target, "health", p.health, 2)
    consider(scan, target, "power", p.line, 2)
    consider(scan, target, "name", p.row, 2)
    consider(scan, target, "name", p.name, 5)
    consider(scan, target, "percent", p.percent or frame.percentText, 5)
    consider(scan, target, "portrait", p.portrait, 4)
    consider(scan, target, "level", p.level, 6)
    consider(scan, target, "crest", p.crest, 6)
    unitExtras(scan, target, frame, p, uf)
    -- Keep the *whole* unit frame clear when editing one of its bars.
    -- Detached bars get their own placement without spanning the screen.
    local hit=scan.best
    if hit and hit.target==target then
        local l,r,b,t=bounds(frame)
        if l and hit.l<r and hit.r>l and hit.b<t and hit.t>b then
            hit.owner={l=l,r=r,b=b,t=t}
        end
    end
end

local function scanUnit(scan, frame, unit, kind, uf)
    local target = S.UnitTarget(unitKey(kind, unit, uf), unit)
    if not target then return end
    if kind == "partypet" and type(frame.owner) == "table" then
        local owner = frame.owner.unitToken
        if not secret(owner) and type(owner) == "string" then target.ownerUnit = owner end
    end
    inspectUnit(scan, target, frame, api.Parts(frame) or {}, uf)
    if kind == "party" and type(frame.ptarget) == "table" then
        local f = frame.ptarget
        local token = f.unitToken
        if secret(token) or type(token) ~= "string" then token = unit and (unit .. "target") end
        inspectUnit(scan, S.UnitTarget("partyTarget", token), f, {
            health = f.health, power = f.power, name = f.nameText, percent = f.percentText,
            portrait = f.portrait, texts = f.extraTexts,
        }, uf)
    end
end

local function cast(scan, target, f)
    if not target or not visible(f) then return end
    local p = api.Parts(f) or {}
    consider(scan, target, "cast", f, 4)
    consider(scan, target, "cast", p.bar or f.bar, 4)
    consider(scan, target, "icon", p.icon, 6)
    consider(scan, target, "spell", p.name or f.text, 6)
    consider(scan, target, "time", p.time or f.time, 6)
end

local function scanCast(scan, frame, unit)
    if type(unit) ~= "string" then return end
    if frame.kind == "party" or unit:match("^party%d+$") then unit = "party" end
    cast(scan, S.CastTarget(unit), frame)
end

local function scanPersonal(scan)
    local f = api.GetMoverFrame("unitframes.personal")
    if not f or not visible(f) then return end
    local t = S.UnitTarget("personal")
    consider(scan, t, "frame", f, 1)
    consider(scan, t, "health", f.healthBar, 2)
    consider(scan, t, "power", f.powerBar, 3)
    consider(scan, t, "percent", f.healthText, 5)
    consider(scan, t, "powerText", f.powerText, 5)
    consider(scan, t, "combo", f.combo, 4)
end

local function scanPlate(scan, f, unit)
    if not visible(f) or secret(f.friendly) then return end
    local t = S.PlateTarget(f.friendly == true)
    if not secret(unit) and type(unit) == "string" then t.unit = unit end
    local p = api.Parts(f) or {}
    consider(scan, t, "health", p.health, 2)
    consider(scan, t, "name", p.name, 5)
    consider(scan, t, "percent", p.healthText, 5)
    consider(scan, t, "power", p.power, 3)
    consider(scan, t, "level", p.level, 6)
    consider(scan, t, "guild", p.guild, 5)
    consider(scan, t, "marker", p.marker, 6)
    consider(scan, t, "quest", p.quest, 6)
    consider(scan, t, "quest", p.questCount, 6)
    if p.cast and not f.friendly then cast(scan, t, p.cast) end
    local set = f.sampleAuras or f.auras
    if set then
        consider(scan, t, "buffs", set.buffs, 5)
        consider(scan, t, "buffs", set.helps, 5)
        consider(scan, t, "debuffs", set.debuffs, 5)
        consider(scan, t, "cc", set.cc, 5)
        consider(scan, t, "auras", set.defensives, 5)
    end
end

local function namespace(scope)
    local mod = _G.DaylightUI:GetModule(scope)
    return mod and mod.ns
end

-- API.Frames returns live, assigned units. Daylight's own sample tiles
-- are deliberately absent from that iterator. Inspect their geometry too.
local function groupFrames(scan, uf, kind, module)
    local g = module and module.group
    if not g then return end
    local key = unitKey(kind, nil, uf)
    -- The empty placement holder can be visible even when solo.
    if key and (_G.DaylightUI.testMode or g.buttons and #g.buttons > 0) then
        local list = _G.DaylightUI.testMode and g.preview or g.buttons
        for _, b in ipairs(list or {}) do
            if visible(b) then
                consider(scan, S.UnitTarget(key), "group", g.holder, 0)
                break
            end
        end
    end
    if not _G.DaylightUI.testMode then return end
    for _, b in ipairs(g.preview or {}) do
        if visible(b) then
            local unit = b.unitToken
            if secret(unit) then unit = nil end
            pcall(scanUnit, scan, b, unit, kind, uf)
            if kind == "party" then
                if b.pet then pcall(scanUnit, scan, b.pet, nil, "partypet", uf) end
                if b.casts then
                    local target = S.CastTarget("party")
                    if b.casts.inside then pcall(cast, scan, target, b.casts.inside) end
                    if b.casts.own then pcall(cast, scan, target, b.casts.own) end
                end
            end
        end
    end
end

local function swing(scan, uf)
    local h = uf and uf.swing
    if not h then return end
    local t = S.HUDTarget("swing")
    for _, row in ipairs(h.rows or {}) do
        local key = row.def and row.def.key
        local part = S.swingParts[key]
        if part then
            local main = row.pod and row:GetParent() == row.pod and part or "swing"
            consider(scan, t, main, row, 3)
            consider(scan, t, main, row.bar, 3)
            consider(scan, t, part, row.label, 5)
            consider(scan, t, part, row.time, 5)
            consider(scan, t, part, row.icon, 5)
        end
    end
end

local function chat(scan, ns)
    local main, side = S.HUDTarget("chat"), S.HUDTarget("chatSide")
    local holder = api.GetMoverFrame("chat")
    local p = holder and api.Parts(holder) or {}
    consider(scan, main, "text", p.area, 2)
    consider(scan, main, "tabs", p.tabRow, 4)
    consider(scan, main, "frame", p.box, 2)
    local box = ns and ns.Box
    for _, k in ipairs({ "main", "side" }) do
        local b = box and box[k]
        if b then
            local t = k == "main" and main or side
            consider(scan, t, t.part, b.panel, 2)
            consider(scan, t, t.part, b.frame, 2)
            consider(scan, t, "tabs", b.strip, 4)
            consider(scan, t, "tabs", b.actions, 4)
            consider(scan, t, "tabs", b.row, 4)
        end
    end
    local input = ns and ns.Chat and ns.Chat.TypingBox and ns.Chat.TypingBox()
    consider(scan, main, "input", input, 5)
end

local function quests(scan, ns)
    local t = S.HUDTarget("quests")
    consider(scan, t, "progress", api.GetMoverFrame("quests.progress"), 4)
    consider(scan, t, "arrow", api.GetMoverFrame("quests.arrow"), 4)
    consider(scan, t, "journal", ns and ns.Journal and ns.Journal.holder, 2)
    for row in api.Frames("questrow") do
        if consider(scan, t, "tracker", row, 3) then
            local p = api.Parts(row) or {}
            consider(scan, t, "text", p.title, 5)
            consider(scan, t, "colors", p.bar, 4)
            for _, label in ipairs(p.objectives or {}) do consider(scan, t, "text", label, 5) end
        end
    end
end

local function panel(scan, ns)
    local p = ns and ns.Panel
    local t = S.HUDTarget("map")
    local overMap
    if p then
        -- The main meter slides behind the minimap while folding.
        overMap = consider(scan, t, "map", p.mapArea, 3)
        consider(scan, S.HUDTarget("data"), "text", p.dataArea, 3)
        consider(scan, S.HUDTarget("data"), "text", p.dataBox, 2)
        consider(scan, S.HUDTarget("xp"), "xp", p.xp, 3)
        consider(scan, S.HUDTarget("panel"), "shell", p.arrow, 3)
    end
    local map = ns and ns.Minimap
    if map then
        for _, field in ipairs({ "clock", "location", "coords", "fps" }) do
            local f = map[field]
            if f then
                consider(scan, t, field, f, 5)
                consider(scan, t, field, f.text, 6)
            end
        end
    end
    for _, e in ipairs(api.MeterWindows()) do
        local m = S.MeterTarget(e.id, e)
        if not overMap or e.id ~= "main" then consider(scan, m, m.part, api.GetMeterWindow(e.id), 3) end
        if e.id == "main" and p and not overMap then
            consider(scan, m, "window", p.meterBox, 2)
            consider(scan, m, "window", p.meterFrame, 2)
        elseif e.id == "threat" and ns and ns.ThreatMeter then
            consider(scan, m, "meter", ns.ThreatMeter.win, 3)
            consider(scan, m, "visibility", ns.ThreatMeter.tab, 4)
        end
    end
    for row, token in api.Frames("meterrow") do
        if not secret(token) and type(token) == "string" then
            local id = token:match("^([^:]+):")
            if id and not (overMap and id == "main") and (not scan.best or scan.best.priority <= 5) then
                local ok, l = pcall(bounds, row, scan.x, scan.y)
                if ok and l then
                    local m = S.MeterTarget(id)
                    consider(scan, m, "meter", row, 4)
                    local parts = api.Parts(row) or {}
                    consider(scan, m, "text", parts.name, 5)
                    consider(scan, m, "text", parts.amount, 5)
                end
            end
        end
    end
end

local function buffBar(scan, key, bar, preview)
    if not bar or bar.aside then return end
    local target = S.HUDTarget(key)
    consider(scan, target, key, preview, 3)
    consider(scan, target, key, bar.frame, 3)
    consider(scan, target, key, bar.weaponFrame, 4)
    if bar.previewActive or not bar.frame or not visible(bar.frame) then return end
    -- The mover can be just one row tall. A second row or a popout can
    -- extend outside it. Inspect the actual icon rectangles, never aura data.
    local function icons(list)
        for _, icon in ipairs(list or {}) do
            if consider(scan, target, key, icon, 5) and key == "buffs" then
                local parts = api.Parts(icon) or {}
                consider(scan, target, "barText", parts.duration, 6)
                consider(scan, target, "barText", parts.count, 6)
            end
        end
    end
    for _, list in pairs(bar.buttons or {}) do icons(list) end
    for _, item in pairs(bar.consolidated or {}) do
        if type(item) == "table" then icons(item.buttons) end
    end
end

local function buffs(scan, ns)
    if not ns then return end
    buffBar(scan, "buffs", ns.Bar, _G.DaylightUIBuffsPreview)
    buffBar(scan, "debuffs", ns.DebuffBar, _G.DaylightUIDebuffsPreview)
    local t = S.HUDTarget("reminders")
    for icon in api.Frames("buffreminder") do consider(scan, t, "reminder", icon, 5) end
    for _, icon in ipairs(ns.ReminderRow and ns.ReminderRow.active or {}) do consider(scan, t, "reminder", icon, 5) end
end

local function actionExtras(scan, ns)
    if not ns or not ns.Cooldowns or not api.GetSetting("ActionBars", "cooldowns") then return end
    local t = S.HUDTarget("cooldowns")
    for _, key in ipairs(ns.Cooldowns.VIEWERS or {}) do consider(scan, t, "options", _G[key], 2) end
end

-- A permanent 640x640 placement anchor surrounds the player. Only its
-- active flare pieces count, otherwise empty space would steal HUD clicks.
local function procs(scan, ns)
    local t = S.HUDTarget("procs")
    for _, effect in pairs(ns and ns.Flares and ns.Flares.live or {}) do
        for _, piece in ipairs(effect.parts or {}) do consider(scan, t, "options", piece.frame, 2) end
    end
end

local function titles(scan)
    consider(scan, S.HUDTarget("zone"), "options", _G.DaylightUIZoneTitle, 2)
    consider(scan, S.HUDTarget("bg"), "options", api.GetMoverFrame("qol.bgcount"), 2)
    consider(scan, S.HUDTarget("flight"), "options", api.GetMoverFrame("qol.welcome"), 2)
end

local scanners = { Procs = procs, QoL = titles, Chat = chat, InfoPanel = panel, Quests = quests, Buffs = buffs, ActionBars = actionExtras }
local function hud(scan)
    for key, def in pairs(S.hudCatalog) do
        if def[4] and api.IsModuleEnabled(def[1]) then
            local f = api.GetMoverFrame(def[4])
            if f then consider(scan, S.HUDTarget(key), def[3], f, 1) end
        end
    end
    for scope, inspect in pairs(scanners) do
        if api.IsModuleEnabled(scope) then pcall(inspect, scan, namespace(scope)) end
    end
end

local kinds = { "unit", "party", "partypet", "raid" }
function S.Hit(x, y, watch)
    if InCombatLockdown() or not number(x) or not number(y) then return end
    local scan = { x = x, y = y, watch = watch }
    if api.IsModuleEnabled("UnitFrames") then
        local mod = _G.DaylightUI:GetModule("UnitFrames")
        local uf = mod and mod.ns
        for _, kind in ipairs(kinds) do
            for frame, unit in api.Frames(kind) do
                if not secret(unit) then pcall(scanUnit, scan, frame, unit, kind, uf) end
            end
        end
        for frame, unit in api.Frames("castbar") do
            if not secret(unit) then pcall(scanCast, scan, frame, unit) end
        end
        if uf then
            pcall(groupFrames, scan, uf, "party", uf.Party)
            pcall(groupFrames, scan, uf, "raid", uf.Raid)
            pcall(swing, scan, uf)
            local pets = uf.RaidPets and uf.RaidPets.group
            if pets then
                local target = S.UnitTarget(unitKey("raid", nil, uf))
                for _, pet in ipairs(_G.DaylightUI.testMode and pets.preview or pets.buttons or {}) do
                    consider(scan, target, "raidPets", pet, 2)
                end
            end
        end
        pcall(scanPersonal, scan)
    end
    if api.IsModuleEnabled("Nameplates") then
        for frame, unit in api.Frames("nameplate") do pcall(scanPlate, scan, frame, unit) end
    end
    if api.IsModuleEnabled("ActionBars") then
        for frame, key in api.Frames("actionbar") do
            if not secret(key) then consider(scan, S.ActionTarget(key), "layout", frame, 1) end
        end
    end
    hud(scan)
    return scan.best
end

-- Re-find one selected component without keeping any live WoW regions.
-- Prefer the precise clicked part (the text may be much smaller than the
-- bar) and the closest copy on grouped frames. A gallery item represents
-- the entire group, so use the same union as the picked-look markers.
function S.SelectionBounds(f)
    local d=f.dest
    local rect={}
    local group=d.family=="unit" and (d.key=="party" or d.key:match("^raid"))
    local watcher={[d.slot]=rect,group=group}
    local last,nearest=f.box
    local owner={}
    function watcher.observe(part,l,r,b,t,target)
        if f.precise and f.target.unit and target.unit and target.unit~=f.target.unit then return end
        if d.family=="unit" and part=="frame" then
            if not owner.l then owner.l,owner.r,owner.b,owner.t=l,r,b,t
            else
                owner.l,owner.r=math.min(l,owner.l),math.max(r,owner.r)
                owner.b,owner.t=math.min(b,owner.b),math.max(t,owner.t)
            end
        end
        if not f.precise then return S.Gallery.Observe(watcher,part,l,r,b,t) end
        if part~=f.part then return end
        local distance=last and ((l+r-last.l-last.r)^2+(b+t-last.b-last.t)^2) or 0
        if not nearest or distance<nearest then
            rect.l,rect.r,rect.b,rect.t,nearest=l,r,b,t,distance
        end
    end
    S.Hit(-1,-1,{[d.family.."/"..d.key]=watcher})
    if not rect.l then return end
    if owner.l and rect.l<owner.r and rect.r>owner.l and rect.b<owner.t and rect.t>owner.b then
        rect.owner=owner
    end
    return rect
end

-- Every position is in UIParent units, even when the selected frame uses
-- a different effective scale. Keep the controls inside the screen and
-- avoid both the selection and the movable toolbar wherever space allows.
function S.PlacePalette(w,rect)
    local p=w.palette
    local sw,sh=UIParent:GetWidth(),UIParent:GetHeight()
    local scale=math.min(1,(sw-16)/p:GetWidth(),(sh-16)/p:GetHeight())
    local pw,ph=p:GetWidth()*scale,p:GetHeight()*scale
    local ui=UIParent:GetEffectiveScale()
    local x,y=(sw-pw)/2,sh-110-ph
    local bar=w.notice
    local k=bar:GetEffectiveScale()/ui
    local bx,by=bar:GetLeft(),bar:GetBottom()
    if bx and by then
        bx,by=bx*k,by*k
        x=bx+(bar:GetWidth()*k-pw)/2
        y=by-ph-14
        if y<8 then y=by+bar:GetHeight()*k+14 end
    end
    if rect then
        local body=rect.owner or rect
        local l,r,b,t=math.min(rect.l,body.l)/ui,math.max(rect.r,body.r)/ui,
            math.min(rect.b,body.b)/ui,math.max(rect.t,body.t)/ui
        local cx,cy=(l+r-pw)/2,(b+t-ph)/2
        local function candidate(px,py)
            px=math.max(8,math.min(sw-pw-8,px))
            py=math.max(8,math.min(sh-ph-8,py))
            if px<r+5 and px+pw>l-5 and py<t+5 and py+ph>b-5 then return end
            if bx and by and px<bx+bar:GetWidth()*k+4 and px+pw>bx-4
                and py<by+bar:GetHeight()*k+4 and py+ph>by-4 then return end
            x,y=px,py
            return true
        end
        -- Daylight may put an external name just above the health bar.
        local above=rect.owner and 23 or 13
        if not candidate(cx,b-ph-13) and not candidate(cx,t+above) and not candidate(r+13,cy) then
            candidate(l-pw-13,cy)
        end
    end
    p:ClearAllPoints()
    p:SetScale(scale)
    p:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",math.max(8,math.min(sw-pw-8,x))/scale,
        math.max(8,math.min(sh-ph-8,y))/scale)
end
