-- MMT Macros: macros edited in the game. An addon can't write to the file, so
-- an edit is kept in the settings (a sync sends it too), on top of the file:
--   M.db.edits[id] = { body = the edited text, base = the file's text it was made from }
--
-- When the file's text is no longer the base, the file was changed after the
-- edit. M.db.fileWins says which of the two is used then. The edit stays
-- stored either way, so it can be taken back.
--
-- Macros made in the game are in M.db.own, with the fields of an entry in the
-- file. They are a set of their own, so everything else treats them alike.
-- They all go on the General tab, which has room for far more than a
-- character's 18.

local _, mod = ...
local MMT = MMT
local M = mod.M

-- what an edit belongs to: one entry of one set
function mod.EntryId(setName, e)
    return ("%s|%s|%s|%s|%s"):format(setName, e.name, e.class or "", e.spec or "", e.zone or "")
end

local function Edit(e)
    local edits = M.db and M.db.edits
    return edits and edits[e.id]
end

-- The text of an entry as it is used, and its state:
--   nil         the file's, never edited
--   "edited"    the edit
--   "kept"      the edit, although the file has changed since
--   "replaced"  the file's, because it has changed since the edit
function mod.Body(e)
    if e.own then return e.body end
    local edit = Edit(e)
    if not edit or edit.body == e.body then return e.body end
    if edit.base == e.body then return edit.body, "edited" end
    if M.db.fileWins then return e.body, "replaced" end
    return edit.body, "kept"
end

-- saving the file's own text takes the edit away
function mod.SaveEdit(e, text)
    local body = mod.CleanBody(text)
    if e.own then
        e.own.body = body
        mod.LoadOwn()
        return
    end
    M.db.edits[e.id] = body ~= e.body and { body = body, base = e.body } or nil
end

function mod.DropEdit(e) M.db.edits[e.id] = nil end

-- uses a replaced edit again, until the file's text changes once more
function mod.RestoreEdit(e)
    local edit = Edit(e)
    if edit then edit.base = e.body end
end

function mod.SetFileWins(on)
    M.db.fileWins = on and true or false
    mod.LoadOwn()
    mod.Schedule()
end

---------------------------------------------------------------------------
-- Macros made in the game
---------------------------------------------------------------------------
mod.OWN_SET = "Made in game"
mod.ownProblems = {}

-- Builds their set again from the settings: at login, after a change, a
-- profile switch or a sync. Of two entries for the same class, spec and zone
-- the first set's is used, so its place follows the setting for edits.
function mod.LoadOwn()
    for i = #mod.sets, 1, -1 do
        if mod.sets[i].own then table.remove(mod.sets, i) end
    end
    mod.ownProblems = {}
    local set = { name = mod.OWN_SET, own = true, entries = {} }
    for i, stored in ipairs(M.db.own) do
        local e, problem = mod.Check(stored)
        if e then
            e.account = true
            e.own = stored
            e.id = mod.EntryId(set.name, e)
            set.entries[#set.entries + 1] = e
        else
            mod.ownProblems[#mod.ownProblems + 1] = ("%s (%s): %s"):format(
                type(stored) == "table" and tostring(stored.name) or ("entry " .. i), set.name, problem)
        end
    end
    table.insert(mod.sets, M.db.fileWins and #mod.sets + 1 or 1, set)
end

-- Makes a macro, or changes the one of entry e (its text and icon stay).
-- fields: name (the prefix is added), class, spec and zone (nil for any), and
-- for a new one body and icon. Returns its id, or nil and what's wrong.
function mod.SaveOwn(fields, e)
    local old
    if e then
        for _, s in ipairs(M.db.own) do if s == e.own then old = s end end
        if not old then return nil, "This macro is no longer there." end   -- a sync came in between
    end
    local name = MMT.Trim(fields.name)
    if name:sub(1, #mod.PREFIX) == mod.PREFIX then name = name:sub(#mod.PREFIX + 1) end
    if name == "" then return nil, "Give the macro a name." end
    local stored = { name = mod.PREFIX .. name, class = fields.class, spec = fields.spec, zone = fields.zone,
        body = old and old.body or fields.body or "#showtooltip", icon = (old or fields).icon }
    local new, problem = mod.Check(stored)
    if not new then return nil, problem end
    for _, set in ipairs(mod.sets) do
        for _, other in ipairs(set.entries) do
            if other.name == new.name and not (old and other.own == old) then
                if other.class == new.class and other.spec == new.spec and other.zone == new.zone then
                    return nil, ("There is one with this name, class, spec and zone already (%s)."):format(set.name)
                elseif not other.account then
                    return nil, ("%s is on the character tab (%s): take another name."):format(new.name, set.name)
                end
            end
        end
    end
    if old then
        old.name, old.class, old.spec, old.zone = stored.name, stored.class, stored.spec, stored.zone
    else
        M.db.own[#M.db.own + 1] = stored
    end
    mod.LoadOwn()
    return mod.EntryId(mod.OWN_SET, new)
end

function mod.DeleteOwn(e)
    for i = #M.db.own, 1, -1 do
        if M.db.own[i] == e.own then table.remove(M.db.own, i) end
    end
    mod.LoadOwn()
end

-- says once per change of the file which edits it replaced
function mod.TellReplaced()
    M.store.told = M.store.told or {}
    local told, names = M.store.told, {}
    for _, set in ipairs(mod.sets) do
        for _, e in ipairs(set.entries) do
            local _, state = mod.Body(e)
            if state == "replaced" and told[e.id] ~= e.body then
                told[e.id] = e.body
                names[#names + 1] = e.name
            end
        end
    end
    if #names > 0 then
        MMT.Print("Macros: the file has a newer text than your edit of %s, so the file's is used. /mmtmacros show can bring the edit back.",
            table.concat(names, ", "))
    end
end
