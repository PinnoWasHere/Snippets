-- Only wrap Snippets entry points. In particular, none of the millions of
-- inner path comparisons get a trace entry. Named child spans cover the
-- expensive Daylight calls in LookParts, LookSources and LookPreview.
local _, S = ...
if not S.api or not S.Perf or not S.Perf.available then return end
local G = S.Gallery
local function sections(owner, file, prefix, keys)
    for key in keys:gmatch("%S+") do
        local fn = owner[key]
        if type(fn) == "function" then owner[key] = S.Watch(file, prefix..key, fn) end
    end
end
sections(S,"Draft","Draft.","BeginDraft PauseDraft DraftAction Stage AdoptLook Rewind DiscardDraft SaveDraft CompareLooks")
sections(S,"Flyout","Editor.","ShowHit StartPicking Window Render Close")
if S.Design then sections(S.Design,"EditorTools","Design.","Select Try Compare Use Edit History") end
sections(S,"Targets","Editor.","ReadView")
sections(S,"Picker","Picker.","Hit")
sections(S,"Live","Editor.","Apply CheckOriginals")
sections(S,"HUD","Editor.","HUDMenu")
sections(S,"Menus","Editor.","OpenMenu")
sections(S.Menus,"Menus","Editor.","toggleSamples")
sections(S,"Sources","Color.","ResolveColors SharedUsers")
sections(S.Colors,"Colors","Color.","begin refresh")
S.ApplyEntry=S.Watch("Live","Entry",S.ApplyEntry,function(edit,_,preview)
    local t=S.DraftTarget(edit)
    local owner=t and (t.family=="meter" and "meter" or t.key~="" and t.key or t.family) or "unknown"
    return (preview and "Preview." or "Save.")..owner
end)
sections(G,"LookSources","Library.","Import ImportJob Advance DraftJob Snapshot Keep Unkeep")
if S.Styles then sections(S.Styles,"Styles","Style.","Copy Try Remove") end
if S.EditorTools then sections(S.EditorTools,"EditorTools","Editor.","Clipboard Find UseStyle") end
sections(G,"Selection","Selection.","ToggleLock Pick ChooseVersion")
sections(G,"LookPreview","HUD.","Preview")
G.StepHUD=S.Watch("LookPreview","HUD.Step",G.StepHUD,function(job) return job.phase end)
sections(G,"Gallery","Gallery.","AdvanceHUD CancelHUD Dismiss")
sections(G,"Gallery","Gallery.","Read OpenPage Open Leave Choose Hit KeepSelection Tab Library Compare Theme History Filter Use DropCurrent OpenPicks KeepTray ClearTray")
sections(G,"GalleryUI","Gallery.","Mount Render Markers")
if G.Browser then
    sections(G.Browser,"Browser","Page.","Open Advance Select Similar Group Find Grid Tab Check Keep Drop HUD Import Source")
    G.Browser.Page=S.Watch("Browser","Page.Paginate",G.Browser.Page)
    sections(G.Browser,"GalleryPage","Page.","Mount Draw")
    sections(G.Sample,"Samples","Sample.","Paint Context")
end
