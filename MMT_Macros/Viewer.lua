-- MMT Macros: the viewer on the settings page. A list of macros (this
-- character's, one class's or all in the files) and the chosen one in full:
-- as written in the file, and with the names filled in.
-- Only for looking: the macros are edited in the file.

local _, mod = ...
local MMT = MMT
local H = MMT.ConfigHelpers
local UI = MMT.UI

local ROW_H = 22
local GREY, GREEN, RED = "|cff9aa3ae", "|cff66ff66", "|cffff6666"
local QUESTION_ID = 134400   -- INV_Misc_QuestionMark
local ZONES = { dungeon = "Dungeon", world = "World" }

-- "|" starts a colour code in labels
function mod.Plain(s) return (s:gsub("|", "||")) end

local function ClassName(class)
    return LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
end

local function ColoredClass(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and c.colorStr and ("|c%s%s|r"):format(c.colorStr, ClassName(class)) or ClassName(class)
end

-- "Priest Discipline, Dungeon": whom an entry is for
local function ForWhom(row)
    if row.placeholder then return GREY .. "nothing for this character|r" end
    local class = row.class and ColoredClass(row.class) or "All classes"
    if row.spec then class = class .. " " .. row.spec end
    return row.zone and (class .. ", " .. ZONES[row.zone]) or class
end

-- the choices of "Show": HERE, ALL, and the classes that have macros
function mod.ViewChoices()
    local list, seen = { { value = "HERE", text = "This character" }, { value = "ALL", text = "All macros" } }, {}
    for _, set in ipairs(mod.sets) do
        for _, e in ipairs(set.entries) do
            if e.class and not seen[e.class] then
                seen[e.class] = true
                list[#list + 1] = { value = e.class, text = ClassName(e.class) }
            end
        end
    end
    return list
end

-- The rows for one of them. used: this character has this one now.
-- HERE: one row per macro, also those with nothing for this character.
-- A class: its own entries and those for all classes.
function mod.ViewRows(show)
    local chosen = mod.Choose()
    local rows = {}
    if show == "HERE" then
        for _, r in ipairs(chosen) do
            local e = r.entry
            rows[#rows + 1] = { id = r.name, name = r.name, body = r.body, account = r.account, set = r.set,
                icon = r.icon, class = e and e.class, spec = e and e.spec, zone = e and e.zone, placeholder = not e, used = true }
        end
        return rows
    end
    local used = {}
    for _, r in ipairs(chosen) do if r.entry then used[r.entry] = true end end
    for _, set in ipairs(mod.sets) do
        for _, e in ipairs(set.entries) do
            if show == "ALL" or not e.class or e.class == show then
                rows[#rows + 1] = { id = e, name = e.name, body = e.body, account = e.account, set = set.name,
                    icon = e.icon, class = e.class, spec = e.spec, zone = e.zone, used = used[e] or false }
            end
        end
    end
    return rows
end

-- what the game has for a macro this character uses: one line
function mod.ViewStatus(row)
    if not mod.IsSetOn(row.set) then return GREY .. "Its set is switched off.|r" end
    if not row.used then return GREY .. "Not used by this character now.|r" end
    local text, problem = mod.Fill(row.body)
    if not text then return RED .. "Not written: " .. mod.Plain(problem) .. ".|r" end
    local index = mod.FindMacro(row.name, row.account)
    if not index then return RED .. "Not in the game (see Settings > Problems).|r" end
    local _, _, body = GetMacroInfo(index)
    if MMT.Trim(body or "") == MMT.Trim(text) then return GREEN .. "In the game, up to date.|r" end
    return RED .. (mod.pending and "In the game with an older text: written when combat ends.|r"
        or "In the game with another text: \"Write the macros now\" updates it.|r")
end

-- the spell whose icon the game shows: the one #showtooltip names, else the first cast
local function IconSpell(body)
    for line in body:gmatch("[^\n]+") do
        local what = line:match("^#showtooltip%s+(.+)") or line:match("^/castsequence%s+(.+)") or line:match("^/cast%s+(.+)")
        if what then
            what = what:gsub("%b[]", ""):match("([^;]*)$"):gsub("reset=%S+", "")   -- the last choice has no condition
            what = MMT.Trim(what:match("^[^,]*")):gsub("^!", "")
            if what ~= "" then return what end
        end
    end
end

-- The icon for a row: what the game shows on the bar, else the file's, else
-- the spell's (the game only knows the icons of this character's spells).
function mod.ViewIcon(row)
    local index = row.used and mod.FindMacro(row.name, row.account)
    local icon = index and select(2, GetMacroInfo(index))
    if icon and icon ~= QUESTION_ID then return icon end
    if row.icon then return type(row.icon) == "number" and row.icon or "Interface\\Icons\\" .. row.icon end
    local spell = IconSpell(row.body)
    local ok, texture = pcall(C_Spell.GetSpellTexture, spell or "")
    return ok and texture or QUESTION_ID
end

-- fills the panel; returns its refresh function
function mod.BuildViewer(panel, height)
    local W, X2 = H.TILE_W, H.TILE_W + H.TILE_GAP
    local IN_W = W - 16
    local show, selected = "HERE", nil
    local Refresh

    -- left: the list ----------------------------------------------------------
    local lt, L = H.Tile(panel, 0, 0, W, height, "Macros", "Interface\\Icons\\INV_Misc_Book_09")
    L:Cycle("Show", mod.ViewChoices, function() return show end, function(v)
        show, selected = v, nil
        Refresh()
    end)
    L:Space(8)   -- room for the list's scroll arrow
    local rowCount = math.floor((height + L.y - 18) / ROW_H)
    local list = H.List(lt, IN_W, rowCount, ROW_H, function(parent, i)
        local b = CreateFrame("Button", nil, parent)
        H.RowBackground(b, i)
        b.sel = UI.Fill(b, UI.ACCENT[1], UI.ACCENT[2], UI.ACCENT[3], 0.15, "BORDER")
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.05)
        b.whom = UI.Label(b, "")
        b.whom:SetPoint("RIGHT", -8, 0)
        b.label = UI.Label(b, "")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(ROW_H - 4, ROW_H - 4)
        b.icon:SetPoint("LEFT", 6, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.label:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.label:SetPoint("RIGHT", b.whom, "LEFT", -6, 0)
        b.label:SetJustifyH("LEFT")
        b.label:SetWordWrap(false)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", function(self) if self.row.used then mod.Pickup(self.row) end end)
        b:SetScript("OnClick", function(self) selected = self.row.id Refresh() end)
        return b
    end, function(b, row)
        b.row = row
        b.label:SetText((row.used and "" or GREY) .. mod.Plain(MMT.MacroLabel(row.name)) .. (row.used and "" or "|r"))
        b.icon:SetTexture(mod.ViewIcon(row))
        b.icon:SetDesaturated(not row.used)   -- grey like its name
        b.whom:SetText(ForWhom(row))
        b.sel:SetShown(row.id == selected)
    end)
    L:Add(list, rowCount * ROW_H)
    local empty = UI.Label(lt, "No macros loaded: see the Settings tab.")
    empty:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -6)

    -- right: the chosen macro -----------------------------------------------------
    local rt, R = H.Tile(panel, X2, 0, W, height, "Text", "Interface\\Icons\\INV_Misc_Note_01")
    local function Text(below, gap, r, g, b)
        local fs = UI.Label(rt, "")
        fs:SetWidth(IN_W)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        if r then fs:SetTextColor(r, g, b) end
        if below then fs:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -gap)
        else fs:SetPoint("TOPLEFT", rt, "TOPLEFT", R.x, R.y) end
        return fs
    end
    local title = Text()
    local status = Text(title, 6)
    local fileHead = Text(status, 14, 1, 0.82, 0)
    local fileText = Text(fileHead, 4)
    local hereHead = Text(fileText, 14, 1, 0.82, 0)
    local hereText = Text(hereHead, 4)
    local drag = UI.Button(rt, 120, "Drag to bar", function() end)
    drag:SetPoint("BOTTOMLEFT", 8, 8)
    drag:RegisterForDrag("LeftButton")
    local current
    local function Pickup() if current then mod.Pickup(current) end end
    drag:SetScript("OnClick", Pickup)
    drag:SetScript("OnDragStart", Pickup)
    UI.Tooltip(drag, "Drag to bar", "Puts the macro on the cursor: drop it on an action bar. Dragging it out of the list works too.")

    local function ShowMacro(row)
        current = row
        for _, w in ipairs({ title, status, fileHead, fileText, hereHead, hereText }) do w:SetShown(row ~= nil) end
        drag:SetShown(row ~= nil and row.used)
        if not row then return end
        title:SetText(("%s  %s%s, from \"%s\"%s|r"):format(mod.Plain(row.name), ForWhom(row), GREY,
            mod.Plain(row.set), row.account and ", General tab" or ""))
        status:SetText(mod.ViewStatus(row))
        fileHead:SetText("In the file")
        fileText:SetText(row.placeholder and GREY .. "An empty macro, so the bars match on the whole team.|r" or mod.Plain(row.body))
        local text, problem = mod.Fill(row.body)
        hereHead:SetText(text and ("With the names, on this character (%d of %d)"):format(#text, mod.MAX_BODY)
            or "With the names, on this character")
        hereText:SetText(text and mod.Plain(text) or RED .. mod.Plain(problem) .. "|r")
    end

    Refresh = function()
        local rows = mod.ViewRows(show)
        local row
        for _, r in ipairs(rows) do if r.id == selected then row = r end end
        row = row or rows[1]
        selected = row and row.id
        list:Render(rows)
        empty:SetShown(#rows == 0)
        ShowMacro(row)
    end
    return Refresh
end
