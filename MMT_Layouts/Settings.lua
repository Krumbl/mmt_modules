-- Layouts: settings page (under MODULES in /mmt).

local _, mod = ...
local MMT = MMT
local M = mod.M
local H = MMT.ConfigHelpers
local UI = MMT.UI

local function Opt(key)
    return function() return M.db[key] end, function(v) M.db[key] = v end
end

M.Page = function(_, page)
    local top = H.Intro(page, "Gives each character its own action bars: your current ones, or a stored setup (healer, tank, ...). They update themselves, after combat if they are fighting. Install the module on every account.")
    local W, X2, GAP = H.TILE_W, H.TILE_W + H.TILE_GAP, H.TILE_GAP
    local TILE_H, ON_H = 336 + UI.ROW, 138       -- the left column: Send to, On This Character

    -- Send to: the scenario, and who gets what in it
    local tile, T = H.Tile(page, 0, top, W, TILE_H, "Send to", "Interface\\Icons\\INV_Misc_GroupNeedMore")
    local ROWS, ROW_H, IN_W = 7, 23, W - 16
    T:Cycle("Scenario", function()
        local items = {}
        for _, name in ipairs(mod.ScenarioNames()) do items[#items + 1] = { value = name, text = name } end
        return items
    end, function() return M.db.scenario end, mod.SelectScenario)
    local box
    local function NewScenario()
        if mod.NewScenario(box:GetText()) then box:SetText("") box:ClearFocus() end
    end
    box = UI.EditBox(tile, IN_W - 132, "Name, e.g. Dungeon", NewScenario)
    T:Add(box, UI.ROW + 2)
    local new = UI.Button(tile, 56, "New", NewScenario)
    new:SetPoint("LEFT", box, "RIGHT", 6, 0)
    UI.Tooltip(new, "New scenario", "Starts as a copy of the chosen one.")
    local del = H.ConfirmButton(tile, 64, "Delete", mod.DeleteScenario)
    del:SetPoint("LEFT", new, "RIGHT", 6, 0)
    T:Space(8)   -- room for the list's scroll arrow

    local function Choices(key)
        local items = { { value = "NONE", text = "Leave as is" } }
        if not MMT.IsSelf(key) then items[2] = { value = "MINE", text = "My current bars" } end
        for _, name in ipairs(mod.SetupNames()) do
            items[#items + 1] = { value = "SETUP:" .. name, text = name }
        end
        return items
    end
    local list = H.List(tile, IN_W, ROWS, ROW_H, function(l)
        local row = CreateFrame("Frame", nil, l)
        row.label = UI.Label(row, "")
        row.label:SetPoint("LEFT", 0, 0)
        row.label:SetWidth(112)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row.pick = UI.Dropdown(row, 146, "",
            function() return row.key and Choices(row.key) or {} end,
            function()
                if not row.key then return nil end
                local kind, name = mod.Choice(row.key)
                return kind == "SETUP" and "SETUP:" .. name or kind
            end,
            function(v)
                local name = v:match("^SETUP:(.*)$")
                mod.SetChoice(row.key, name and "SETUP" or v, name)
                MMT.RefreshConfig()      -- "My current bars" shows who gets them
            end)
        row.pick:SetPoint("LEFT", 116, 0)
        row.status = UI.Label(row, "")
        row.status:SetPoint("LEFT", row.pick, "RIGHT", 6, 0)
        row.status:SetPoint("RIGHT", 0, 0)
        row.status:SetJustifyH("LEFT")
        row.status:SetWordWrap(false)
        row.status:SetTextColor(0.6, 0.64, 0.68)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            local result = self.key and mod.results[self.key]
            if not result then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(MMT.ShownName(self.key))
            GameTooltip:AddLine(result.text, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return row
    end, function(row, key)
        row.key = key
        local result = mod.results[key]
        row.label:SetText(MMT.ShownName(key) .. (MMT.IsSelf(key) and " (you)" or ""))
        row.status:SetText(result and result.short or "")
        row.pick.Refresh()
    end)
    T:Add(list, ROWS * ROW_H + 16)
    local go, so = Opt("onlineOnly")
    T:Check("Only online members", go, so,
        "The list shows only you and the members who are online or in your group: only they can get a layout. Off: the whole team, offline members too (they are skipped when you send).")
    T:Button("Edit setups...", function() mod.ToggleEditor() end)
    local send = T:Button("Send now", function() mod.Send() end)
    UI.Tooltip(send, "Send now", "Gives everyone what the list says. Also: /mmtlayout send, or with a scenario's name after it. Not in combat.")

    local _, R = H.Tile(page, 0, top - TILE_H - GAP, W, ON_H, "On This Character", "Interface\\Icons\\INV_Misc_Gear_01")
    local ga, sa = Opt("accept")
    R:Cycle("When a layout arrives", {
        { value = "NOW", text = "Apply at once" },
        { value = "ASK", text = "Ask first" },
    }, ga, sa)
    local undo = R:Button("Undo the last layout", function() mod.Undo() end)
    UI.Tooltip(undo, "Undo the last layout", "Puts back the bars and click casting this character had before the last layout from the team. One step.")
    R:Note("Only layouts from team members arrive.")

    -- My current bars: which of the sender's own bars go to members set to it
    local mineTile, S = H.Tile(page, X2, top, W, 400, "My current bars", "Interface\\Icons\\INV_Misc_Note_01")
    S:Note("Your own bars as they are when you press Send now, for members set to \"My current bars\". A setup has its own bars (Edit setups).")
    local who = S:Note("")
    who:SetWordWrap(false)
    local mark = H.Mark(mineTile)
    local function SetAll(on)
        for _, bar in ipairs(mod.BARS) do M.db.bars[bar.id] = on end
        MMT.RefreshConfig()
    end
    local half = (W - 16 - 6) / 2
    local all = S:Add(UI.Button(S.parent, half, "All bars", function() SetAll(true) end), UI.ROW + 4)
    local none = UI.Button(S.parent, half, "No bars", function() SetAll(false) end)
    none:SetPoint("LEFT", all, "RIGHT", 6, 0)
    for _, bar in ipairs(mod.BARS) do
        S:Check(bar.label,
            function() return M.db.bars[bar.id] end,
            function(v) M.db.bars[bar.id] = v and true or false end, bar.tip)
    end
    local mineParts = H.After(mark)      -- dimmed while no one gets them
    local MINE_H = -S.y + 4
    mineTile:SetHeight(MINE_H)

    -- what goes with every layout, setups too
    local everyTile, E = H.Tile(page, X2, top - MINE_H - GAP, W, 120, "Sent with every layout", "Interface\\Icons\\INV_Misc_Gear_08")
    local ge, se = Opt("clearEmpty")
    E:Check("Also clear empty slots", ge, se,
        "A slot that is empty in what is sent (your bars or a setup) is emptied on the member. Off: they keep what they have there.")
    if mod.clicksAvailable then
        local gc, sc = Opt("clicks")
        E:Check("Click casting", gc, sc,
            "Your bindings of the game's Click Casting window go to every member who gets bars or a setup, unless the setup has click casting of its own; they replace the member's own. Only members of your class take them over.")
    end
    E:Note("Macros go by name, spells as the rank the member knows. What a member can't have leaves its slot as it is.")
    -- ends level with the left column, unless its text needs more
    everyTile:SetHeight(math.max(-E.y + 4, TILE_H + GAP + ON_H - MINE_H - GAP))

    local function Render()
        local keys, mine = {}, {}
        for _, key in ipairs(mod.ListedMembers()) do
            keys[#keys + 1] = key
            if mod.Choice(key) == "MINE" then mine[#mine + 1] = MMT.ShownName(key) end
        end
        list:Render(keys)
        UI.SetActive(undo, mod.UndoData() and true or false)
        if #mine > 0 then
            who:SetText("Sent to: " .. table.concat(mine, ", ") .. ".")
            who:SetTextColor(UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3])
        else
            who:SetText(("No one in %s gets these now."):format(M.db.scenario or "this scenario"))
            who:SetTextColor(0.6, 0.6, 0.6)
        end
        -- dimmed only: they can still be set before a member is switched to them
        for _, part in ipairs(mineParts) do part:SetAlpha(#mine > 0 and 1 or 0.45) end
    end
    page.OnRefresh = Render
    Render()
end
