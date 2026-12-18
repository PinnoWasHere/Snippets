local addon, S = ...
if not S.api then return end

-- Bindings.xml declares optional shortcuts. No existing key is rebound.
_G.BINDING_HEADER_SNIPPETS = "Snippets"
_G.BINDING_NAME_SNIPPETS_PICK = "Toggle Design Mode"
_G.BINDING_NAME_SNIPPETS_CURSOR = "Edit part under cursor"

local function command(text)
    if not S.BeginDraft or not S.ResolveColors or not S.Menus or not S.HUDMenu or not S.EditorTools then
        S.Say("Restart WoW to load the Snippets editor update.")
        return
    end
    local action = (text or ""):lower():match("^%s*(.-)%s*$")
    if action == "perf" or action:match("^perf%s") then
        if not S.Perf then return S.Say("Restart WoW to load the Perfy integration.") end
        return S.Perf.Command(action:match("^perf%s*(.*)$"))
    end
    if action == "off" or action == "close" then S.Close() return end
    if action == "help" then
        S.Say("/snip toggles Design Mode. /snip gallery opens Browse. /snip perf shows timings during a Perfy recording.")
        S.Say("/snip import opens a gallery code. /snip looks or /snip collection tries styles. /snip hud lists components. /snip drafts switches drafts.")
        S.Say("/snip picked reviews your picks. /snip eyedropper copies a style. /snip styles opens the clipboard.")
        return
    end
    if action == "" or action == "pick" or action == "design" then
        if S.window and S.window.root:IsShown() then S.Close() else S.StartPicking() end
    elseif action=="eyedropper" or action=="styles" then
        S.StartTool(action)
    elseif action == "looks" or action == "gallery" or action == "browse" or action == "import" or action == "collection" or action == "explore" or action=="picked" then
        if not (S.Gallery and S.Gallery.Open and S.Gallery.Mount) then
            S.Say("Restart WoW to load the Snippets gallery.")
            return
        end
        if action == "gallery" or action == "browse" or action == "collection" then
            S.Gallery.Open(action=="collection" and "kept" or "gallery")
        else
            S.Gallery.Open(action=="looks" and "hud" or action)
        end
    elseif action == "drafts" or action == "hud" then
        S.OpenMenu(action)
    elseif action == "cursor" then
        local blocked = S.Blocked()
        if blocked then S.Close() S.Say(blocked) return end
        S.ShowHit(S.Hit(GetCursorPosition()))
    elseif action == "undo" or action == "redo" then
        S.History(action == "redo")
    else
        S.Say("Try /snip, /snip gallery, /snip import, /snip perf or /snip help.")
    end
end

_G.SnippetsQuickEdit = command
_G.SLASH_SNIPPETSQUICKEDIT1 = "/snip"
_G.SLASH_SNIPPETSQUICKEDIT2 = "/snippets"
SlashCmdList.SNIPPETSQUICKEDIT = command

-- A running client may still use the previous TOC until it restarts.
-- Leave the restart message available without subscribing nil callbacks.
if not S.EditorTools or not S.Close then return end

-- Only an explicit launcher click can dismiss Daylight's settings. Slash
-- commands and bindings still respect the normal settings/Unlock guard.
local function launch(action)
    if not InCombatLockdown() and S.api.IsOptionsShown() then
        local panel = _G.DaylightUI.OptionsPanel
        if panel and panel.Toggle then panel.Toggle() end
    end
    command(action)
end

function _G.Snippets_OpenDesign()
    launch("design")
end

-- A native page gives Snippets both a Plugins sidebar entry and the Open
-- button on General > Plugins. No new profile settings are necessary.
local function entry(label, text, detail, action)
    return {type="button",label=label,text=text,desc=detail,
        func=function() launch(action) end,disabled=function() return InCombatLockdown() end}
end
_G.DaylightUI:RegisterModule(addon, {
    plugin=addon, label="Snippets", defaults={},
    options={pages={{id="main",label="Snippets",
        desc="Try changes on your HUD. Your Daylight profile stays as it is until you review and save.",
        groups={
            {label="Your HUD",items={
                entry("Design Mode","Start designing","Click any visible component to edit it or try another look.","design"),
                entry("Drafts","Choose draft","Resume, duplicate or rename a draft for this profile.","drafts"),
            }},
            {label="Looks",items={
                entry("Snippet Gallery","Browse","Explore your HUD, imports and saved components.","gallery"),
                entry("Daylight profile","Import","Paste a code from daylightui.com/profiles to try its components.","import"),
            }},
        },
    }}},
})

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_LEAVING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:SetScript("OnEvent", S.Close)

for _, event in ipairs({ "SetupShown", "UnlockChanged", "AfkScreenShown", "CampfireShown" }) do
    S.me.On(event, S.Close)
end
S.me.On("TestModeChanged", function()
    if not S.switchingSamples then
        S.ownsSamples = nil
        S.Close()
    end
end)
if S.DraftChanged then S.me.On("SettingChanged", S.DraftChanged) end
