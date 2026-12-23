-- Layouts: the click casting section (the game's own Click Casting window).
--
-- Data: { list = { { b = button, m = modifiers, k = kind, v = value }, ... } }
-- Kinds: s spell ID, m macro name, I interaction (target, menu), P pet action.
-- The game takes only a whole list, so it replaces all bindings; only members
-- of the same class take it over, others would lose their own spells.
--
-- A setup can hold click casting too (the editor's "Click casting" view):
-- s.clicks = true: it sets the member's click casting; the bindings sit in
-- s.slots under the numbers of mod.CLICK_ROWS, one per mouse button and
-- modifier, as actions: s / S spell, m macro, I interaction (1 target, 2 menu).
-- Its data has any = true: every member who gets the setup takes it, of any class.

local _, mod = ...
local MMT = MMT
local M = mod.M

mod.CLICK_BUTTONS = {
    { id = "LeftButton", short = "Left" }, { id = "RightButton", short = "Right" },
    { id = "MiddleButton", short = "Middle" }, { id = "Button4", short = "Btn 4" }, { id = "Button5", short = "Btn 5" },
}
-- mods: "" none, S Shift, C Ctrl, A Alt
mod.CLICK_ROWS = {
    { id = "click", mods = "", label = "Click" },
    { id = "clickS", mods = "S", label = "Shift" },
    { id = "clickC", mods = "C", label = "Ctrl" },
    { id = "clickA", mods = "A", label = "Alt" },
}
for i, row in ipairs(mod.CLICK_ROWS) do
    row.click = true
    row.first = 9000 + (i - 1) * 12 + 1
    row.last = row.first + #mod.CLICK_BUTTONS - 1
end

-- the slot of a mouse button and modifiers ("", "S", ...); nil: not in the grid
function mod.ClickSlot(button, mods)
    for _, row in ipairs(mod.CLICK_ROWS) do
        if row.mods == mods then
            for n, b in ipairs(mod.CLICK_BUTTONS) do
                if b.id == button then return row.first + n - 1 end
            end
        end
    end
end

-- the mouse button of a click slot, or nil
function mod.ClickButton(slot)
    for _, row in ipairs(mod.CLICK_ROWS) do
        if slot >= row.first and slot <= row.last then return mod.CLICK_BUTTONS[slot - row.first + 1], row end
    end
end

local API = C_ClickBindings
local TYPES = Enum and Enum.ClickBindingType
mod.clicksAvailable = API and API.GetProfileInfo and API.SetProfileByInfo and TYPES and true or false
if not mod.clicksAvailable then return end

local KIND, TYPE = {}, {}      -- [enum value] = letter, [letter] = enum value
for letter, name in pairs({ s = "Spell", m = "Macro", I = "Interaction", P = "PetAction" }) do
    if TYPES[name] then
        KIND[TYPES[name]] = letter
        TYPE[letter] = TYPES[name]
    end
end
TYPE.S = TYPE.s                -- a spell as the highest rank the member knows (setups)

-- The game packs Shift / Ctrl / Alt into one number and doesn't say how; its
-- own text for a number tells. "", "S", "SC", ...; nil: something else (Meta)
local function Canon(mods)
    if not mods or mods == 0 then return "" end
    local text = API.GetStringFromModifiers and MMT.Safe(API.GetStringFromModifiers, mods)
    if type(text) ~= "string" or text == "" then
        -- no text from the game: its numbers as seen (Shift 1 + 2, Ctrl 4 + 8, Alt 16 + 32)
        if mods >= 64 then return nil end
        local out = (mods % 4 > 0 and "S" or "") .. (math.floor(mods / 4) % 4 > 0 and "C" or "")
            .. (math.floor(mods / 16) % 4 > 0 and "A" or "")
        return out ~= "" and out or nil
    end
    text = text:upper()
    local out = (text:find("SHIFT") and "S" or "") .. (text:find("CTRL") and "C" or "") .. (text:find("ALT") and "A" or "")
    return out ~= "" and out or nil
end

-- [mods] = the game's number for one modifier. It has a bit for the left and
-- one for the right key and a binding needs both (Shift 3, Ctrl 12, Alt 48, as
-- the game's own window saves them; one bit alone shows but never fires).
-- Every bit the game names that modifier, else those numbers. Not taken from
-- this character's bindings: an older send of this module left one bit there.
local KNOWN = { S = 3, C = 12, A = 48 }
local function Masks()
    local masks = { [""] = 0 }
    local bits = {}
    for bit = 0, 15 do
        local m = 2 ^ bit
        local c = Canon(m)
        if c and #c == 1 then bits[c] = (bits[c] or 0) + m end
    end
    for c, known in pairs(KNOWN) do masks[c] = masks[c] or bits[c] or known end
    return masks
end

local function Collect()
    local list, skipped = {}, 0
    for _, b in ipairs(API.GetProfileInfo() or {}) do
        local kind, value = KIND[b.type], b.actionID
        -- a macro binding holds the macro's index: by name, indexes differ per account
        if kind == "m" then value = value and GetMacroInfo(value) end
        if kind and value and b.button then
            list[#list + 1] = { b = b.button, m = b.modifiers or 0, k = kind, v = value }
        elseif b.button then
            skipped = skipped + 1
        end
    end
    return { list = list }, skipped
end

-- the same bindings give the same text, in any order
local function Signature(profile)
    local lines = {}
    for _, b in ipairs(profile) do
        lines[#lines + 1] = ("%s,%s,%s,%s"):format(tostring(b.button), tostring(b.modifiers or 0),
            tostring(b.type), tostring(b.actionID))
    end
    table.sort(lines)
    return table.concat(lines, ";")
end

mod.AddSection{
    id = "clicks",
    title = "click casting",

    Export = function()
        if not M.db.clicks then return nil end
        local data, skipped = Collect()
        if #data.list == 0 then return nil, "no click casting on this character, not sent" end
        -- the count shows whether the game has a click that was just added
        local text = ("your click casting has %d bindings"):format(#data.list + skipped)
        if skipped > 0 then text = ("%s, %d of them can't be sent"):format(text, skipped) end
        return data, text
    end,

    Check = function(data)
        if type(data.list) ~= "table" or #data.list == 0 then return false end
        for _, e in ipairs(data.list) do
            if type(e) ~= "table" or not TYPE[e.k] or type(e.m) ~= "number" then return false end
            if type(e.b) ~= "string" and type(e.b) ~= "number" then return false end
            if type(e.v) ~= (e.k == "m" and "string" or "number") then return false end
        end
        return true
    end,

    Snapshot = function(data, sameClass)
        if not sameClass and not data.any then return nil end
        local old = Collect()
        return #old.list > 0 and old or nil
    end,

    -- a spell or macro this character doesn't have is left out
    Apply = function(data, sameClass)
        if not sameClass and not data.any then return "click casting skipped (other class)" end
        local profile, missing = {}, {}
        local actions, found = 0, 0      -- spells and macros: in the list, and here
        for _, e in ipairs(data.list) do
            local id = e.v
            if e.k == "s" then id = mod.KnownSpell(e.v)
            elseif e.k == "S" then id = mod.HighestRank(e.v)
            elseif e.k == "m" then id = mod.MacroIndex(e.v) end
            if e.k ~= "I" then actions = actions + 1 end
            if id then
                profile[#profile + 1] = { type = TYPE[e.k], actionID = id, button = e.b, modifiers = e.m }
                if e.k ~= "I" then found = found + 1 end
            else
                missing[#missing + 1] = "click " .. ((e.k == "s" or e.k == "S") and mod.SpellText(e.v) or "macro " .. e.v)
            end
        end
        -- a setup of another class: rather keep one's own than only target and menu
        if actions > 0 and found == 0 then profile = {} end
        if #profile == 0 then return "click casting left as it was", missing end
        local count = #missing == 0 and ("%d bindings"):format(#profile)
            or ("%d of %d bindings"):format(#profile, #data.list)
        if Signature(profile) == Signature(API.GetProfileInfo() or {}) then
            return ("click casting already the same (%s)"):format(count), missing
        end
        API.SetProfileByInfo(profile)
        return ("click casting set (%s)"):format(count), missing
    end,
}

---------------------------------------------------------------------------
-- Click casting in setups
---------------------------------------------------------------------------
local function Changed()
    MMT.RefreshConfig()
    if mod.RefreshEditor then mod.RefreshEditor() end
end

local function HasCells(s)
    for _, row in ipairs(mod.CLICK_ROWS) do
        for slot = row.first, row.last do
            if s.slots[slot] then return true end
        end
    end
    return false
end

-- on: the setup sets click casting. A new one starts with target and menu,
-- as the game's own: the whole list is replaced, so without them they'd be gone.
function mod.SetSetupClicks(on)
    local s = mod.CurrentSetup()
    if not s then return end
    s.clicks = on and true or nil
    if on and not HasCells(s) then
        s.slots[mod.ClickSlot("LeftButton", "")] = "I1"
        s.slots[mod.ClickSlot("RightButton", "")] = "I2"
    end
    Changed()
end

-- the click casting of the character you are on, into the setup
function mod.CopyMyClicks()
    local s = mod.CurrentSetup()
    if not s then return end
    local cells, skipped = {}, {}
    for _, b in ipairs(API.GetProfileInfo() or {}) do
        local kind, value = KIND[b.type], b.actionID
        if kind == "m" then value = value and GetMacroInfo(value) end
        local mods = Canon(b.modifiers)
        local slot = b.button and mods and mod.ClickSlot(b.button, mods)
        if slot and value and (kind == "s" or kind == "m" or kind == "I") then
            cells[slot] = kind .. value
        elseif b.button then
            local text = mods and mods ~= "" and (API.GetStringFromModifiers(b.modifiers) or "") or ""
            skipped[#skipped + 1] = text .. b.button
        end
    end
    for _, row in ipairs(mod.CLICK_ROWS) do
        for slot = row.first, row.last do s.slots[slot] = cells[slot] end
    end
    s.clicks = true
    if #skipped > 0 then
        MMT.Print("Layouts: these clicks can't go into a setup: %s.", table.concat(skipped, ", "))
    end
    Changed()
end

-- the setup's click casting as data of the clicks section; nil: it sets none
function mod.SetupClickData(name)
    local s = M.db.setups[name]
    if not (s and s.clicks) then return nil end
    local m, list, lost = Masks(), {}, 0
    for _, row in ipairs(mod.CLICK_ROWS) do
        for n, button in ipairs(mod.CLICK_BUTTONS) do
            local action = s.slots[row.first + n - 1]
            if action then
                local kind, v = action:sub(1, 1), action:sub(2)
                if m[row.mods] and TYPE[kind] and kind ~= "P" then
                    list[#list + 1] = { b = button.id, m = m[row.mods], k = kind, v = kind == "m" and v or tonumber(v) }
                else
                    lost = lost + 1
                end
            end
        end
    end
    if lost > 0 then
        MMT.Print("Layouts: %d clicks of the setup \"%s\" can't be sent.", lost, name)
    end
    return #list > 0 and { list = list, any = true } or nil
end
