-- Party Watch: settings page (under MODULES in /mmt), three tabs:
-- Cast Bars, Recent Activity, Frames and Members.

local _, mod = ...
local MMT = MMT
local M = mod.M
local H = MMT.ConfigHelpers
local UI = MMT.UI

local function Opt(key)
    return function() return M.db[key] end,
           function(v) M.db[key] = v; mod.Layout() end
end

local function Color(col, text, key)
    col:Color(text, function() return M.db[key] end, function(c) M.db[key] = c; mod.Layout() end)
end

M.Page = function(_, page)
    local INTRO = H.Intro(page, "See what the team is doing: a cast bar on each party frame and their recent abilities next to it. Party only. Shift + drag moves the free-standing column, Shift-right-click opens this page.")
    local panels = H.TabStrip(page, INTRO, {
        { "cast", "Cast Bars", "Spell_Holy_GreaterHeal" },
        { "act", "Recent Activity", "Spell_Holy_MindVision" },
        { "who", "Frames and Members", "INV_Misc_GroupNeedMore" },
    }, H.SYNC_RESERVE)
    local X2, W = H.TILE_W + H.TILE_GAP, H.TILE_W

    -- Cast Bars -------------------------------------------------------------
    local p = panels.cast
    local _, L = H.Tile(p, 0, 0, W, 330, "Cast Bar", "Interface\\Icons\\Spell_Holy_GreaterHeal")
    L:Check("Show cast bars", Opt("castShow"))
    local gp, sp = Opt("castPosition")
    L:Cycle("Position", {
        { value = "FRAME", text = "On the frame" },
        { value = "BELOW", text = "Below the frame" },
        { value = "ABOVE", text = "Above the frame" },
    }, gp, sp)
    local gi, si = Opt("castIcon")
    L:Cycle("Spell icon", {
        { value = "LEFT", text = "Left" },
        { value = "RIGHT", text = "Right" },
        { value = "OFF", text = "Off" },
    }, gi, si)
    local gn, sn = Opt("castName")
    L:Check("Spell name", gn, sn)
    local gt, st = Opt("castTime")
    L:Check("Time left", gt, st, "Hidden while the game keeps the cast times secret (in combat); the bar still runs.")
    local gin, sin = Opt("castInterrupt")
    L:Check("Show \"Interrupted\"", gin, sin, "When someone interrupts the cast, the bar turns red for a second.")
    L:Note("On the frame, the bar covers the power bar while casting.")

    local _, R = H.Tile(p, X2, 0, W, 330, "Size and Colours", "Interface\\Icons\\INV_Misc_Gear_01")
    local gh, sh = Opt("castHeight")
    R:Slider("Height", 8, 30, 1, gh, sh)
    local gba, sba = Opt("castBgAlpha")
    R:Slider("Background opacity", 0, 1, 0.05, gba, sba, "%.2f")
    local gw, sw = Opt("castWidth")
    R:Slider("Width (0 = as wide as the frame)", 0, 300, 2, gw, sw)
    local gx, sx = Opt("castX")
    R:Slider("Offset x", -100, 100, 1, gx, sx)
    local gy, sy = Opt("castY")
    R:Slider("Offset y", -100, 100, 1, gy, sy)
    Color(R, "Cast", "castColor")
    Color(R, "Channel", "channelColor")
    Color(R, "Interrupted", "interruptColor")
    Color(R, "Failed", "failedColor")

    -- Recent Activity ---------------------------------------------------------
    p = panels.act
    local ACT_H = 240
    local _, A = H.Tile(p, 0, 0, W, ACT_H, "Recent Abilities", "Interface\\Icons\\Spell_Holy_MindVision")
    A:Check("Show recent abilities", Opt("actShow"))
    local gd, sd = Opt("actDirection")
    A:Cycle("Direction", {
        { value = "LEFT", text = "Left of the frame" },
        { value = "RIGHT", text = "Right of the frame" },
        { value = "UP", text = "Above the frame" },
        { value = "DOWN", text = "Below the frame" },
    }, gd, sd)
    local gm, sm = Opt("actMarkInterrupt")
    A:Check("Show interrupted casts (red cross)", gm, sm)
    local gsi, ssi = Opt("sendInstants")
    A:Check("Send my casts to the team", gsi, ssi,
        "The game gives no event for a party member's instant spells and hides the name of their cast-time spells, so each character's Party Watch sends the spells it finished (at most one message a second). Off: the others don't see this character's instants, and can't ignore its cast-time spells.")
    local gins, sins = Opt("actInstants")
    A:Check("Show instant spells", gins, sins, "Off: only cast-time spells and channels get icons, and this character no longer sends its instants to the team. To send nothing at all, switch off \"Send my casts to the team\" above.")
    local gc, sc = Opt("actCombatOnly")
    A:Check("Only in combat", gc, sc)
    local gtt, stt = Opt("actTooltips")
    A:Check("Tooltips on the icons", gtt, stt, "Mouseover shows the spell, who and how long ago; Shift-click puts the spell on the ignore list. Off: the icons let clicks through.")
    A:Note("Newest next to the frame with a gold edge; older ones slide out and fade.")

    -- Ignored Spells (below Recent Abilities): a name box, the list with a remove button per spell
    local it, I = H.Tile(p, 0, -(ACT_H + H.TILE_GAP), W, 240, "Ignored Spells", "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
    local IN_W = W - 16
    local ROWS, ROW_H = 5, 20
    local list
    local function Render() list:Render(mod.IgnoredList()) end
    mod.RefreshPage = Render

    local box
    local function AddTyped()
        local name = mod.AddIgnored(box:GetText())
        if name then box:SetText("") box:ClearFocus() Render() end
    end
    box = UI.EditBox(it, IN_W - 56, "Spell name or ID, then Enter", function() AddTyped() end)
    I:Add(box, UI.ROW + 4)
    local add = UI.Button(it, 50, "Add", AddTyped)
    add:SetPoint("LEFT", box, "RIGHT", 6, 0)
    I:Space(6)   -- room for the list's scroll arrow

    list = H.List(it, IN_W, ROWS, ROW_H, function(l, i)
        local row = CreateFrame("Frame", nil, l)
        H.RowBackground(row, i)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ROW_H - 4, ROW_H - 4)
        row.icon:SetPoint("LEFT", 4, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.label = UI.Label(row, "")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.label:SetPoint("RIGHT", -26, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        local x = UI.TextButton(row, "x", function()
            if row.name then M.db.ignore[row.name] = false Render() end
        end, 20)
        x:SetPoint("RIGHT", -2, 0)
        return row
    end, function(row, name)
        row.name = name
        -- the spell's icon: it matched a spell; a question mark: the game doesn't know the name
        local icon = mod.IgnoredIcon(name)
        row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.label:SetText(icon and name or (name .. "  |cff9aa3ae(no spell found)|r"))
    end)
    I:Add(list, ROWS * ROW_H + 10, 0)
    Render()
    I:Button("Clear all", function()
        for name in pairs(M.db.ignore) do M.db.ignore[name] = false end
        Render()
    end)
    I:Note("Or Shift-click an icon on screen. A party member's cast-time spell is removed once its Party Watch names it (a moment after).")

    local _, B = H.Tile(p, X2, 0, W, 330, "Icons", "Interface\\Icons\\INV_Misc_Gear_01")
    local gn2, sn2 = Opt("actCount")
    B:Slider("Icons shown", 1, 10, 1, gn2, sn2)
    local gs2, ss2 = Opt("actSize")
    B:Slider("Icon size", 14, 48, 1, gs2, ss2)
    local gsp, ssp = Opt("actSpacing")
    B:Slider("Spacing", 0, 10, 1, gsp, ssp)
    local gf, sf = Opt("actFade")
    B:Slider("Fade after (s, 0 = never)", 0, 30, 1, gf, sf)
    local gsl, ssl = Opt("actSlide")
    B:Slider("Slide time (s)", 0, 1, 0.05, gsl, ssl, "%.2f")
    local gax, sax = Opt("actX")
    B:Slider("Offset x", -100, 100, 1, gax, sax)
    local gay, say = Opt("actY")
    B:Slider("Offset y", -100, 100, 1, gay, say)

    -- Frames and Members ------------------------------------------------------
    p = panels.who
    local _, F = H.Tile(p, 0, 0, W, 330, "Frames", "Interface\\Icons\\INV_Misc_GroupNeedMore")
    local ga, sa = Opt("attach")
    F:Cycle("Attach to", {
        { value = "AUTO", text = "Auto (HUF, else Blizzard)" },
        { value = "HUF", text = "HUF party frames" },
        { value = "BLIZZARD", text = "Blizzard party frames" },
        { value = "FREE", text = "Free-standing column" },
    }, ga, sa)
    -- the core's "Team windows: exceptions", as on the Info window and Quest Tracker pages
    -- (a change there fires LEAD_CHANGED: the bars redraw)
    local leadBtn
    leadBtn = F:Button("Lead window only...", function()
        if MMT.ToggleTeamWindowExceptions then MMT.ToggleTeamWindowExceptions(leadBtn) end
    end)
    MMT.UI.Tooltip(leadBtn, "Lead window only", "Opens \"Team windows: exceptions\": choose whether the cast bars and recent abilities show on every client or only on the lead client (the FTL leader, else the group leader). The setting for all team windows is on the core's FTL page (\"Team windows show on\").")
    local glk, slk = Opt("locked")
    F:Check("Lock the free-standing column", glk, slk)
    F:Button("Reset its position", function() M.db.point = { unpack(M.defaults.point) } mod.Layout() end)
    F:Button("Test (20 s)", function() mod.Test() end)
    F:Note("A frame missing (e.g. your own character without a party frame) goes to the free-standing column.")

    -- one checkbox per team member, redrawn when the team changes (the core calls
    -- page.OnRefresh then), so a member added later shows without a reload. More
    -- members than fit in the tile go into more columns.
    local MEM_H = 330
    local mt, T = H.Tile(p, X2, 0, W, MEM_H, "Members", "Interface\\Icons\\INV_Misc_Note_01")
    local TOP, checks, keys = T.y, {}, {}
    local FIT = math.max(1, math.floor((MEM_H + TOP - 8) / UI.ROW) - 1)   -- rows, one kept for "Others"
    local go, so = Opt("others")
    local others = T:Check("Others in the group (not in the team)", go, so)
    local function RenderMembers()
        wipe(keys)
        for i, key in ipairs(MMT.SortedMembers()) do keys[i] = key end
        local cols = math.max(1, math.ceil(#keys / FIT))
        local rows = math.ceil(#keys / cols)   -- even columns
        local colW = T.width / cols
        for i, key in ipairs(keys) do
            local cb = checks[i]
            if not cb then
                cb = UI.Check(mt, T.width, "",
                    function() return keys[i] and mod.MemberOn(keys[i]) end,
                    function(v)
                        local k = keys[i]
                        if not k then return end
                        if v then M.db.members[k] = nil else M.db.members[k] = false end   -- false: off
                        mod.Layout()
                    end)
                checks[i] = cb
            end
            local col, row = math.floor((i - 1) / rows), (i - 1) % rows
            cb:ClearAllPoints()
            cb:SetPoint("TOPLEFT", mt, "TOPLEFT", T.x + col * colW, TOP - row * UI.ROW)
            cb:SetWidth(colW - 8)
            cb.label:SetText(MMT.ShownName(key))
            cb.Refresh()
            cb:Show()
        end
        for i = #keys + 1, #checks do checks[i]:Hide() end
        others:ClearAllPoints()
        others:SetPoint("TOPLEFT", mt, "TOPLEFT", T.x, TOP - rows * UI.ROW)
    end
    page.OnRefresh = RenderMembers
    RenderMembers()
end
