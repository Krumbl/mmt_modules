-- Team Layout: the click casting section (the game's own Click Casting window).
--
-- Data: { list = { { b = button, m = modifiers, k = kind, v = value }, ... } }
-- Kinds: s spell ID, m macro name, I interaction (target, menu), P pet action.
-- The game takes only a whole list, so it replaces all bindings; only members
-- of the same class take it over, others would lose their own spells.

local _, mod = ...
local M = mod.M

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

    Snapshot = function(_, sameClass)
        if not sameClass then return nil end
        local data = Collect()
        return #data.list > 0 and data or nil
    end,

    -- a spell or macro this character doesn't have is left out
    Apply = function(data, sameClass)
        if not sameClass then return "click casting skipped (other class)" end
        local profile, missing = {}, {}
        for _, e in ipairs(data.list) do
            local id = e.v
            if e.k == "s" then id = mod.KnownSpell(e.v)
            elseif e.k == "m" then id = mod.MacroIndex(e.v) end
            if id then
                profile[#profile + 1] = { type = TYPE[e.k], actionID = id, button = e.b, modifiers = e.m }
            else
                missing[#missing + 1] = "click " .. (e.k == "s" and mod.SpellText(e.v) or "macro " .. e.v)
            end
        end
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
