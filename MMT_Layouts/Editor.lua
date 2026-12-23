-- Layouts: the window that builds setups (/mmtlayout edit).
--
-- The list holds this character's macros, or the spells of a team member
-- (Spells.lua). Click an entry to hold it, then click buttons to place it; or
-- drag it there.
-- "Show" > Click casting: the setup's click bindings, a row per modifier (Clicks.lua).
-- It only edits M.db.setups, never the character's own bars.

local _, mod = ...
local MMT = MMT
local M = mod.M
local UI = MMT.UI
local H = MMT.ConfigHelpers

local SIZE, GAP = 36, 4
local LIST_W, LABEL_W, LIST_ROW = 170, 110, 22
local PAD, TOP = 14, 104    -- TOP: the title and the two rows of controls
local A = UI.ACCENT

-- What the grid shows: the action bars, or Bar 1 with the forms of one class.
local VIEWS = { { value = "BARS", label = "Action bars" } }
for _, bar in ipairs(mod.SETUP_BARS) do
    if not bar.class then table.insert(VIEWS[1], bar) end
end
for _, forms in ipairs(mod.FORM_VIEWS) do
    local view = { value = forms.class, label = forms.label, mod.BARS[1] }
    for _, bar in ipairs(forms) do view[#view + 1] = bar end
    VIEWS[#VIEWS + 1] = view
end
-- click casting: a row per modifier, a button per mouse button (Clicks.lua)
if mod.clicksAvailable then
    local clicks = { value = "CLICKS", label = "Click casting", clicks = true }
    for _, row in ipairs(mod.CLICK_ROWS) do clicks[#clicks + 1] = row end
    VIEWS[#VIEWS + 1] = clicks
end
local view = VIEWS[1]
local GRID_H = #VIEWS[1] * (SIZE + GAP)   -- the tallest one
local LIST_TOP = TOP + 42       -- below the list's dropdown and its note
local LIST_ROWS = math.floor((TOP + GRID_H - LIST_TOP) / LIST_ROW)

local window                -- built when first opened
local held                  -- the action a click places

-- what the player drags, as an action; nil: can't be stored
local function CursorAction()
    local kind, a, _, spellID = GetCursorInfo()
    if kind == "macro" and a then
        local name = GetMacroInfo(a)
        return name and name ~= "" and "m" .. name or nil
    elseif kind == "spell" and spellID then return "s" .. spellID
    elseif kind == "item" and a then return "i" .. a
    elseif kind == "mount" and a then return "M" .. a
    elseif kind == "battlepet" and a then return "p" .. a
    elseif kind == "equipmentset" and a then return "e" .. a end
end

local function Hold(action)
    held = action
    mod.RefreshEditor()
end

local function Put(slot, action)
    local s = mod.CurrentSetup()
    if not s then return end
    if action and mod.ClickButton(slot) and not action:match("^[sSmI]") then
        MMT.Print("Layouts: only spells, macros, Target and Open menu go on a click.")
        return
    end
    if action and not mod.ClickButton(slot) and action:sub(1, 1) == "I" then
        MMT.Print("Layouts: Target and Open menu only go on a click (Show > Click casting).")
        return
    end
    s.slots[slot] = action
    mod.RefreshEditor()
end

-- true when something was on the cursor
local function Drop(slot)
    if not GetCursorInfo() then return false end
    local action = CursorAction()
    if not action then MMT.Print("Layouts: that can't go into a setup.") return true end
    ClearCursor()
    Put(slot, action)
    return true
end

-- this character's macros: account and own, each name once
local function MacroNames()
    local seen, names = {}, {}
    local function Add(from, to)
        for i = from, to do
            local name = GetMacroInfo(i)
            if name and MMT.Trim(name) ~= "" and not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
        end
    end
    local account, own = GetNumMacros()
    local first = (MAX_ACCOUNT_MACROS or 120) + 1
    Add(1, account or 0)
    Add(first, first + (own or 0) - 1)
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

-- what the list shows: "MACROS", or a team key for its spells
local source = "MACROS"

local CLASS_NAMES = LOCALIZED_CLASS_NAMES_MALE or {}
local function Sources()
    local items = { { value = "MACROS", text = "My macros" } }
    for _, key in ipairs(MMT.SortedMembers()) do
        local member = MMT.db and MMT.db.team and MMT.db.team[key]
        local class = member and member.class
        items[#items + 1] = { value = key, text = class
            and ("%s (%s)"):format(MMT.ShownName(key), CLASS_NAMES[class] or class) or MMT.ShownName(key) }
    end
    return items
end

-- { { action, name }, ... }
local function Entries()
    local entries = {}
    if view.clicks then
        entries[1] = { "I1", "Target" }
        entries[2] = { "I2", "Open menu" }
    end
    if source == "MACROS" then
        for _, name in ipairs(MacroNames()) do entries[#entries + 1] = { "m" .. name, name } end
    else
        -- as the highest rank, so it keeps up as the character levels
        for _, s in ipairs(mod.SpellsOf(source) or {}) do entries[#entries + 1] = { "S" .. s[1], s[2] } end
    end
    return entries
end

-- dragging from the list: an icon at the mouse. Not the game's cursor, which
-- only takes this character's own spells and nothing in combat.
local ghost, dragged
local function StartDrag(action)
    held, dragged = nil, action
    if not ghost then
        ghost = CreateFrame("Frame", nil, UIParent)
        ghost:SetFrameStrata("TOOLTIP")
        ghost:SetSize(SIZE, SIZE)
        ghost.icon = ghost:CreateTexture(nil, "OVERLAY")
        ghost.icon:SetAllPoints()
        ghost:SetScript("OnUpdate", function(self)
            local x, y = GetCursorPosition()
            local scale = self:GetEffectiveScale()
            self:ClearAllPoints()
            self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
        end)
    end
    ghost.icon:SetTexture(mod.ActionIcon(action))
    ghost:Show()
    mod.RefreshEditor()
end

-- the spell ID of a spell action, and whether its rank is pinned ("s"); nil: no spell
local function SpellOf(action)
    local kind, v = action and action:sub(1, 1), action and tonumber(action:sub(2))
    if v and (kind == "s" or kind == "S") then return v, kind == "s" end
end

-- The game only knows a spell's rank text once its data is loaded, which for
-- spells of another class often isn't so yet: asked for on hover, and the open
-- menu fills in as it arrives (SPELL_DATA_LOAD_RESULT below).
local RequestLoad = C_Spell and C_Spell.RequestLoadSpellData
local function LoadRanks(id)
    if not RequestLoad then return end
    for _, r in ipairs(mod.RanksOf(id)) do
        if not mod.RankText(r) then pcall(RequestLoad, r) end
    end
end

local function RankItems(id)
    local items = { { value = "HIGHEST", text = "Highest rank" } }
    for _, r in ipairs(mod.RanksOf(id)) do
        items[#items + 1] = { value = "s" .. r, text = mod.RankText(r) or ("Spell " .. r) }
    end
    return items
end

local rankMenu       -- { b, id } of the open rank menu
-- the rank choice of a spell on a button: highest, or one rank
local function PickRank(b)
    local s = mod.CurrentSetup()
    local action = s and s.slots[b.slot]
    local id, pinned = SpellOf(action)
    if not id then return end
    LoadRanks(id)
    rankMenu = { b = b, id = id }
    UI.OpenList(b.rank, RankItems(id), pinned and action or "HIGHEST", function(value)
        Put(b.slot, value == "HIGHEST" and "S" .. id or value)
    end)
end

M:On("SPELL_DATA_LOAD_RESULT", function()
    local list = _G.MMTDropdownList        -- MMT's one popup list
    if rankMenu and list and list:IsShown() and list.owner == rankMenu.b.rank then
        list.items = RankItems(rankMenu.id)
        list:Render()
    end
    if window and window:IsShown() then
        for _, b in ipairs(window.slots) do b:ShowRank(b:IsMouseOver()) end
    end
end)

-- b.slot: the slot it shows, set by the view
local function MakeSlot(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIZE, SIZE)
    UI.Fill(b, 0.12, 0.12, 0.12, 1)
    UI.Border(b, 0.30, 0.30, 0.30, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.name = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.name:SetPoint("BOTTOMLEFT", 1, 2)
    b.name:SetPoint("BOTTOMRIGHT", -1, 2)
    b.name:SetWordWrap(false)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)

    -- the rank in the top right corner: "R3" when pinned, "max" while the mouse
    -- is on a spell that goes as the highest rank. Click: choose.
    local rank = CreateFrame("Button", nil, b)
    rank:SetSize(20, 13)
    rank:SetPoint("TOPRIGHT", 0, 0)
    rank:SetFrameLevel(b:GetFrameLevel() + 3)
    UI.Fill(rank, 0, 0, 0, 0.7)
    rank.text = rank:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    rank.text:SetPoint("CENTER", 0, 0)
    rank:SetScript("OnClick", function() PickRank(b) end)
    rank:SetScript("OnReceiveDrag", function() Drop(b.slot) end)
    rank:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Rank")
        GameTooltip:AddLine("Click to choose: the highest rank the member knows (keeps up as it levels), or one rank.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    rank:SetScript("OnLeave", function()
        GameTooltip:Hide()
        b:ShowRank(b:IsMouseOver())
    end)
    rank:Hide()
    b.rank = rank

    -- hover: the mouse is on the button (shows "max")
    function b:ShowRank(hover)
        local s = mod.CurrentSetup()
        local id, pinned = SpellOf(s and s.slots[self.slot])
        local text
        if id and pinned then
            local n = mod.RankNumber(id)
            text = n and ("R" .. n) or nil
        elseif id and (hover or rank:IsMouseOver()) then
            text = "max"
        end
        rank.text:SetText(text or "")
        rank.text:SetTextColor(pinned and 1 or 0.7, pinned and 0.82 or 0.7, pinned and 0 or 0.7)
        rank:SetWidth(math.max(16, (rank.text:GetStringWidth() or 0) + 6))
        rank:SetShown(text ~= nil)
    end

    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then Put(b.slot, nil) return end
        if Drop(b.slot) then return end
        local s = mod.CurrentSetup()
        if held then Put(b.slot, held)
        elseif s and s.slots[b.slot] then Hold(s.slots[b.slot]) end
    end)
    b:SetScript("OnReceiveDrag", function() Drop(b.slot) end)
    b:SetScript("OnEnter", function(self)
        local s = mod.CurrentSetup()
        local action = s and s.slots[b.slot]
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local button, row = mod.ClickButton(b.slot)
        if button then
            GameTooltip:SetText((row.mods == "" and "%s click" or "%s + %s click"):format(
                row.mods == "" and button.short or row.label, button.short))
            GameTooltip:AddLine(action and mod.ActionText(action) or "Empty", 1, 1, 1)
        else
            GameTooltip:SetText(action and mod.ActionText(action) or "Empty")
        end
        local id, pinned = SpellOf(action)
        if id then
            GameTooltip:AddLine(pinned and "This rank; the member's own if it doesn't know it."
                or "The highest rank the member knows.", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:AddLine(action and "Left-click: hold a copy, or place what you hold. Right-click: empty it."
            .. (id and " Click the rank in the corner to choose another." or "")
            or "Click a macro or spell in the list, then here; or drag it here. Your own spells and items can be dragged in from the game's windows too.", 1, 1, 1, true)
        GameTooltip:Show()
        if id then LoadRanks(id) end
        self:ShowRank(true)
    end)
    b:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
        self:ShowRank(false)
    end)

    function b:Update(s)
        local action = s and s.slots[b.slot]
        self.icon:SetTexture(action and mod.ActionIcon(action) or nil)
        local button = mod.ClickButton(b.slot)
        if button and not action then
            self.name:SetText(button.short)      -- which mouse button, on an empty one
            self.name:SetTextColor(0.5, 0.5, 0.5)
        else
            self.name:SetText(action and action:sub(1, 1) == "m" and mod.MacroLabel(action:sub(2)) or "")
            self.name:SetTextColor(1, 1, 1)
        end
        self:ShowRank(self:IsMouseOver())
    end
    return b
end

local function StopDrag()
    local action = dragged
    dragged = nil
    if ghost then ghost:Hide() end
    if not action or not window then return end
    for _, row in ipairs(window.rows) do
        for _, b in ipairs(row.buttons) do
            if row.bar and b:IsShown() and b:IsMouseOver() then Put(b.slot, action) return end
        end
    end
end

-- which setup, and new / copy / rename / delete
local function BuildControls(w)
    local pick = UI.Dropdown(w, 250, "Setup", function()
        local items = {}
        for _, name in ipairs(mod.SetupNames()) do items[#items + 1] = { value = name, text = name } end
        return items
    end, function() return (select(2, mod.CurrentSetup())) end, mod.SelectSetup)
    pick:SetPoint("TOPLEFT", PAD, -40)
    local delete = H.ConfirmButton(w, 90, "Delete", mod.DeleteSetup)
    delete:SetPoint("LEFT", pick, "RIGHT", 8, 0)
    local mine = H.ConfirmButton(w, 120, "Copy my bars", mod.CopyMyBars)
    mine:SetPoint("LEFT", delete, "RIGHT", 8, 0)
    UI.Tooltip(mine, "Copy my bars", "Fills the bars ticked below with the buttons of the character you are on. Bars that are not ticked stay as they are in the setup.")
    w.copyBars = mine
    if mod.clicksAvailable then
        local clicks = H.ConfirmButton(w, 120, "Copy my clicks", mod.CopyMyClicks)
        clicks:SetPoint("LEFT", delete, "RIGHT", 8, 0)
        UI.Tooltip(clicks, "Copy my clicks", "Replaces the setup's click casting with the bindings of the character you are on (the game's Click Casting window), and ticks it.")
        w.copyClicks = clicks
    end

    local show = UI.Dropdown(w, 210, "Show", function()
        local items = {}
        local s = mod.CurrentSetup()
        for _, v in ipairs(VIEWS) do
            local n = 0        -- ticked bars in there; Bar 1 counts only for the action bars
            for _, bar in ipairs(v) do
                if s and s.bars[bar.id] and (bar.class or v == VIEWS[1]) then n = n + 1 end
            end
            local text = n > 0 and ("%s (%d)"):format(v.label, n) or v.label
            if v.clicks and s and s.clicks then text = v.label .. " (on)" end
            items[#items + 1] = { value = v.value, text = text }
        end
        return items
    end, function() return view.value end, function(value)
        for _, v in ipairs(VIEWS) do
            if v.value == value then view = v end
        end
        mod.RefreshEditor()
    end)
    show:SetPoint("LEFT", mine, "RIGHT", 8, 0)

    local box
    local function Named(fn)
        return function()
            if fn(box:GetText()) then box:SetText("") box:ClearFocus() end
        end
    end
    local New = Named(function(text) return mod.NewSetup(text) end)
    box = UI.EditBox(w, 250, "Name, e.g. Healer", New)
    box:SetPoint("TOPLEFT", PAD, -66)
    local new = UI.Button(w, 90, "New", New)
    new:SetPoint("LEFT", box, "RIGHT", 8, 0)
    local copy = UI.Button(w, 120, "New as a copy", Named(function(text) return mod.NewSetup(text, true) end))
    copy:SetPoint("LEFT", new, "RIGHT", 8, 0)
    local rename = UI.Button(w, 90, "Rename", Named(mod.RenameSetup))
    rename:SetPoint("LEFT", copy, "RIGHT", 8, 0)
end

local function BuildList(w)
    local pick = UI.Dropdown(w, LIST_W, "", Sources, function() return source end, function(value)
        source = value
        held = nil
        if value ~= "MACROS" then mod.AskSpells(value) end
        mod.RefreshEditor()
    end)
    pick:SetPoint("TOPLEFT", PAD, -TOP)
    UI.Tooltip(pick, "What the list shows", "Your macros, or the spells of a team member. Its client is asked for them; they are kept for when it is offline.")
    w.note = UI.Label(w, "")
    w.note:SetPoint("TOPLEFT", PAD, -TOP - 25)
    w.note:SetWidth(LIST_W)
    w.note:SetJustifyH("LEFT")
    w.note:SetWordWrap(false)
    w.note:SetTextColor(0.6, 0.64, 0.68)
    w.list = H.List(w, LIST_W, LIST_ROWS, LIST_ROW, function(l, i)
        local row = CreateFrame("Button", nil, l)
        H.RowBackground(row, i)
        row.on = row:CreateTexture(nil, "BORDER")
        row.on:SetAllPoints()
        row.on:SetColorTexture(A[1], A[2], A[3], 0.30)
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.08)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(LIST_ROW - 4, LIST_ROW - 4)
        row.icon:SetPoint("LEFT", 3, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.label = UI.Label(row, "")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.label:SetPoint("RIGHT", -4, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            if held == self.action then Hold(nil) else Hold(self.action) end
        end)
        row:RegisterForDrag("LeftButton")
        row:SetScript("OnDragStart", function(self) StartDrag(self.action) end)
        row:SetScript("OnDragStop", StopDrag)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            local spell = self.action:match("^S(%d+)$")
            if spell then
                GameTooltip:SetSpellByID(tonumber(spell))
                GameTooltip:AddLine("Goes as the highest rank the character knows.", 1, 1, 1, true)
            else
                GameTooltip:SetText(self.name)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return row
    end, function(row, entry)
        row.action, row.name = entry[1], entry[2]
        row.icon:SetTexture(mod.ActionIcon(row.action))
        row.label:SetText(row.action:sub(1, 1) == "m" and mod.MacroLabel(row.name) or row.name)
        row.on:SetShown(held == row.action)
    end)
    w.list:SetPoint("TOPLEFT", PAD, -LIST_TOP)
end

local function BuildBars(w, x)
    w.slots, w.rows = {}, {}
    for i = 1, #VIEWS[1] do
        local y = -TOP - (i - 1) * (SIZE + GAP)
        local row = CreateFrame("Frame", nil, w)
        row:SetPoint("TOPLEFT", x + LABEL_W, y)
        row:SetSize(12 * (SIZE + GAP), SIZE)
        w.rows[i] = row
        row.check = UI.Check(w, LABEL_W - 6, "",
            function()
                local s = mod.CurrentSetup()
                return s and row.bar and s.bars[row.bar.id]
            end,
            function(v)
                local s = mod.CurrentSetup()
                if s then s.bars[row.bar.id] = v or nil end
                mod.RefreshEditor()
            end)
        UI.Tooltip(row.check, "In this setup", "Ticked: the setup sets this bar. Not ticked: the characters keep theirs. A form or stance is only set on characters of its class.")
        row.check:SetPoint("TOPLEFT", x, y - 9)
        -- in the click casting view: the modifier, no tick (the whole list goes)
        row.text = UI.Label(w, "")
        row.text:SetPoint("TOPLEFT", x + 4, y - 12)
        row.buttons = {}
        for n = 1, 12 do
            local b = MakeSlot(row)
            b:SetPoint("LEFT", (n - 1) * (SIZE + GAP), 0)
            row.buttons[n] = b
            w.slots[#w.slots + 1] = b
        end
    end
end

-- the rows take the bars of the chosen view
local function ShowView(w)
    for i, row in ipairs(w.rows) do
        local bar = view[i]
        row.bar = bar
        row:SetShown(bar ~= nil)
        row.check:SetShown(bar ~= nil and not bar.click)
        row.text:SetShown(bar ~= nil and bar.click == true)
        if bar then
            local label = bar.click and bar.label or bar.class and bar.label
                or bar.id == "paged" and "Bar 1, page 2" or "Bar " .. bar.id
            row.check.label:SetText(label)
            row.text:SetText(label)
            local count = bar.last - bar.first + 1
            for n, b in ipairs(row.buttons) do
                b.slot = bar.first + n - 1
                b:SetShown(n <= count)
            end
        end
    end
    w.copyBars:SetShown(not view.clicks)
    if w.copyClicks then w.copyClicks:SetShown(view.clicks == true) end
    w.formsCheck:SetShown(not view.clicks)
    w.clearCheck:SetShown(not view.clicks)
    if w.clicksCheck then w.clicksCheck:SetShown(view.clicks == true) end
end

local function Build()
    local w = CreateFrame("Frame", "MMTLayoutsEditor", UIParent)
    w.widgets = {}          -- MMT's checks and dropdowns add themselves here
    w:SetSize(PAD * 2 + LIST_W + 16 + LABEL_W + 12 * (SIZE + GAP), TOP + GRID_H + 70)
    w:SetPoint("CENTER")
    w:SetFrameStrata("DIALOG")
    w:SetToplevel(true)
    w:SetClampedToScreen(true)
    w:SetMovable(true)
    w:EnableMouse(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    w:SetScript("OnHide", function()
        held, dragged = nil, nil
        if ghost then ghost:Hide() end
    end)
    w:Hide()
    UI.CloseOnEscape(w)
    UI.Fill(w, 0.05, 0.05, 0.06, 0.96)
    UI.Border(w, A[1], A[2], A[3], 0.5)

    local title = UI.Label(w, "Layouts: setups", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAD, -12)
    local close = UI.TextButton(w, "x", function() w:Hide() end, 20)
    close:SetPoint("TOPRIGHT", -8, -8)

    local x = PAD + LIST_W + 16
    BuildControls(w)
    BuildList(w)
    BuildBars(w, x)

    local below = -TOP - GRID_H - 6
    local forms = UI.Check(w, 290, "Use Bar 1 in stances and forms too",
        function()
            local s = mod.CurrentSetup()
            return s and s.forms
        end,
        function(v)
            local s = mod.CurrentSetup()
            if s then s.forms = v and true or false end
        end,
        "In a stance, form or stealth the game shows other buttons instead of Bar 1. Ticked: a warrior, druid, rogue or priest gets Bar 1's buttons there too, except in a form that is ticked with buttons of its own (\"Show\" at the top). It replaces what they have on those bars.")
    forms:SetPoint("TOPLEFT", x, below)
    local clear = UI.Check(w, 240, "Also clear empty slots",
        function() return M.db.clearEmpty end,
        function(v) M.db.clearEmpty = v and true or false end,
        "An empty button on a ticked bar is emptied on the characters. Off: they keep what they have there. One setting for everything that is sent.")
    clear:SetPoint("TOPLEFT", x + 300, below)
    w.formsCheck, w.clearCheck = forms, clear
    if mod.clicksAvailable then
        local clicks = UI.Check(w, 400, "Set click casting with this setup",
            function()
                local s = mod.CurrentSetup()
                return s and s.clicks
            end,
            function(v) mod.SetSetupClicks(v) end,
            "Ticked: the bindings above replace the whole click casting of everyone who gets this setup, of any class; a spell or macro they don't have is left out, and if they have none of them they keep their own. Not ticked: they keep theirs (or take yours if they are your class and \"Click casting\" is on in the settings).")
        clicks:SetPoint("TOPLEFT", x, below)
        w.clicksCheck = clicks
    end

    w.hint = UI.Label(w, "")
    w.hint:SetPoint("BOTTOMLEFT", PAD, 14)
    w.hint:SetPoint("BOTTOMRIGHT", -PAD, 14)
    w.hint:SetJustifyH("LEFT")
    return w
end

function mod.RefreshEditor()
    local w = window
    if not w or not w:IsShown() then return end
    local s = mod.CurrentSetup()
    ShowView(w)
    for _, widget in ipairs(w.widgets) do widget.Refresh() end
    w.list:Render(Entries())
    w.note:SetText(source ~= "MACROS" and mod.spellNotes[source] or "")
    for _, row in ipairs(w.rows) do
        if row.bar then
            for _, b in ipairs(row.buttons) do b:Update(s) end
            local on = s and (row.bar.click and s.clicks or not row.bar.click and s.bars[row.bar.id])
            row:SetAlpha(on and 1 or 0.3)
        end
    end
    if not s then
        w.hint:SetText("Type a name and press New.")
    elseif view.clicks and not held then
        w.hint:SetText("Drag a spell, a macro, Target or Open menu onto a click. The whole list replaces the member's click casting, so keep Target and Open menu on it.")
    elseif held then
        w.hint:SetText(("Holding %s: click the buttons it goes on. Click it in the list to let go."):format(mod.ActionText(held)))
    else
        w.hint:SetText("Drag a macro or spell to a button, or click it and then the buttons it goes on. Right-click empties a button. Changes are kept at once; Send now gives them to the team.")
    end
end

function mod.ToggleEditor()
    window = window or Build()
    if window:IsShown() then window:Hide() return end
    window:SetScale(MMT.ConfigScale and MMT.ConfigScale() or 1)
    window:Show()
    window:Raise()
    mod.RefreshSpells()
    mod.RefreshEditor()
end

function mod.HideEditor()
    if window then window:Hide() end
end

M:On("UPDATE_MACROS", function() mod.RefreshEditor() end)
