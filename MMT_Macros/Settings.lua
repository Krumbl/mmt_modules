-- MMT Macros: settings page (under MODULES in /mmt), two tabs: Macros (the
-- viewer, Viewer.lua) and Settings.

local _, mod = ...
local MMT = MMT
local M = mod.M
local H = MMT.ConfigHelpers

M.Page = function(_, page)
    local INTRO = H.Intro(page, "Every character gets the macros for its class, spec and zone, with the team's names filled in. Make and change them here, or in the file, then /reload. Sync to team sends what you did here to the other characters.")
    local panels, _, height = H.TabStrip(page, INTRO, {
        { "view", "Macros", "INV_Misc_Book_09" },
        { "set", "Settings", "INV_Misc_Gear_01" },
    }, H.SYNC_RESERVE)
    local refreshViewer = mod.BuildViewer(panels.view, height)

    local p, W, X2 = panels.set, H.TILE_W, H.TILE_W + H.TILE_GAP
    local _, L = H.Tile(p, 0, 0, W, height, "Settings", "Interface\\Icons\\INV_Misc_Gear_01")
    L:Cycle("Zone", mod.ZoneModes, function() return M.db.zoneMode end, mod.SetZoneMode)
    L:Note("Auto: dungeon macros in dungeons and raids, world macros elsewhere. Only on this character; the Macros button of Quick Settings switches the whole team.")
    L:Button("Write the macros now", function() mod.Write(true) end)
    L:Check("Changes in the file replace edits made here",
        function() return M.db.fileWins end, mod.SetFileWins,
        "For a macro you edited on the Macros tab and whose text was changed in the file afterwards. On: the file's text is used, and the edit can be brought back on the Macros tab. Off: your edit stays.")
    L:Header("Macro sets")
    local files = 0
    for _, set in ipairs(mod.sets) do if not set.own then files = files + 1 end end
    if files == 0 then
        L:Note("No macros from a file. Make them with New on the Macros tab, or in Interface\\AddOns\\MMT_MyMacros:\n1. Copy Macros.example.lua to Macros.lua\n2. Change the macros in Macros.lua\n3. /reload\nAll fields and variables are explained in the file.")
    end
    for _, set in ipairs(mod.sets) do
        L:Check(set.own and set.name or ("%s (%d)"):format(set.name, #set.entries),
            function() return mod.IsSetOn(set.name) end,
            function(v) mod.SetSetOn(set.name, v) end,
            "Off: its macros are no longer written. The ones already made stay until you delete them.")
    end

    local _, R = H.Tile(p, X2, 0, W, height, "Problems", "Interface\\Icons\\INV_Misc_Note_01")
    local problems = R:Note("")

    page.OnRefresh = function()
        refreshViewer()
        problems:SetText(#mod.problems > 0 and "|cffff6666" .. mod.Plain(table.concat(mod.problems, "\n")) .. "|r" or "None.")
    end
    mod.RefreshPage = function() if page:IsVisible() then page.OnRefresh() end end
end
