-- MMT module: Layouts.
--
-- Gives the team its action bars and click casting. Each member gets the
-- sender's own bars or a stored setup (Setups.lua, built in Editor.lua), by the
-- chosen scenario, and puts them on its own bars. Only a click or command
-- sends, and nothing is changed in combat: a member in combat applies it
-- afterwards.
--
-- What can be sent comes in sections (Bars.lua, Clicks.lua; later the Edit
-- Mode layout):
--   mod.AddSection{
--       id       = "bars",                      -- the key in the message
--       title    = "action bars",
--       Export   = function() return data, problem end,   -- data nil: nothing to send
--       Check    = function(data) return true end,        -- received data is well-formed
--       Apply    = function(data, sameClass) return summary, missing end,
--                                               -- missing: list of texts, or nil
--       Snapshot = function(data, sameClass) return old end,   -- what Apply(data) would
--                                               -- change, as data for Apply (undo)
--   }
--
-- Messages:
--   TLS:<id>:<serialized { v, class, sections = { [section id] = data } }>
--   TLA:<id>:<status>:<text>   the answer, whispered to the sender:
--       DONE | WAIT (combat, or asking the player) | DECLINED | BAD
--   TLB, TLK: a member's spells for the editor (Spells.lua)

local _, mod = ...
local MMT = MMT

local VERSION = 1
local ANSWER_TIMEOUT = 20    -- seconds after the last part is out
local MAX_ANSWER = 200       -- bytes of text in an answer (a message holds 255)

-- Was called Team Layout (MMT_TeamLayout) up to 0.3.1: its settings move to the new name, in
-- every profile. Runs while the file loads, so before MMT fills in the defaults.
local function Move(t, old, new)
    if type(t) ~= "table" or t[old] == nil then return end
    if type(t[new]) == "table" and type(t[old]) == "table" then
        for k, v in pairs(t[old]) do if t[new][k] == nil then t[new][k] = v end end
    elseif t[new] == nil then
        t[new] = t[old]
    end
    t[old] = nil
end
if type(MMTDB) == "table" then
    Move(MMTDB.moduleData, "TeamLayout", "Layouts")
    for _, p in pairs(type(MMTDB.profiles) == "table" and MMTDB.profiles or {}) do
        Move(p.modules, "TeamLayout", "Layouts")
        local quick = type(p.modules) == "table" and p.modules.QuickSettings
        Move(type(quick) == "table" and quick.hidden, "teamlayout", "layouts")   -- its button switched off
    end
end

local M = MMT.NewModule({
    name = "Layouts",
    title = "Layouts",
    description = "Action bars for the whole team: store setups (healer, tank, ...) and send each character its own, or send your own bars.",
    sync = true,
    syncExclude = { "accept" },
    defaults = {
        bars = {               -- [bar id, Bars.lua] = sent
            ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true,
            ["5"] = true, ["6"] = true, ["7"] = true, ["8"] = true,
            paged = false, stance = false,
        },
        clearEmpty = true,     -- a slot empty here is emptied there
        clicks = true,
        setups = {},           -- [name] = stored bars (Setups.lua)
        scenarios = {},        -- [name] = who gets what
        scenario = "Default",
        accept = "NOW",        -- NOW | ASK: when a layout arrives on this client
        onlineOnly = false,    -- the Send to list shows only members who are here
    },
})
mod.M = M

-- Here: this character, the members heard from lately, and those connected in
-- the group. A trial account can't send, so MMT never hears from it and
-- MMT.IsOnline is false, but it still receives: the group tells it is there.
-- Decides who can get a layout, and who "Only online members" lists.
function mod.IsHere(key)
    if MMT.IsSelf(key) or MMT.IsOnline(key) then return true end
    local unit = MMT.UnitForMember(key)
    return unit ~= nil and MMT.Safe(UnitIsConnected, unit) ~= false
end

-- the members the Send to list shows, in team order
function mod.ListedMembers()
    local keys = {}
    for _, key in ipairs(MMT.SortedMembers()) do
        if not M.db.onlineOnly or mod.IsHere(key) then keys[#keys + 1] = key end
    end
    return keys
end

-- who comes online or goes: redraw the list. STATUS_CHANGED comes with every
-- heartbeat, so only a change of who is here counts.
local here
M:Listen("STATUS_CHANGED", function()
    if not M.db.onlineOnly then here = nil return end
    local now = table.concat(mod.ListedMembers(), ",")
    if now ~= here then here = now MMT.RefreshConfig() end
end)

mod.sections = {}              -- in the order they are applied
local byId = {}

function mod.AddSection(s)
    byId[s.id] = s
    mod.sections[#mod.sections + 1] = s
end

local function MyClass() return (select(2, UnitClass("player"))) end

-- "a, b, c and 4 more"
function mod.ShortList(list, max)
    if #list <= max then return table.concat(list, ", ") end
    return ("%s and %d more"):format(table.concat(list, ", ", 1, max), #list - max)
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
mod.results = {}       -- [team key] = { short, text }: the last result, for the settings page
local sends = {}       -- [id] = { [team key] = true while its answer is missing }
local ApplyHere        -- below

local function Result(key, short, text)
    mod.results[key] = { short = short, text = text }
    MMT.Print("Layouts: %s: %s.", MMT.ShownName(key), text)
    MMT.RefreshConfig()
end

-- What everyone gets in the chosen scenario: a list of { key, label, sections }.
-- Read before anything is changed, as the sender's own bars may be among it.
local function Plan()
    local choices, wantsMine = {}, false
    for _, key in ipairs(MMT.SortedMembers()) do
        local kind, setup = mod.Choice(key)
        if kind ~= "NONE" then choices[#choices + 1] = { key = key, setup = setup } end
        if kind == "MINE" then wantsMine = true end
    end

    local mine = {}        -- [section id] = this character's own
    for _, s in ipairs(mod.sections) do
        if s.id ~= "bars" or wantsMine then
            local data, problem = s.Export()
            mine[s.id] = data
            if problem then MMT.Print("Layouts: %s.", problem) end
        end
    end

    local plan, empty, clicksOf = {}, {}, {}
    for _, c in ipairs(choices) do
        local sections = {}
        if not MMT.IsSelf(c.key) then
            for id, data in pairs(mine) do sections[id] = data end
        end
        if c.setup then
            sections.bars = mod.SetupData(c.setup)
            -- the setup's own click casting replaces the sender's
            if clicksOf[c.setup] == nil then
                clicksOf[c.setup] = mod.SetupClickData and mod.SetupClickData(c.setup) or false
            end
            if clicksOf[c.setup] then sections.clicks = clicksOf[c.setup] end
            if not sections.bars and not clicksOf[c.setup] and not empty[c.setup] then
                empty[c.setup] = true
                MMT.Print("Layouts: the setup \"%s\" has no bar ticked and no click casting.", c.setup)
            end
        end
        if next(sections) then
            plan[#plan + 1] = { key = c.key, sections = sections,
                label = c.setup or (sections.bars and "my bars" or "click casting") }
        end
    end
    return plan
end

function mod.Send()
    if not M.enabled then return end
    if InCombatLockdown() then MMT.Print("Layouts: not in combat.") return end

    local plan = Plan()
    wipe(mod.results)
    if #plan == 0 then
        MMT.Print("Layouts: nothing to send (/mmtlayout).")
        MMT.RefreshConfig()
        return
    end

    local id = tostring(math.random(100000, 999999))
    local waiting, names, offline, own = {}, {}, {}, nil
    local parts, bytes = 0, 0
    for _, p in ipairs(plan) do
        if MMT.IsSelf(p.key) then
            own = p
        elseif not mod.IsHere(p.key) then
            mod.results[p.key] = { short = "offline", text = "offline, not sent (a trial account must be in your group)" }
            offline[#offline + 1] = MMT.ShownName(p.key)
        else
            local text = ("TLS:%s:%s"):format(id,
                MMT.Serialize({ v = VERSION, class = MyClass(), sections = p.sections }))
            waiting[p.key] = true
            names[#names + 1] = ("%s (%s)"):format(MMT.ShownName(p.key), p.label)
            mod.results[p.key] = { short = "sent", text = "sent, no answer yet" }
            parts, bytes = parts + math.ceil(#text / 220), bytes + #text
            MMT.SendLong(text, MMT.WhisperTarget(p.key))
        end
    end
    if #offline > 0 then MMT.Print("Layouts: offline, not sent: %s.", table.concat(offline, ", ")) end

    if #names > 0 then
        sends[id] = waiting
        MMT.Print("Layouts: sending to %s.", MMT.AndList(names))
        local seconds = MMT.CommEstimate(parts, bytes, IsInInstance() and true or false, 4)
        C_Timer.After(seconds + ANSWER_TIMEOUT, function()
            for _, key in ipairs(MMT.SortedMembers()) do
                if waiting[key] then Result(key, "no answer", "sent, but no answer (a trial account can't answer; else: is the module on there?)") end
            end
        end)
    end

    if own then
        local summary, missing = ApplyHere(own.key, { class = MyClass(), sections = own.sections })
        if #missing > 0 then summary = ("%s; not possible: %s"):format(summary, table.concat(missing, ", ")) end
        mod.results[own.key] = { short = #missing > 0 and "partly" or "done", text = summary }
    end
    MMT.RefreshConfig()
end

local function OnAnswer(key, id, status, text)
    local waiting = sends[id]
    if not waiting then return end
    waiting[key] = nil
    text = text:gsub("|", "||")   -- no colour codes or links from a message
    if status == "DONE" then Result(key, text:find("not possible", 1, true) and "partly" or "done", text)
    elseif status == "WAIT" then Result(key, "waits", text)
    elseif status == "DECLINED" then Result(key, "declined", "declined")
    else Result(key, "failed", "could not read it (same module version there?)") end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local queue = {}       -- accepted, waiting for the end of combat: { key, sender, id, data }

local function Answer(t, status, text)
    MMT.SendAddon(("TLA:%s:%s:%s"):format(t.id, status, text or ""), "WHISPER", t.sender, "ALERT")
end

-- the data a client can use, or nil: checked whole before anything is changed.
-- Sections this version doesn't know are left out.
local function Read(body)
    local data = MMT.Deserialize(body)
    if type(data) ~= "table" or data.v ~= VERSION or type(data.sections) ~= "table" then return nil end
    local found = false
    for id, d in pairs(data.sections) do
        local s = byId[id]
        if not s then
            data.sections[id] = nil
        else
            if type(d) ~= "table" or not s.Check(d) then return nil end
            found = true
        end
    end
    return found and data or nil
end

-- Applies the sections; returns the summary and everything that was not possible.
local function ApplySections(sections, sameClass)
    local done, missing = {}, {}
    for _, s in ipairs(mod.sections) do
        local d = sections[s.id]
        if d then
            local ok, summary, lacks = pcall(s.Apply, d, sameClass)
            if ok then
                done[#done + 1] = summary
                for _, text in ipairs(lacks or {}) do missing[#missing + 1] = text end
            else
                M:Debug("%s: %s", s.id, tostring(summary))
                done[#done + 1] = s.title .. " failed"
            end
        end
    end
    return table.concat(done, "; "), missing
end

-- Keeps what is there for undo, applies, and says it in chat.
ApplyHere = function(from, data)
    local sameClass = data.class == MyClass()
    local old = {}
    for _, s in ipairs(mod.sections) do
        local d = data.sections[s.id]
        if d then
            local ok, before = pcall(s.Snapshot, d, sameClass)
            if ok then old[s.id] = before end
        end
    end
    M.store.undo = M.store.undo or {}
    M.store.undo[MMT.PlayerFull()] = next(old) and { from = from, sections = old } or nil

    local summary, missing = ApplySections(data.sections, sameClass)
    MMT.Print("Layout from %s: %s. Undo: /mmtlayout undo", MMT.ShownName(from), (summary:gsub("|", "||")))
    if #missing > 0 then MMT.Print("Not possible here: %s.", table.concat(missing, ", ")) end
    return summary, missing
end

local function Apply(t)
    local summary, missing = ApplyHere(t.key, t.data)
    local text = summary
    if #missing > 0 then
        local long = ("%s; not possible: %s"):format(summary, mod.ShortList(missing, 4))
        text = #long <= MAX_ANSWER and long or ("%s; %d not possible"):format(summary, #missing)
    end
    Answer(t, "DONE", text)
    MMT.RefreshConfig()
end

local function RunQueue()
    while queue[1] and not InCombatLockdown() do Apply(table.remove(queue, 1)) end
end

local function Accept(t)
    queue[#queue + 1] = t
    if InCombatLockdown() then
        Answer(t, "WAIT", "in combat, applies afterwards")
    else
        RunQueue()
    end
end

local function OnLayout(key, sender, id, body)
    local t = { key = key, sender = sender, id = id, data = Read(body) }
    if not t.data then
        M:Debug("unreadable layout from %s", tostring(key))
        Answer(t, "BAD")
        return
    end
    if M.db.accept ~= "ASK" then Accept(t) return end

    local titles = {}
    for _, s in ipairs(mod.sections) do
        if t.data.sections[s.id] then titles[#titles + 1] = s.title end
    end
    Answer(t, "WAIT", "asking there")
    MMT.UI.Confirm(("%s sends you: %s.\n\nThey replace the ones on this character."):format(
        MMT.ShownName(key), MMT.AndList(titles)),
        "Apply", function() Accept(t) end, "Decline", function() Answer(t, "DECLINED") end)
end

M:Listen("TEAM_MESSAGE", function(key, sender, text)
    local id, rest = text:match("^TLS:(%d+):(.*)$")
    if id then OnLayout(key, sender, id, rest) return end
    local aid, status, detail = text:match("^TLA:(%d+):(%u+):(.*)$")
    if aid then OnAnswer(key, aid, status, detail) end
end)
M:On("PLAYER_REGEN_ENABLED", RunQueue)
M.OnEnable = function() mod.PrepareSetups() end
M.OnProfileChanged = function() mod.PrepareSetups() end   -- also after a sync
M.OnDisable = function()
    wipe(queue)
    mod.HideEditor()
end

---------------------------------------------------------------------------
-- Undo: one step, per character
---------------------------------------------------------------------------
function mod.UndoData()
    return M.store and M.store.undo and M.store.undo[MMT.PlayerFull()]
end

function mod.Undo()
    if not M.enabled then return end
    if InCombatLockdown() then MMT.Print("Layouts: not in combat.") return end
    local undo = mod.UndoData()
    if not undo then MMT.Print("Layouts: nothing to undo on this character.") return end
    M.store.undo[MMT.PlayerFull()] = nil
    local summary, missing = ApplySections(undo.sections, true)
    MMT.Print("Layouts: back to before %s's layout: %s.", MMT.ShownName(undo.from), summary)
    if #missing > 0 then MMT.Print("Not possible: %s.", table.concat(missing, ", ")) end
    MMT.RefreshConfig()
end

---------------------------------------------------------------------------
-- Shared by the sections: spells and macros of this character
---------------------------------------------------------------------------
local function Known(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown and MMT.Safe(C_SpellBook.IsSpellKnown, id) then return true end
    if IsPlayerSpell and MMT.Safe(IsPlayerSpell, id) then return true end
    return IsSpellKnown and MMT.Safe(IsSpellKnown, id) and true or false
end

-- Every rank has its own spell ID. The ID itself when this character knows it,
-- else the rank it knows of the same spell (looked up by name, the game gives
-- the one in the spellbook); nil: it doesn't know the spell.
function mod.KnownSpell(id)
    if Known(id) then return id end
    local name = C_Spell.GetSpellName(id)
    local info = name and C_Spell.GetSpellInfo(name)
    local own = info and info.spellID
    if own and own ~= id and Known(own) then return own end
end

-- the highest rank this character knows of the spell; nil: none
function mod.HighestRank(id)
    local name = C_Spell.GetSpellName(id)
    local info = name and C_Spell.GetSpellInfo(name)
    if info and info.spellID and Known(info.spellID) then return info.spellID end
    return mod.KnownSpell(id)
end

function mod.SpellText(id) return C_Spell.GetSpellName(id) or ("spell " .. id) end

-- a macro's name on buttons and in the list: the Macros module leaves the
-- prefix off its own
function mod.MacroLabel(name)
    return MMT.MacroLabel and MMT.MacroLabel(name) or name
end

function mod.MacroIndex(name)
    local index = GetMacroIndexByName(name)
    return index and index ~= 0 and index or nil
end

SLASH_MMTLAYOUTS1 = "/mmtlayout"
SlashCmdList.MMTLAYOUTS = function(msg)
    if not M.enabled then MMT.Print("Layouts: the module is switched off (/mmt > Modules).") return end
    local cmd, arg = MMT.Trim(msg):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "" then
        MMT.ToggleConfig("mod:Layouts")
    elseif cmd == "send" then
        if arg ~= "" then
            local name = mod.FindScenario(arg)
            if not name then
                MMT.Print("Layouts: no such scenario. There are: %s.", table.concat(mod.ScenarioNames(), ", "))
                return
            end
            mod.SelectScenario(name)
        end
        mod.Send()
    elseif cmd == "edit" then mod.ToggleEditor()
    elseif cmd == "undo" then mod.Undo()
    else
        MMT.Print("/mmtlayout - settings; /mmtlayout send [scenario] - send to the team; /mmtlayout edit - build setups; /mmtlayout undo - undo the last one here")
    end
end
