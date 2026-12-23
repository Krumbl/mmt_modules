-- Layouts: the spells of every team member, for the editor's list.
--
-- The game only shows a character its own spellbook, so the editor asks the
-- member for it. The last answer is kept (M.store.spells, account-wide, not
-- synced), so it is also there while that member is offline.
--
-- Messages (whispers):
--   TLB:<id>                   "what is in your spellbook?"
--   TLK:<id>:<serialized { [n] = { spell ID, name, { rank IDs } } }>

local _, mod = ...
local MMT = MMT
local M = mod.M

local WAIT = 15            -- seconds for an answer

---------------------------------------------------------------------------
-- The own spellbook: castable spells, each once (the last rank in the book)
---------------------------------------------------------------------------
local function EachSpell(fn)
    local SB = C_SpellBook
    if SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookSkillLineInfo and SB.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
        local spell = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
        for l = 1, MMT.Safe(SB.GetNumSpellBookSkillLines) or 0 do
            local line = MMT.Safe(SB.GetSpellBookSkillLineInfo, l)
            local first = line and line.itemIndexOffset or 0
            for i = first + 1, first + (line and line.numSpellBookItems or 0) do
                local item = MMT.Safe(SB.GetSpellBookItemInfo, i, bank)
                if item and not item.isPassive and not item.isOffSpec and (not spell or item.itemType == spell) then
                    fn(item.spellID or item.actionID, item.name)
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        for t = 1, GetNumSpellTabs() do
            local _, _, offset, num = GetSpellTabInfo(t)
            for i = offset + 1, offset + num do
                local kind, id = GetSpellBookItemInfo(i, "spell")
                if kind == "SPELL" and not (IsPassiveSpell and IsPassiveSpell(i, "spell")) then
                    fn(id, C_Spell.GetSpellName(id))
                end
            end
        end
    end
end

-- { { id, name, ranks }, ... } by name; id: the last rank in the book, ranks:
-- the IDs of all its ranks there, in book order
function mod.OwnSpells()
    local byName, list = {}, {}
    EachSpell(function(id, name)
        if type(id) ~= "number" or type(name) ~= "string" or name == "" then return end
        local s = byName[name]
        if s then
            s[1] = id
            s[3][#s[3] + 1] = id
            return
        end
        byName[name] = { id, name, { id } }
        list[#list + 1] = byName[name]
    end)
    table.sort(list, function(a, b) return a[2] < b[2] end)
    return list
end

---------------------------------------------------------------------------
-- Ranks
---------------------------------------------------------------------------
local Subtext = C_Spell and C_Spell.GetSpellSubtext or GetSpellSubtext

-- "Rank 3", or nil for a spell without ranks
function mod.RankText(id)
    local text = Subtext and MMT.Safe(Subtext, id)
    return type(text) == "string" and text:find("%d") and text or nil
end

local function RankNumber(id)
    local text = mod.RankText(id)
    return text and tonumber(text:match("(%d+)"))
end
mod.RankNumber = RankNumber

-- every rank of the spell that this character or a member's list knows,
-- lowest first: { id, ... }
function mod.RanksOf(id)
    local name = C_Spell.GetSpellName(id)
    local seen, ids = { [id] = true }, { id }
    local function Add(s)
        if s[2] ~= name then return end
        for _, r in ipairs(type(s[3]) == "table" and s[3] or { s[1] }) do
            if not seen[r] then seen[r], ids[#ids + 1] = true, r end
        end
    end
    if name then
        for _, s in ipairs(mod.OwnSpells()) do Add(s) end
        for _, list in pairs(M.store.spells or {}) do
            for _, s in ipairs(list) do Add(s) end
        end
    end
    table.sort(ids, function(a, b)
        local ra, rb = RankNumber(a), RankNumber(b)
        if ra and rb and ra ~= rb then return ra < rb end
        return a < b
    end)
    return ids
end

---------------------------------------------------------------------------
-- Asking a member
---------------------------------------------------------------------------
local asked = {}           -- [team key] = id of the open question
local fresh = {}           -- [team key] = true: answered since login
mod.spellNotes = {}        -- [team key] = what to say instead of, or above, the list

local function Refresh() if mod.RefreshEditor then mod.RefreshEditor() end end

-- what is known now; nil: nothing yet
function mod.SpellsOf(key)
    if MMT.IsSelf(key) then return mod.OwnSpells() end
    return M.store.spells and M.store.spells[key]
end

-- quiet: no line in chat when no answer comes (the editor asking by itself)
function mod.AskSpells(key, quiet)
    if MMT.IsSelf(key) or asked[key] then return end
    if not MMT.IsOnline(key) then
        mod.spellNotes[key] = mod.SpellsOf(key) and "offline, from last time" or "offline"
        Refresh()
        return
    end
    local id = tostring(math.random(100000, 999999))
    asked[key] = id
    mod.spellNotes[key] = "asking for its spells ..."
    MMT.SendAddon("TLB:" .. id, "WHISPER", MMT.WhisperTarget(key), "ALERT")
    C_Timer.After(WAIT, function()
        if asked[key] ~= id then return end
        asked[key] = nil
        mod.spellNotes[key] = "no answer"
        if not quiet then
            MMT.Print("Layouts: no spells from %s yet. Is this module version on there? In combat it answers afterwards.", MMT.ShownName(key))
        end
        Refresh()
    end)
    Refresh()
end

-- When the editor opens: asks every online member not yet asked since login,
-- so the lists (and their ranks, for the rank menu) are up to date.
function mod.RefreshSpells()
    for _, key in ipairs(MMT.SortedMembers()) do
        if not MMT.IsSelf(key) and not fresh[key] and MMT.IsOnline(key) then
            fresh[key] = true          -- once per login, also without an answer
            mod.AskSpells(key, true)
        end
    end
end

---------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------
local waiting = {}         -- [sender] = id: asked in combat, where spell data can be hidden

local function Answer(sender, id)
    MMT.SendLong(("TLK:%s:%s"):format(id, MMT.Serialize(mod.OwnSpells())), sender, "NORMAL")
end

local function ReadList(body)
    local data = MMT.Deserialize(body)
    if type(data) ~= "table" then return nil end
    local list = {}
    for _, s in ipairs(data) do
        if type(s) ~= "table" or type(s[1]) ~= "number" or s[1] % 1 ~= 0 or s[1] < 1
            or type(s[2]) ~= "string" then return nil end
        -- its ranks: from 0.6.0 on; older ones send only the last
        local ranks = {}
        for _, r in ipairs(type(s[3]) == "table" and s[3] or {}) do
            if type(r) == "number" and r % 1 == 0 and r >= 1 then ranks[#ranks + 1] = r end
        end
        if #ranks == 0 then ranks[1] = s[1] end
        list[#list + 1] = { s[1], (s[2]:gsub("|", "")), ranks }
    end
    return list
end

M:Listen("TEAM_MESSAGE", function(key, sender, text)
    local ask = text:match("^TLB:(%d+)$")
    if ask then
        if InCombatLockdown() then waiting[sender] = ask else Answer(sender, ask) end
        return
    end
    local id, body = text:match("^TLK:(%d+):(.*)$")
    if not id then return end
    local list = ReadList(body)
    if asked[key] == id then asked[key] = nil end
    if list then
        M.store.spells = M.store.spells or {}
        M.store.spells[key] = list
        fresh[key] = true
        mod.spellNotes[key] = #list == 0 and "it has no spells" or nil
    else
        mod.spellNotes[key] = "could not read its spells"
    end
    Refresh()
end)

M:On("PLAYER_REGEN_ENABLED", function()
    for sender, id in pairs(waiting) do Answer(sender, id) end
    wipe(waiting)
end)
M:On("SPELLS_CHANGED", Refresh)
