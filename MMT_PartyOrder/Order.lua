-- Party Order: moves Blizzard's party frames.
--
-- A pass first puts Blizzard's own anchors back (the frames may be anchored
-- to each other), reads the places the frames have then, and hands those
-- places out in slot order. Each moved frame is anchored to its parent.
--
-- The frames are protected: they move only outside combat. Blizzard's layout
-- and sort functions are never called and nothing is written on its frames,
-- so its own code shouldn't pick up our taint.

local _, mod = ...
local MMT = MMT
local M = mod.M

local native = {}    -- [frame] = Blizzard's anchors, a list of SetPoint arguments
local moved = {}     -- [frame] = true: stands where we put it
local ours = false   -- our own SetPoint / ClearAllPoints is running
local pending = false
local status = "not run yet"

---------------------------------------------------------------------------
-- Blizzard's anchors: read once, then kept current through hooks
---------------------------------------------------------------------------
local function SavePoint(frame, ...)
    local list, arg = native[frame], { n = select("#", ...), ... }
    for i, a in ipairs(list) do
        if a[1] == arg[1] then list[i] = arg return end   -- the same point again replaces it
    end
    list[#list + 1] = arg
end

local function Watch(frame)
    if native[frame] then return end
    native[frame] = {}
    for i = 1, frame:GetNumPoints() do SavePoint(frame, frame:GetPoint(i)) end
    hooksecurefunc(frame, "ClearAllPoints", function(self)
        if ours then return end
        native[self] = {}
        moved[self] = nil
        mod.Queue()
    end)
    hooksecurefunc(frame, "SetPoint", function(self, ...)
        if ours then return end
        SavePoint(self, ...)
        mod.Queue()
    end)
end

local function Restore()
    for frame in pairs(moved) do
        frame:ClearAllPoints()
        for _, a in ipairs(native[frame]) do frame:SetPoint(unpack(a, 1, a.n)) end
    end
    wipe(moved)
end

---------------------------------------------------------------------------
-- The frames and their places
---------------------------------------------------------------------------
local function Visible(f) return f and f:IsVisible() and true or false end

local function UnitOf(f)
    local unit = f.unit or f:GetAttribute("unit")
    if MMT.IsSecret(unit) or type(unit) ~= "string" then return nil end
    return unit
end

-- raid-style frames when they show, else the portrait ones
local function Frames()
    local list = {}
    for i = 1, 5 do list[#list + 1] = _G["CompactPartyFrameMember" .. i] end
    for _, f in ipairs(list) do if Visible(f) then return list, "raid-style" end end
    list = {}
    local party = _G.PartyFrame
    for i = 1, 4 do list[#list + 1] = type(party) == "table" and party["MemberFrame" .. i] or nil end
    return list, "portrait"
end

-- where a frame stands: its parent and the offset from the parent's top left, or nil
local function Place(f)
    local parent = f:GetParent()
    if not parent then return nil end
    local x, y, px, py = f:GetLeft(), f:GetTop(), parent:GetLeft(), parent:GetTop()
    local s, ps = f:GetEffectiveScale(), parent:GetEffectiveScale()
    for _, v in ipairs({ x or false, y or false, px or false, py or false, s or false, ps or false }) do
        if MMT.IsSecret(v) or type(v) ~= "number" then return nil end
    end
    return { parent = parent, x = x - px * ps / s, y = y - py * ps / s }
end

local function Put(f, place)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", place.parent, "TOPLEFT", place.x, place.y)
    moved[f] = true
end

local function Arrange()
    Restore()
    if not M.enabled then return "off" end
    if IsInRaid() or not IsInGroup() then return "no party" end

    local frames, style = Frames()
    local shown, hidden, places = {}, {}, {}
    for i, f in ipairs(frames) do
        Watch(f)
        local place = Place(f)
        local unit = Visible(f) and UnitOf(f)
        if unit then
            if not place then return style .. ": no position for frame " .. i end
            shown[#shown + 1] = { frame = f, index = i, unit = unit, slot = mod.Slot(unit) }
            places[#places + 1] = place
        elseif place then
            hidden[#hidden + 1] = { frame = f, place = place }
        end
    end
    if #shown == 0 then return style .. ": no frames shown" end

    -- top to bottom, then left to right (half a unit: rounding)
    table.sort(places, function(a, b)
        local ay, by = math.floor(a.y + 0.5), math.floor(b.y + 0.5)
        if ay ~= by then return ay > by end
        return a.x < b.x
    end)
    table.sort(shown, function(a, b)
        if a.slot ~= b.slot then return a.slot < b.slot end
        return a.index < b.index
    end)

    -- hidden frames too: one that shows up in combat is at its own place then,
    -- not below a frame that we moved
    for _, h in ipairs(hidden) do Put(h.frame, h.place) end
    local names = {}
    for i, s in ipairs(shown) do
        Put(s.frame, places[i])
        names[i] = ("%s (slot %s)"):format(s.unit, s.slot == 1000 and "-" or tostring(s.slot))
    end
    return style .. ": " .. table.concat(names, ", ")
end

---------------------------------------------------------------------------
-- When: many changes in a row lead to one pass, after combat and Edit Mode
---------------------------------------------------------------------------
local function EditModeOpen()
    local e = _G.EditModeManagerFrame
    return e and e:IsShown() and true or false
end

function mod.Apply()
    if InCombatLockdown() or EditModeOpen() then pending = true return end
    pending = false
    ours = true
    local ok, result = pcall(Arrange)
    ours = false
    result = tostring(result)
    if not ok then result = "error: " .. result end
    if result ~= status then
        status = result
        M:Debug("%s", status)
    end
end

-- Blizzard laying the frames out again and again in answer to ours: stop for
-- now, the next roster or team change tries again
local MAX, SPAN = 15, 5   -- passes, seconds
local count, since = 0, 0

local queued = false
function mod.Queue(delay)
    if queued or not M.enabled then return end
    queued = true
    C_Timer.After(delay or 0.05, function()
        queued = false
        local now = GetTime()
        if now - since > SPAN then count, since = 0, now end
        count = count + 1
        if count > MAX then
            if count == MAX + 1 then M:Debug("the frames keep being laid out again: paused") end
            return
        end
        mod.Apply()
    end)
end

local function Changed()
    count = 0
    mod.Queue(0.3)
end

M.OnEnable = function() Changed() end
M.OnDisable = function() mod.Apply() end   -- puts Blizzard's anchors back

M:On("GROUP_ROSTER_UPDATE", function() mod.ForgetUnits() Changed() end)
M:On("PLAYER_ENTERING_WORLD", Changed)
M:On("UNIT_NAME_UPDATE", function(unit)
    if not MMT.IsSecret(unit) and type(unit) == "string" and (unit == "player" or unit:match("^party%d$")) then Changed() end
end)
M:Listen("TEAM_CHANGED", function() mod.ForgetUnits() Changed() end)
M:Listen("PROFILE_CHANGED", Changed)
M:Listen("LOGIN", Changed)

-- also while the module is off: switched off in combat, the frames go back after it
local function Resume() if pending then mod.Apply() end end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", Resume)
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Exit", function()
        C_Timer.After(0.1, Resume)
        mod.Queue(0.3)
    end, mod)
end

M.Report = function(_, add)
    add(("party order: %s, pending=%s, passes=%d"):format(status, tostring(pending), count))
end
