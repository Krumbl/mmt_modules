-- MMT Macros: the viewer on the settings page. A list of macros (this
-- character's, one class's or all in the files) and the chosen one in full:
-- its text with the variables, to edit (Edits.lua), and with the names filled in.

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
            rows[#rows + 1] = { id = r.name, entry = e, name = r.name, body = r.body, account = r.account, set = r.set,
                icon = r.icon, class = e and e.class, spec = e and e.spec, zone = e and e.zone, placeholder = not e, used = true }
        end
        return rows
    end
    local used = {}
    for _, r in ipairs(chosen) do if r.entry then used[r.entry] = true end end
    for _, set in ipairs(mod.sets) do
        for _, e in ipairs(set.entries) do
            if show == "ALL" or not e.class or e.class == show then
                rows[#rows + 1] = { id = e.id, entry = e, name = e.name, body = mod.Body(e), account = e.account, set = set.name,
                    icon = e.icon, class = e.class, spec = e.spec, zone = e.zone, used = used[e] or false }
            end
        end
    end
    return rows
end

-- whose text it is, if it was edited in the game
local EDIT_STATES = {
    edited = "Edited here, not the file's text.",
    kept = "Edited here. The file's text has changed since.",
    replaced = "The file's text: it has changed since your edit.",
}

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
    local drafts = {}   -- [entry id] = text in the box that isn't saved yet
    local Refresh, OpenForm, CloseForm

    -- left: the list ----------------------------------------------------------
    local lt, L = H.Tile(panel, 0, 0, W, height, "Macros", "Interface\\Icons\\INV_Misc_Book_09")
    local showBox = L:Cycle("Show", mod.ViewChoices, function() return show end, function(v)
        show, selected = v, nil
        Refresh()
    end)
    L:Space(8)   -- room for the list's scroll arrow
    local rowCount = math.floor((height + L.y - 18 - 30) / ROW_H)   -- 30: the New button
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
        b:SetScript("OnClick", function(self) selected = self.row.id CloseForm() Refresh() end)
        return b
    end, function(b, row)
        b.row = row
        local mark = row.entry and (drafts[row.entry.id] or select(2, mod.Body(row.entry))) and " *" or ""   -- edited
        b.label:SetText((row.used and "" or GREY) .. mod.Plain(MMT.MacroLabel(row.name)) .. mark .. (row.used and "" or "|r"))
        b.icon:SetTexture(mod.ViewIcon(row))
        b.icon:SetDesaturated(not row.used)   -- grey like its name
        b.whom:SetText(ForWhom(row))
        b.sel:SetShown(row.id == selected)
    end)
    L:Add(list, rowCount * ROW_H)
    local new = UI.Button(lt, 120, "New", function() OpenForm() end)
    new:SetPoint("BOTTOMLEFT", 8, 8)
    UI.Tooltip(new, "New macro", "Makes a macro here in the game, without the file. Sync to team sends it to the other characters.")
    local empty = UI.Label(lt, "No macros yet: make one with New, or see the Settings tab.")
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
    local textHead = Text(status, 12, 1, 0.82, 0)
    local area = UI.TextArea(rt, IN_W, 150)
    area:SetPoint("TOPLEFT", textHead, "BOTTOMLEFT", 0, -4)
    local box = area.edit
    local BUTTON_W = math.floor((IN_W - 16) / 3)
    local save = UI.Button(rt, BUTTON_W, "Save", function() end)
    save:SetPoint("TOPLEFT", area, "BOTTOMLEFT", 0, -6)
    local undo = UI.Button(rt, BUTTON_W, "Discard changes", function() end)
    undo:SetPoint("LEFT", save, "RIGHT", 8, 0)
    local swap = UI.Button(rt, BUTTON_W, "", function() end)
    swap:SetPoint("LEFT", undo, "RIGHT", 8, 0)
    local hereHead = Text(save, 12, 1, 0.82, 0)
    local hereText = Text(hereHead, 4)
    local drag = UI.Button(rt, BUTTON_W, "Drag to bar", function() end)
    drag:SetPoint("BOTTOMLEFT", 8, 8)
    local version = UI.Button(rt, BUTTON_W, "Add version", function() end)
    version:SetPoint("LEFT", drag, "RIGHT", 8, 0)
    UI.Tooltip(version, "Add version", "Makes another macro with this name and text, for another class, spec or zone. Each character gets the best match.")
    local change = UI.Button(rt, BUTTON_W, "Change...", function() end)
    change:SetPoint("LEFT", version, "RIGHT", 8, 0)
    UI.Tooltip(change, "Change...", "Changes the name, class, spec and zone. Only for macros made in the game; the others are changed in the file.")
    drag:RegisterForDrag("LeftButton")
    local current
    local function Pickup() if current then mod.Pickup(current) end end
    drag:SetScript("OnClick", Pickup)
    drag:SetScript("OnDragStart", Pickup)
    UI.Tooltip(drag, "Drag to bar", "Puts the macro on the cursor: drop it on an action bar. Dragging it out of the list works too.")

    -- "|" is doubled in edit boxes too
    local function BoxText() return (box:GetText():gsub("||", "|")) end

    -- everything that depends on the text in the box
    local function ShowText()
        local row = current
        local draft = row.entry and drafts[row.entry.id]
        local own = row.entry and row.entry.own
        local state
        if row.entry then state = select(2, mod.Body(row.entry)) end
        textHead:SetText(draft and "Text (changed, not saved)" or "Text")
        status:SetText(mod.ViewStatus(row) .. (state and "\n" .. GREY .. EDIT_STATES[state] .. "|r" or ""))
        UI.SetActive(save, draft ~= nil)
        UI.SetActive(undo, draft ~= nil)
        swap:SetShown((own or state) and true or false)
        swap.label:SetText(own and "Delete" or state == "replaced" and "Use my edit" or "Use the file's")
        local text, problem = mod.Fill(draft and mod.CleanBody(draft) or row.body)
        hereHead:SetText(text and ("With the names, on this character (%d of %d)"):format(#text, mod.MAX_BODY)
            or "With the names, on this character")
        hereText:SetText(text and mod.Plain(text) or RED .. mod.Plain(problem) .. "|r")
    end

    box:SetScript("OnTextChanged", function(_, user)
        if not (user and current and current.entry) then return end
        local text = BoxText()
        drafts[current.entry.id] = text ~= current.body and text or nil
        ShowText()
    end)

    -- after a change to the edits: the macros are written right away, or after combat
    local function Changed(e)
        drafts[e.id] = nil
        box:ClearFocus()
        mod.Write()
        Refresh()
    end
    save:SetScript("OnClick", function()
        local e = current and current.entry
        if not (e and drafts[e.id]) then return end
        mod.SaveEdit(e, drafts[e.id])
        Changed(e)
    end)
    undo:SetScript("OnClick", function()
        local e = current and current.entry
        if not (e and drafts[e.id]) then return end
        drafts[e.id] = nil
        box:ClearFocus()
        Refresh()
    end)
    swap:SetScript("OnClick", function()
        local e = current and current.entry
        if not e then return end
        if e.own then
            UI.Confirm(("Delete %s (%s)? The macro already made in the game's macro window stays there until you delete it there too."):format(
                mod.Plain(e.name), ForWhom(e)), "Delete", function()
                mod.DeleteOwn(e)
                Changed(e)
            end)
            return
        end
        local _, state = mod.Body(e)
        if state == "replaced" then
            mod.RestoreEdit(e)
            Changed(e)
        elseif state then
            UI.Confirm(("Use the file's text for %s? Your edit is deleted."):format(mod.Plain(e.name)), "Use the file's", function()
                mod.DropEdit(e)
                Changed(e)
            end)
        end
    end)

    local function ShowMacro(row)
        current = row
        for _, w in ipairs({ title, status, textHead, hereHead, hereText }) do w:SetShown(row ~= nil) end
        local editable = row ~= nil and row.entry ~= nil
        for _, w in ipairs({ area, save, undo, swap }) do w:SetShown(editable) end
        drag:SetShown(row ~= nil and row.used)
        version:SetShown(row ~= nil and not row.account)   -- made in game: character tab only
        change:SetShown(editable and row.entry.own ~= nil)
        if not row then return end
        title:SetText(("%s  %s%s, from \"%s\"%s|r"):format(mod.Plain(row.name), ForWhom(row), GREY,
            mod.Plain(row.set), row.account and ", General tab" or ""))
        ShowText()
        if not editable then
            box:ClearFocus()
            textHead:SetText(GREY .. "An empty macro, so the bars match on the whole team.|r")
            return
        end
        -- only when it differs: setting it moves the cursor
        local text = drafts[row.entry.id] or row.body
        if BoxText() ~= text then box:SetText(mod.Plain(text)) end
    end

    -- New: a form in place of the text; the text is written in the editor after it
    local ft, F = H.Tile(panel, X2, 0, W, height, "New macro", "Interface\\Icons\\INV_Misc_Note_01")
    ft:Hide()
    local class, spec, zone = "", "", ""   -- "": any
    local changing, body, icon             -- the entry to change, or what a new one starts with
    F:Note("Name (up to 12 characters)")
    local nameBox = UI.EditBox(ft, IN_W, "e.g. Heal")
    nameBox:SetMaxLetters(mod.MAX_NAME - #mod.PREFIX)
    F:Add(nameBox, UI.ROW + 8)
    local specBox
    local classBox = F:Cycle("Class", function()
        local list = { { value = "", text = "All classes" } }
        for c in pairs(mod.SPECS) do list[#list + 1] = { value = c, text = ClassName(c) } end
        table.sort(list, function(a, b)
            if a.value == "" or b.value == "" then return a.value == "" and b.value ~= "" end
            return a.text < b.text
        end)
        return list
    end, function() return class end, function(v)
        class, spec = v, ""
        specBox.Refresh()
    end)
    specBox = F:Cycle("Spec", function()
        local list = { { value = "", text = "Any spec" } }
        for _, s in ipairs(mod.SPECS[class] or {}) do list[#list + 1] = { value = s, text = s } end
        return list
    end, function() return spec end, function(v) spec = v end)
    local zoneBox = F:Cycle("Zone", function()
        return { { value = "", text = "Anywhere" }, { value = "dungeon", text = ZONES.dungeon }, { value = "world", text = ZONES.world } }
    end, function() return zone end, function(v) zone = v end)
    F:Space(8)
    F:Note("For another text per class, spec or zone, make more macros with the same name: each character gets the best match. Characters without a match get an empty macro with that name.")
    local problem = UI.Label(ft, "")
    problem:SetPoint("BOTTOMLEFT", 8, 38)
    problem:SetWidth(IN_W)
    problem:SetJustifyH("LEFT")

    CloseForm = function()
        nameBox:ClearFocus()
        ft:Hide()
        rt:Show()
    end
    local function Create()
        local id, why = mod.SaveOwn({ name = nameBox:GetText(), class = class ~= "" and class or nil,
            spec = spec ~= "" and spec or nil, zone = zone ~= "" and zone or nil, body = body, icon = icon }, changing)
        if not id then problem:SetText(RED .. mod.Plain(why) .. "|r") return end
        if changing and changing.id ~= id then   -- unsaved text moves along
            drafts[id], drafts[changing.id] = drafts[changing.id], nil
        end
        -- show it: in this character's list if it uses it, else among all
        show, selected = "ALL", id
        for _, r in ipairs(mod.Choose()) do
            if r.entry and r.entry.id == id then show, selected = "HERE", r.name end
        end
        showBox.Refresh()
        CloseForm()
        mod.Write()
        Refresh()
        box:SetFocus()
    end
    nameBox:SetScript("OnEnterPressed", Create)
    local create = UI.Button(ft, 120, "Create", Create)
    create:SetPoint("BOTTOMLEFT", 8, 8)
    local cancel = UI.Button(ft, 120, "Cancel", CloseForm)
    cancel:SetPoint("LEFT", create, "RIGHT", 8, 0)

    -- from: the row to start with (nil: an empty form); entry: the one to change (nil: a new one)
    OpenForm = function(from, entry)
        changing, body, icon = entry, nil, nil
        class, spec, zone = select(2, UnitClass("player")), "", ""
        if from then
            if from.entry then
                class, spec, zone = from.class or "", from.spec or "", from.zone or ""
                body, icon = drafts[from.entry.id] or from.body, from.icon
            end
            nameBox:SetText(mod.Plain(from.name:sub(#mod.PREFIX + 1)))
        else
            nameBox:SetText("")
        end
        ft.title:SetText(entry and "Change macro" or from and "Add version" or "New macro")
        create.label:SetText(entry and "Save" or "Create")
        problem:SetText("")
        for _, b in ipairs({ classBox, specBox, zoneBox }) do b.Refresh() end
        rt:Hide()
        ft:Show()
        nameBox:SetFocus()
    end

    version:SetScript("OnClick", function() if current then OpenForm(current) end end)
    change:SetScript("OnClick", function()
        if current and current.entry and current.entry.own then OpenForm(current, current.entry) end
    end)

    Refresh = function()
        local rows = mod.ViewRows(show)
        local row
        for _, r in ipairs(rows) do if not row and r.id == selected then row = r end end
        row = row or rows[1]
        selected = row and row.id
        list:Render(rows)
        empty:SetShown(#rows == 0)
        ShowMacro(row)
    end
    return Refresh
end
