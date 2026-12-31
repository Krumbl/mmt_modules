-- Layouts: stored setups and scenarios.
--
-- A setup is a stored set of bars ("Healer"), built in the editor (Editor.lua):
--   M.db.setups[name] = { bars = { [bar id] = true }, slots = { [slot] = action },
--                         forms = bool, clicks = true | nil }
--   Actions as in Bars.lua ("m" and the name is a macro). Only its bars are
--   touched. forms: Bar 1's buttons also on the stance and form bars. One form's
--   own bar is in there too, under its numbers in mod.FORM_BARS. clicks: it sets
--   click casting too, from its slots of mod.CLICK_ROWS (Clicks.lua).
--
-- A scenario says who gets what ("Dungeon"):
--   M.db.scenarios[name] = { [team key] = { kind = "SETUP", name = setup }
--                                        | { kind = "MINE" } | { kind = "NONE" } }
--   No entry: NONE, so nobody's bars change until something is picked for them.
--   MINE: the sender's own bars; not for oneself.

local _, mod = ...
local MMT = MMT
local M = mod.M

mod.DEFAULT_SCENARIO = "Default"
local MAX_NAME = 24

local function Changed()
    MMT.RefreshConfig()
    if mod.RefreshEditor then mod.RefreshEditor() end
    MMT.Fire("LAYOUTS_CHANGED")   -- the Quick Settings button
end

-- after login, a profile change or a sync
function mod.PrepareSetups()
    local db = M.db
    db.scenarios[mod.DEFAULT_SCENARIO] = db.scenarios[mod.DEFAULT_SCENARIO] or {}
    -- 0.1.0 had a switch per member
    if type(db.members) == "table" then
        for key, on in pairs(db.members) do
            db.scenarios[mod.DEFAULT_SCENARIO][key] = { kind = on and "MINE" or "NONE" }
        end
    end
    db.members = nil
    if not db.scenarios[db.scenario] then db.scenario = mod.DEFAULT_SCENARIO end
    Changed()
end

local function SortedNames(t)
    local names = {}
    for name in pairs(t) do names[#names + 1] = name end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end
function mod.SetupNames() return SortedNames(M.db.setups) end
function mod.ScenarioNames() return SortedNames(M.db.scenarios) end

local function Find(t, text)
    text = MMT.Trim(text):lower()
    for name in pairs(t) do
        if name:lower() == text then return name end
    end
end
function mod.FindScenario(text) return Find(M.db.scenarios, text) end

-- a name that can be used for a new entry of t, or nil (said in chat)
local function NewName(t, text)
    local name = MMT.Trim((text or ""):gsub("|", ""))
    if name == "" then MMT.Print("Layouts: type a name first.") return nil end
    if #name > MAX_NAME then
        MMT.Print("Layouts: the name is too long (%d characters at most).", MAX_NAME)
        return nil
    end
    local taken = Find(t, name)
    if taken then MMT.Print("Layouts: \"%s\" already exists.", taken) return nil end
    return name
end

---------------------------------------------------------------------------
-- Setups
---------------------------------------------------------------------------
-- the one in the editor and its name; nil when there is none
function mod.CurrentSetup()
    if not (mod.current and M.db.setups[mod.current]) then mod.current = mod.SetupNames()[1] end
    if mod.current then return M.db.setups[mod.current], mod.current end
end

function mod.SelectSetup(name)
    mod.current = name
    Changed()
end

-- copy: with the bars and buttons of the one in the editor
function mod.NewSetup(text, copy)
    local from = copy and mod.CurrentSetup() or nil
    local name = NewName(M.db.setups, text)
    if not name then return false end
    local s = { bars = {}, slots = {}, forms = from and from.forms or false, clicks = from and from.clicks or nil }
    if from then
        for id, on in pairs(from.bars) do s.bars[id] = on end
        for slot, action in pairs(from.slots) do s.slots[slot] = action end
    else
        s.bars["1"] = true
    end
    M.db.setups[name] = s
    mod.SelectSetup(name)
    return true
end

-- every scenario entry that uses a setup
local function Reassign(setup, kind, name)
    local n = 0
    for _, scenario in pairs(M.db.scenarios) do
        for _, choice in pairs(scenario) do
            if choice.kind == "SETUP" and choice.name == setup then
                choice.kind, choice.name = kind, name
                n = n + 1
            end
        end
    end
    return n
end

function mod.RenameSetup(text)
    local s, old = mod.CurrentSetup()
    if not s then return false end
    local name = NewName(M.db.setups, text)
    if not name then return false end
    M.db.setups[name], M.db.setups[old] = s, nil
    Reassign(old, "SETUP", name)
    mod.SelectSetup(name)
    return true
end

function mod.DeleteSetup()
    local s, name = mod.CurrentSetup()
    if not s then return end
    M.db.setups[name] = nil
    local used = Reassign(name, "NONE") > 0
    MMT.Print("Layouts: setup \"%s\" deleted%s.", name,
        used and "; who had it is now on \"Leave as is\"" or "")
    mod.SelectSetup(nil)
end

-- this character's buttons on the bars ticked in the setup, into the setup;
-- what it holds for other bars stays
function mod.CopyMyBars()
    local s = mod.CurrentSetup()
    if not s then return end
    local ticked = {}
    for _, bar in ipairs(mod.SETUP_BARS) do
        if s.bars[bar.id] then ticked[#ticked + 1] = bar end
    end
    local bars, slots, skipped = mod.CollectForSetup(ticked)
    if #ticked == 0 then MMT.Print("Layouts: tick the bars to copy first.") return end
    if #bars < #ticked then MMT.Print("Layouts: the forms of another class can't be copied from this character.") end
    for _, bar in ipairs(bars) do
        for slot = bar.first, bar.last do s.slots[slot] = slots[slot] end
    end
    if #skipped > 0 then MMT.Print("Layouts: can't be stored: %s.", table.concat(skipped, ", ")) end
    Changed()
end

-- the setup as data of the bars section (Bars.lua); nil when no bar is ticked
function mod.SetupData(name)
    local s = M.db.setups[name]
    if not s then return nil end
    local data = { name = name, bars = {}, slots = {}, skip = {},
        clear = M.db.clearEmpty and true or false,
        forms = s.forms and s.bars["1"] and true or false }
    for _, bar in ipairs(mod.SETUP_BARS) do
        if s.bars[bar.id] and bar.class then
            data.extra = data.extra or {}
            data.extra[bar.id] = {}
            for n = 1, 12 do data.extra[bar.id][n] = s.slots[bar.first + n - 1] end
        elseif s.bars[bar.id] then
            data.bars[#data.bars + 1] = bar.id
            for slot = bar.first, bar.last do data.slots[slot] = s.slots[slot] end
        end
    end
    return (#data.bars > 0 or data.extra) and data or nil
end

---------------------------------------------------------------------------
-- Scenarios
---------------------------------------------------------------------------
-- "SETUP" and its name, "MINE" or "NONE": what a member gets in the chosen one
function mod.Choice(key)
    local choice = M.db.scenarios[M.db.scenario][key]
    if choice and choice.kind == "SETUP" and M.db.setups[choice.name] then return "SETUP", choice.name end
    -- one's own bars are there already
    if choice and choice.kind == "MINE" and not MMT.IsSelf(key) then return "MINE" end
    return "NONE"
end

function mod.SetChoice(key, kind, name)
    M.db.scenarios[M.db.scenario][key] = { kind = kind, name = name }
end

function mod.SelectScenario(name)
    M.db.scenario = name
    Changed()
end

-- starts as a copy of the chosen one
function mod.NewScenario(text)
    local name = NewName(M.db.scenarios, text)
    if not name then return false end
    local new = {}
    for key, choice in pairs(M.db.scenarios[M.db.scenario]) do
        new[key] = { kind = choice.kind, name = choice.name }
    end
    M.db.scenarios[name] = new
    mod.SelectScenario(name)
    return true
end

function mod.DeleteScenario()
    local name = M.db.scenario
    if name == mod.DEFAULT_SCENARIO then
        MMT.Print("Layouts: the scenario \"%s\" always stays.", name)
        return
    end
    M.db.scenarios[name] = nil
    mod.SelectScenario(mod.DEFAULT_SCENARIO)
end

---------------------------------------------------------------------------
-- The button in the Quick Settings box: picks a scenario and sends it.
-- A list, not a step per click, as every send changes the whole team's bars.
-- localOnly: the team gets the layout itself, not the choice.
---------------------------------------------------------------------------
if MMT.AddQuickToggle then
    MMT.AddQuickToggle{
        id = "layouts",
        label = "Layout",
        title = "Layouts: send a scenario",
        tip = "Opens a list of the scenarios; the one you pick is sent to the team (Layouts module).",
        menu = true,
        localOnly = true,
        modes = function()
            local list = {}
            for _, name in ipairs(M.db and mod.ScenarioNames() or {}) do
                list[#list + 1] = { value = name, text = name }
            end
            return list
        end,
        get = function() return M.db and M.db.scenario end,
        set = function(name)
            if not M.enabled then MMT.Print("Layouts: the module is switched off (/mmt > Modules).") return end
            mod.SelectScenario(name)
            mod.Send()
        end,
        event = "LAYOUTS_CHANGED",
    }
end
