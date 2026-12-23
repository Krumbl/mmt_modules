-- MMT Macros: which entry a character gets, and its text with the names in.
-- Nothing here touches the game's macros (Write.lua does).

local _, mod = ...
local MMT = MMT
local M = mod.M

-- for a macro with no entry for this class, spec or zone: holds its place on the
-- bars, so they can be the same on the whole team
local PLACEHOLDER = "#showtooltip"

---------------------------------------------------------------------------
-- Zone: "dungeon" (party and raid instances) or "world"
---------------------------------------------------------------------------
function mod.ZoneHere()
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid") and "dungeon" or "world"
end

-- the zone the macros are for: the mode, or on auto where the character is
function mod.Zone()
    local mode = M.db and M.db.zoneMode or "auto"
    return mode == "auto" and mod.ZoneHere() or mode
end

---------------------------------------------------------------------------
-- Which entry: spec before class before neither, then this zone before any zone
---------------------------------------------------------------------------
local function Rank(e, class, spec, zone)
    if e.class and e.class ~= class then return nil end
    if e.spec and e.spec ~= spec then return nil end
    if e.zone and e.zone ~= zone then return nil end
    return (e.spec and 4 or 0) + (e.class and 2 or 0) + (e.zone and 1 or 0)
end

-- returns { { name, body, icon, account, set, entry }, ... } in file order
-- (entry nil: nothing for this character), and a list of problems
-- between entries
function mod.Choose()
    local _, class = UnitClass("player")
    local spec, zone = mod.Spec(), mod.Zone()
    local list, byName, seen, problems = {}, {}, {}, {}
    for _, set in ipairs(mod.sets) do
        if mod.IsSetOn(set.name) then
            for _, e in ipairs(set.entries) do
                local r = byName[e.name]
                if not r then
                    r = { name = e.name, body = PLACEHOLDER, account = e.account, set = set.name, rank = -1 }
                    byName[e.name] = r
                    list[#list + 1] = r
                end
                local id = ("%s|%s|%s|%s"):format(e.name, e.class or "", e.spec or "", e.zone or "")
                if seen[id] then
                    problems[#problems + 1] = seen[id] == set.name
                        and ("%s: twice for the same class, spec and zone in %s, the first is used"):format(e.name, set.name)
                        or ("%s: in both %s and %s, the first is used"):format(e.name, seen[id], set.name)
                elseif e.account ~= r.account then
                    problems[#problems + 1] = ("%s: \"account\" must be the same on all its entries (%s)"):format(e.name, set.name)
                else
                    seen[id] = set.name
                    local rank = Rank(e, class, spec, zone)
                    if rank and rank > r.rank then
                        r.rank, r.entry, r.body, r.icon, r.set = rank, e, mod.Body(e), e.icon, set.name
                    end
                end
            end
        end
    end
    return list, problems
end

---------------------------------------------------------------------------
-- Variables. {leader}, {team1}, {team2}, ... and {notLeader} are filled in
-- here, {FTL} and {FOLLOW} by the core. {leader} is the name {FTL} stands for,
-- but its lines stay on the leader itself.
---------------------------------------------------------------------------
-- The team members who are here, in team order: this character and those online or
-- in the group. {team1}, {team2}, ... count only these, so one profile can hold
-- several teams on the same accounts (only one of them is online at a time).
function mod.Present()
    local list = {}
    for _, key in ipairs(MMT.SortedMembers()) do
        if MMT.IsSelf(key) or MMT.IsOnline(key) or MMT.UnitForMember(key) then list[#list + 1] = key end
    end
    return list
end

-- returns the text, or nil and what's wrong
function mod.Fill(body)
    local members = mod.Present()
    local leader = MMT.FTLLeader()   -- nil: none known yet, lines about it are left out
    local lines = {}
    for line in (body .. "\n"):gmatch("(.-)\n") do
        local keep = true
        line = line:gsub("{notLeader}", function()
            if not leader or MMT.IsSelf(leader) then keep = false end
            return ""
        end)
        line = line:gsub("{leader}", function()
            if not leader then keep = false end
            return leader and MMT.FTLName() or ""
        end)
        line = line:gsub("{team(%d+)}", function(slot)
            local key = members[tonumber(slot)]
            if not key then keep = false return "" end
            return MMT.RealName(key)   -- the game needs the real name, whatever the privacy setting
        end)
        if keep then lines[#lines + 1] = line end
    end
    local text, cut = MMT.FTLResolve(mod.DropUnknown(table.concat(lines, "\n")))   -- Known.lua
    if cut then return nil, ("longer than %d characters with the names filled in"):format(mod.MAX_BODY) end
    if text:find("{FTL}", 1, true) or text:find("{FOLLOW}", 1, true) then
        return nil, "this MMT doesn't know {FOLLOW} yet: update MMT"
    end
    if text == "" then text = PLACEHOLDER end
    return text
end
