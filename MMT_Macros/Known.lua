-- MMT Macros: spells this character doesn't know yet are left out of its macros.
--
-- A low-level character can get a macro made for a higher one: a /castsequence
-- would wait on a spell it can't cast and never go on. So /cast and
-- /castsequence lose the spells that aren't in the spellbook, and a
-- #showtooltip naming one becomes a bare #showtooltip. When the character learns
-- the spell (SPELLS_CHANGED), the macros are written again with it.
--
-- Left as they are: items (the game knows the name as an item), slot numbers,
-- "item:" links, "null" in a sequence, and other commands (/use, ...). Pet
-- spells: their names are kept once seen in a pet's spellbook, also while the
-- pet is away. A spell is looked up by name: "Frostbolt(Rank 1)" counts as known
-- when any rank of Frostbolt is.
--
-- "Heal/Lesser Heal" (best first) becomes the first of them the character knows,
-- so one macro does for the whole team while somebody is still leveling.

local _, mod = ...
local M = mod.M

local function Safe(fn, ...)
    if not fn then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

local function Trim(s) return (s:match("^%s*(.-)%s*$")) end

---------------------------------------------------------------------------
-- The spellbook
---------------------------------------------------------------------------
-- calls fn(name) for every spell in the book; false: it can't be read
local function EachBookSpell(petBank, fn)
    local SB = C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo then
        local banks = Enum and Enum.SpellBookSpellBank
        if petBank then
            for i = 1, SB.HasPetSpells and Safe(SB.HasPetSpells) or 0 do
                local item = Safe(SB.GetSpellBookItemInfo, i, banks and banks.Pet)
                if item and item.name then fn(item.name) end
            end
            return true
        end
        for l = 1, Safe(SB.GetNumSpellBookSkillLines) or 0 do
            local line = Safe(SB.GetSpellBookSkillLineInfo, l)
            local first = line and line.itemIndexOffset or 0
            for i = first + 1, first + (line and line.numSpellBookItems or 0) do
                local item = Safe(SB.GetSpellBookItemInfo, i, banks and banks.Player)
                if item and item.name and not item.isOffSpec then fn(item.name) end
            end
        end
        return true
    elseif GetSpellBookItemName then
        local kind = petBank and (BOOKTYPE_PET or "pet") or (BOOKTYPE_SPELL or "spell")
        local count = 0
        if petBank then
            count = HasPetSpells and Safe(HasPetSpells) or 0
        elseif GetNumSpellTabs and GetSpellTabInfo then
            local _, _, offset, num = GetSpellTabInfo(GetNumSpellTabs())
            count = (offset or 0) + (num or 0)
        end
        for i = 1, count do
            local name = Safe(GetSpellBookItemName, i, kind)
            if name then fn(name) end
        end
        return true
    end
    return false
end

-- { [lowercased name] = true }, kept until the spellbook changes
local book

-- the known names, or nil: the book can't be read (or isn't loaded yet, just
-- after logging in), then every spell stays in
local function Book()
    if book then return book end
    local names, any = {}, false
    EachBookSpell(false, function(name) names[name:lower()] = true any = true end)
    if not any then return nil end
    -- pet spells: remembered, so a dismissed pet keeps its lines
    M.store.petSpells = M.store.petSpells or {}
    local pets = M.store.petSpells
    EachBookSpell(true, function(name) pets[name:lower()] = true end)
    for name in pairs(pets) do names[name] = true end
    book = names
    return book
end

local GetItemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant

-- true: keep this spell or item name in the macro
local function Keep(known, action)
    local name = Trim(action):gsub("^!", "")
    if name == "" or name:lower() == "null" then return true end
    if name:find("^%d+$") or name:find("^item:") then return true end
    local base = Trim((name:gsub("%b()$", "")))
    if known[base:lower()] then return true end
    return Safe(GetItemInfoInstant, name) ~= nil
end

-- The name to use for an action, or nil: not known. Of "Heal/Lesser Heal" the
-- first one known. Without a spellbook (known nil) it is the first name.
local function Pick(known, action)
    if not action:find("/", 1, true) then
        return (not known or Keep(known, action)) and action or nil
    end
    for name in action:gmatch("[^/]+") do
        name = Trim(name)
        if name ~= "" and (not known or Keep(known, name)) then return name end
    end
end

---------------------------------------------------------------------------
-- One line
---------------------------------------------------------------------------
-- "[a] [b] action" -> "[a] [b]", "action"
local function SplitConditions(clause)
    local conds, rest = "", clause
    while true do
        local c, after = rest:match("^%s*(%b[])(.*)$")
        if not c then break end
        conds = conds == "" and c or conds .. " " .. c
        rest = after
    end
    return conds, Trim(rest)
end

-- the action of a /castsequence clause without its unknown spells, or nil:
-- no spell left
local function Sequence(known, action)
    local reset, list = action:match("^(reset=%S+)%s*(.*)$")
    if not reset then list = action end
    local kept, real = {}, false
    for step in (list .. ","):gmatch("([^,]*),") do
        step = Pick(known, Trim(step))
        if step and step ~= "" then
            kept[#kept + 1] = step
            if step:lower() ~= "null" then real = true end
        end
    end
    if not real then return nil end
    local text = table.concat(kept, ", ")
    return reset and reset .. " " .. text or text
end

-- returns the line, changed or not, or nil: leave the line out
local function FilterLine(known, line)
    local lead, cmd, args = line:match("^(%s*)(/%a+)%s+(.-)%s*$")
    local kind = cmd and cmd:lower()
    if kind == "/cast" or kind == "/castsequence" then
        if not known and not args:find("/", 1, true) then return line end
        local clauses, changed, any = {}, false, false
        for clause in (args .. ";"):gmatch("([^;]*);") do
            local conds, action = SplitConditions(clause)
            local new = action
            if action ~= "" then
                if kind == "/cast" then
                    new = Pick(known, action)
                else
                    new = Sequence(known, action)
                end
            end
            if new ~= action then changed = true end
            if new and new ~= "" then any = true end
            if new then
                clauses[#clauses + 1] = Trim(conds .. " " .. new)
            elseif conds ~= "" then
                clauses[#clauses + 1] = conds   -- these conditions still do nothing, as before
            end
        end
        if not changed then return line end
        if not any then return nil end
        return lead .. cmd .. " " .. table.concat(clauses, "; ")
    end
    local tip, spell = line:match("^(%s*#show%a*)%s+(.-)%s*$")
    local word = tip and Trim(tip):lower()
    if (word == "#showtooltip" or word == "#show") and not spell:find("[%[;]") then
        local new = Pick(known, spell)
        if new ~= spell then return new and tip .. " " .. new or tip end
    end
    return line
end

-- the macro text without the spells this character doesn't know, and with one
-- name for each "A/B"
function mod.DropUnknown(text)
    local known = Book()   -- nil: every spell stays in, only "A/B" is settled
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local new = FilterLine(known, line)
        if new then lines[#lines + 1] = new end
    end
    return table.concat(lines, "\n")
end

M:On("SPELLS_CHANGED", function()
    book = nil
    mod.Schedule()
end)
