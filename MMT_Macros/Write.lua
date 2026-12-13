-- MMT Macros: creates and edits the WoW macros. Never in combat (the game
-- forbids it): then it is done when combat ends.
--
-- The macros are owned by name: text changed in the game's macro window is put back, and a macro
-- taken out of the file is left alone. Existing ones are edited in place, so
-- they stay on the action bars.

local _, mod = ...
local MMT = MMT
local M = mod.M

local MAX_ACCOUNT = MAX_ACCOUNT_MACROS or 120
local MAX_CHARACTER = MAX_CHARACTER_MACROS or 18
local DEFAULT_ICON = "INV_Misc_QuestionMark"

mod.pending = false     -- to be written when combat ends
mod.problems = {}       -- of the last run, for the settings page

local function Trim(s) return ((s or ""):match("^%s*(.-)%s*$")) end

-- The macro's index on one tab, or nil. By scanning: GetMacroIndexByName
-- finds a General macro before a character macro of the same name.
function mod.FindMacro(name, account)
    local numAccount, numCharacter = GetNumMacros()
    local first = account and 1 or MAX_ACCOUNT + 1
    for i = first, first + (account and numAccount or numCharacter) - 1 do
        if GetMacroInfo(i) == name then return i end
    end
end

-- The icon last set from the file, per tab: GetMacroInfo gives a file ID,
-- which can't be compared with a texture name.
local function Icons(account)
    local owner = account and "account" or (MMT.PlayerFull() or "?")
    M.store.icons = M.store.icons or {}
    M.store.icons[owner] = M.store.icons[owner] or {}
    return M.store.icons[owner]
end

-- a macro of the core's FTL page has this name: that one is the core's
local function IsFTLMacro(name)
    local ftl = MMT.db and MMT.db.ftl
    if not (ftl and ftl.enabled) then return false end
    for _, m in ipairs(ftl.macros or {}) do
        if Trim(m.name) == name then return true end
    end
    return false
end

-- returns "created", "updated", nil (nothing to do), or false and the problem
local function WriteOne(m)
    if IsFTLMacro(m.name) then return false, "a macro on MMT's FTL page has this name" end
    local text, problem = mod.Fill(m.body)
    if not text then return false, problem end
    local icons = Icons(m.account)
    local index = mod.FindMacro(m.name, m.account)
    if index then
        local _, _, body = GetMacroInfo(index)
        local iconChanged = icons[m.name] ~= m.icon
        if Trim(body) == Trim(text) and not iconChanged then return nil end
        local ok, err = pcall(EditMacro, index, m.name, iconChanged and (m.icon or DEFAULT_ICON) or nil, text)
        if not ok then return false, tostring(err) end
        icons[m.name] = m.icon
        return "updated"
    end
    if mod.FindMacro(m.name, not m.account) then
        return false, ("there is one on the %s tab already: delete it there"):format(m.account and "character" or "General")
    end
    local numAccount, numCharacter = GetNumMacros()
    if m.account and numAccount >= MAX_ACCOUNT then return false, "the General macro tab is full" end
    if not m.account and numCharacter >= MAX_CHARACTER then return false, "the character macro tab is full" end
    local ok, err = pcall(CreateMacro, m.name, m.icon or DEFAULT_ICON, text, not m.account)
    if not ok then return false, tostring(err) end
    icons[m.name] = m.icon
    return "created"
end

local lastZone          -- the zone the macros were last written for
local lastProblems = "" -- the same problems are printed once, not after every loading screen

-- asked: from the command or the settings button, says something in any case
function mod.Write(asked)
    if InCombatLockdown() then
        mod.pending = true
        if asked then MMT.Print("Macros: written when combat ends.") end
        return
    end
    mod.pending = false

    mod.TellReplaced()
    local created, updated, problems = {}, {}, {}
    for _, p in ipairs(mod.loadProblems) do problems[#problems + 1] = p end
    for _, p in ipairs(mod.ownProblems) do problems[#problems + 1] = p end
    local list, clashes = mod.Choose()
    for _, p in ipairs(clashes) do problems[#problems + 1] = p end
    for _, m in ipairs(list) do
        local result, problem = WriteOne(m)
        if result == "created" then created[#created + 1] = m.name
        elseif result == "updated" then updated[#updated + 1] = m.name
        elseif result == false then problems[#problems + 1] = ("%s (%s): %s"):format(m.name, m.set, problem) end
    end
    mod.problems = problems

    local zone = mod.Zone()
    M:Debug("written for %s: %d created, %d updated, %d problems", zone, #created, #updated, #problems)
    if #created > 0 then MMT.Print("Macros created: %s.", table.concat(created, ", ")) end
    if asked and #updated > 0 then
        MMT.Print("Macros updated: %s.", table.concat(updated, ", "))
    elseif lastZone and zone ~= lastZone and #updated > 0 then
        MMT.Print("Macros: %s.", zone)
    end
    lastZone = zone
    local signature = table.concat(problems, "\n")
    if asked or signature ~= lastProblems then
        for _, p in ipairs(problems) do MMT.Print("Macro %s.", p) end
    end
    lastProblems = signature
    if asked and #list == 0 then
        MMT.Print("Macros: there are none yet. Make one with New on /mmt > Macros, or copy MMT_MyMacros/Macros.example.lua to Macros.lua, then /reload.")
    elseif asked and #created + #updated + #problems == 0 then
        MMT.Print("Macros: already up to date.")
    end
    if mod.RefreshPage then mod.RefreshPage() end
end

-- onto the cursor, to drop on an action bar
function mod.Pickup(m)
    if InCombatLockdown() then MMT.Print("Not in combat.") return end
    local index = mod.FindMacro(m.name, m.account)
    if index then PickupMacro(index) end
end

M.Report = function(_, add)
    add(("Macros: spec %s, zone %s (mode %s), %d sets"):format(mod.Spec() or "none", mod.Zone(), tostring(M.db.zoneMode), #mod.sets))
    for _, p in ipairs(mod.problems) do add("Macro " .. p) end
end
