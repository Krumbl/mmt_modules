-- Layouts: the action bars section.
--
-- Data: { bars = { bar ids }, slots = { [slot] = "<kind><value>" },
--         skip = { [slot] = true }, clear = bool,
--         name = the stored setup or nil, forms = bool }
-- Kinds: s spell ID, S spell ID but the highest rank known there, i item ID, m macro name, M mount ID, p pet GUID,
-- e equipment set name. Macros go by name: their index differs per account.
-- skip: the sender's slot holds something that can't be sent (a flyout, ...),
-- so it is left alone. A slot in neither table is empty on the sender.
-- forms: classes with stances or forms get Bar 1's buttons on those bars too.
-- extra = { [form bar id] = { [1-12] = action } }: a setup's own buttons for one
-- form; only a character of that class takes them, over those of forms.

local _, mod = ...
local M = mod.M

mod.BARS = {
    { id = "1", label = "Action Bar 1", first = 1, last = 12 },
    { id = "2", label = "Action Bar 2", first = 61, last = 72 },
    { id = "3", label = "Action Bar 3", first = 49, last = 60 },
    { id = "4", label = "Action Bar 4", first = 25, last = 36 },
    { id = "5", label = "Action Bar 5", first = 37, last = 48 },
    { id = "6", label = "Action Bar 6", first = 145, last = 156 },
    { id = "7", label = "Action Bar 7", first = 157, last = 168 },
    { id = "8", label = "Action Bar 8", first = 169, last = 180 },
    { id = "paged", label = "Action Bar 1, second page", first = 13, last = 24,
        tip = "The page Shift + mouse wheel turns to." },
    { id = "stance", label = "Stance and form bars", first = 73, last = 120, classOnly = true,
        tip = "What Action Bar 1 shows in a stance, form or stealth. Only members of the same class take it over." },
}
local LAST_SLOT = 180

local barById = {}
for _, b in ipairs(mod.BARS) do barById[b.id] = b end

-- One form's or stance's bar, for setups. The classes share the game's slots
-- (real), so a setup keeps them under numbers of their own (first to last).
mod.FORM_BARS = {}
mod.FORM_VIEWS = {
    { class = "DRUID", label = "Druid forms",
        { page = 3, label = "Bear Form" }, { page = 1, label = "Cat Form" }, { page = 4, label = "Moonkin Form" } },
    { class = "WARRIOR", label = "Warrior stances",
        { page = 1, label = "Battle Stance" }, { page = 2, label = "Defensive" }, { page = 3, label = "Berserker" } },
    { class = "ROGUE", label = "Rogue stealth", { page = 1, label = "Stealth" } },
    { class = "PRIEST", label = "Priest Shadowform", { page = 1, label = "Shadowform" } },
}
for i, view in ipairs(mod.FORM_VIEWS) do
    for _, form in ipairs(view) do
        form.id = view.class .. form.page
        form.class = view.class
        form.first = i * 1000 + (form.page - 1) * 12 + 1
        form.last = form.first + 11
        form.real = 73 + (form.page - 1) * 12      -- the bonus bars: 73-120
        mod.FORM_BARS[#mod.FORM_BARS + 1] = form
    end
end

-- every bar a setup can have
mod.SETUP_BARS = {}
for _, b in ipairs(mod.BARS) do
    if b.id ~= "stance" then mod.SETUP_BARS[#mod.SETUP_BARS + 1] = b end
end
for _, b in ipairs(mod.FORM_BARS) do mod.SETUP_BARS[#mod.SETUP_BARS + 1] = b end

local function MyClass() return (select(2, UnitClass("player"))) end

-- "<kind><value>" of a slot; nil and the action type when it can't be sent;
-- nil, nil when it is empty
local function ReadSlot(slot)
    local kind, id = GetActionInfo(slot)
    if not kind then return nil, HasAction(slot) and "unknown" or nil end
    if kind == "macro" then
        -- the ID isn't always the macro's index: the name is on the button
        local name = GetActionText(slot)
        if name and name ~= "" then return "m" .. name end
    elseif id then
        if kind == "spell" then return "s" .. id
        elseif kind == "item" then return "i" .. id
        elseif kind == "summonmount" then return "M" .. id
        elseif kind == "summonpet" then return "p" .. id
        elseif kind == "equipmentset" then return "e" .. id end
    end
    return nil, kind
end

-- the summonmount ID of "Summon Random Favorite Mount" (journal index 0)
local RANDOM_FAVORITE_MOUNT = 268435455

-- puts the action on the cursor, or nothing when this character can't have it
local PICKUP = {
    s = function(v) C_Spell.PickupSpell(tonumber(v)) end,
    S = function(v) C_Spell.PickupSpell(tonumber(v)) end,
    i = function(v) C_Item.PickupItem(tonumber(v)) end,
    m = function(v)
        local index = mod.MacroIndex(v)
        if index then PickupMacro(index) end
    end,
    M = function(v)
        local id = tonumber(v)
        if id == RANDOM_FAVORITE_MOUNT then C_MountJournal.Pickup(0) return end
        local _, spellID = C_MountJournal.GetMountInfoByID(id)
        if spellID then C_Spell.PickupSpell(spellID) end
    end,
    p = function(v) C_PetJournal.PickupPet(v) end,
    e = function(v)
        local id = C_EquipmentSet.GetEquipmentSetID(v)
        if id then C_EquipmentSet.PickupEquipmentSet(id) end
    end,
}
local NUMERIC = { s = true, S = true, i = true, M = true }

function mod.ActionText(action)
    local kind, v = action:sub(1, 1), action:sub(2)
    if kind == "s" then
        -- a pinned rank says which (Spells.lua)
        local rank = mod.RankText and mod.RankText(tonumber(v))
        return rank and ("%s (%s)"):format(mod.SpellText(tonumber(v)), rank) or mod.SpellText(tonumber(v))
    elseif kind == "S" then return mod.SpellText(tonumber(v))
    elseif kind == "i" then return C_Item.GetItemNameByID(tonumber(v)) or ("item " .. v)
    elseif kind == "m" then return "macro " .. v
    elseif kind == "M" then return "mount " .. v
    elseif kind == "p" then return "a pet"
    elseif kind == "I" then return v == "1" and "Target" or "Open menu"
    else return "equipment set " .. v end
end

-- the click casting interactions (Clicks.lua)
local INTERACTION_ICONS = { ["1"] = "Interface\\Icons\\Ability_Hunter_SniperShot", ["2"] = "Interface\\Icons\\INV_Misc_Note_01" }

function mod.ActionIcon(action)
    local kind, v = action:sub(1, 1), action:sub(2)
    local icon
    if kind == "s" or kind == "S" then icon = C_Spell.GetSpellTexture(tonumber(v))
    elseif kind == "i" then icon = C_Item.GetItemIconByID(tonumber(v))
    elseif kind == "m" then
        local index = mod.MacroIndex(v)
        if index then icon = select(2, GetMacroInfo(index)) end
    elseif kind == "I" then icon = INTERACTION_ICONS[v]
    end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- the slots of these bars, as data
local function Collect(bars, clear)
    local data = { bars = {}, slots = {}, skip = {}, clear = clear }
    local skipped = {}
    for _, bar in ipairs(bars) do
        data.bars[#data.bars + 1] = bar.id
        for slot = bar.first, bar.last do
            local action, other = ReadSlot(bar.real and bar.real + slot - bar.first or slot)
            if action then
                data.slots[slot] = action
            elseif other then
                data.skip[slot] = true
                skipped[#skipped + 1] = ("%s button %d (%s)"):format(bar.label, (slot - bar.first) % 12 + 1, other)
            end
        end
    end
    return data, skipped
end

-- this character's buttons on those of the bars it can have
function mod.CollectForSetup(bars)
    local mine = {}
    for _, bar in ipairs(bars) do
        if not bar.class or bar.class == MyClass() then mine[#mine + 1] = bar end
    end
    local data, skipped = Collect(mine)
    return mine, data.slots, skipped
end

-- classes whose Bar 1 turns to another page in a stance, form or stealth
local FORM_CLASSES = { WARRIOR = true, DRUID = true, ROGUE = true, PRIEST = true }

local function UsesForms(data)
    return data.forms == true and FORM_CLASSES[MyClass()] or false
end

-- the bars in data this client has and takes
local function Wanted(data, sameClass)
    local bars, refused = {}, false
    for _, id in ipairs(data.bars) do
        local bar = barById[id]
        if bar and bar.classOnly and not sameClass then refused = true
        elseif bar then bars[#bars + 1] = bar end
    end
    return bars, refused
end

-- the form bars in data for this character's class
local function MyForms(data)
    local bars = {}
    for _, bar in ipairs(mod.FORM_BARS) do
        if bar.class == MyClass() and data.extra and data.extra[bar.id] then bars[#bars + 1] = bar end
    end
    return bars
end

-- what each slot here gets: a list of { slot, want = action or nil, skip, quiet }
local function Targets(data, sameClass)
    local list = {}
    local bars, refused = Wanted(data, sameClass)
    for _, bar in ipairs(bars) do
        for slot = bar.first, bar.last do
            list[#list + 1] = { slot = slot, want = data.slots[slot], skip = data.skip[slot] }
        end
    end
    local own = {}             -- slots with buttons of their own
    for _, bar in ipairs(MyForms(data)) do
        for n = 1, 12 do
            local slot = bar.real + n - 1
            own[slot] = true
            list[#list + 1] = { slot = slot, want = data.extra[bar.id][n] }
        end
    end
    if UsesForms(data) then    -- Bar 1's on the other form bars
        local stance = barById.stance
        for slot = stance.first, stance.last do
            local from = (slot - stance.first) % 12 + 1
            -- quiet: what is missing was said for Bar 1 already
            if not own[slot] then
                list[#list + 1] = { slot = slot, want = data.slots[from], skip = data.skip[from], quiet = true }
            end
        end
    end
    return list, refused
end

local function ValidAction(action)
    if type(action) ~= "string" or #action < 2 then return false end
    local kind = action:sub(1, 1)
    if not PICKUP[kind] then return false end
    return not NUMERIC[kind] or action:match("^%a%d+$") ~= nil
end

mod.AddSection{
    id = "bars",
    title = "action bars",

    Export = function()
        local bars = {}
        for _, bar in ipairs(mod.BARS) do
            if M.db.bars[bar.id] then bars[#bars + 1] = bar end
        end
        if #bars == 0 then return nil end
        local data, skipped = Collect(bars, M.db.clearEmpty and true or false)
        return data, #skipped > 0 and ("can't be sent, left as it is on the others: " .. table.concat(skipped, ", ")) or nil
    end,

    Check = function(data)
        if type(data.bars) ~= "table" or type(data.slots) ~= "table" or type(data.skip) ~= "table" then return false end
        for _, id in ipairs(data.bars) do
            if type(id) ~= "string" then return false end
        end
        if data.name ~= nil and (type(data.name) ~= "string" or #data.name > 40) then return false end
        for slot, action in pairs(data.slots) do
            if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > LAST_SLOT then return false end
            if not ValidAction(action) then return false end
        end
        if data.extra ~= nil then
            if type(data.extra) ~= "table" then return false end
            for _, buttons in pairs(data.extra) do
                if type(buttons) ~= "table" then return false end
                for n, action in pairs(buttons) do
                    if type(n) ~= "number" or n % 1 ~= 0 or n < 1 or n > 12 or not ValidAction(action) then return false end
                end
            end
        end
        return true
    end,

    Snapshot = function(data, sameClass)
        local bars = Wanted(data, sameClass)
        if UsesForms(data) or #MyForms(data) > 0 then bars[#bars + 1] = barById.stance end
        if #bars == 0 then return nil end
        return (Collect(bars, true))
    end,

    -- changes only slots that differ; an action this character can't have
    -- leaves its slot as it is
    Apply = function(data, sameClass)
        local targets, refused = Targets(data, sameClass)
        local changed, missing = 0, {}
        ClearCursor()
        for _, t in ipairs(targets) do
            local slot, want = t.slot, t.want
            if want then
                local kind, id = want:match("^([sS])(%d+)$")
                if kind then
                    local Find = kind == "S" and mod.HighestRank or mod.KnownSpell
                    want = "s" .. (Find(tonumber(id)) or id)
                end
                if ReadSlot(slot) ~= want then
                    pcall(PICKUP[want:sub(1, 1)], want:sub(2))
                    if GetCursorInfo() then
                        PlaceAction(slot)
                        changed = changed + 1
                    elseif not t.quiet then
                        missing[#missing + 1] = mod.ActionText(want)
                    end
                    ClearCursor()   -- also what was in the slot before
                end
            elseif data.clear and not t.skip and HasAction(slot) then
                PickupAction(slot)
                ClearCursor()
                changed = changed + 1
            end
        end
        local summary = changed == 0 and "no bar slot changed" or ("%d bar slots changed"):format(changed)
        if data.name then summary = data.name .. ": " .. summary end
        if refused then summary = summary .. ", stance bars skipped (other class)" end
        return summary, missing
    end,
}
