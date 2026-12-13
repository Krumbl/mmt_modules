-- MMT Macros: the character's spec, by its talents.
--
-- This client has classic talent trees but one "specialization" per class, so
-- the game can't be asked. Its three trees are one trait tree with the trees
-- side by side: the points are counted per third of its width (from Krumbs,
-- checked in game there). The tree with the most points is the spec.

local _, mod = ...

-- by class, in the order of the talent trees
mod.SPECS = {
    WARRIOR = { "Arms", "Fury", "Protection" },
    PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER = { "Beast Mastery", "Marksmanship", "Survival" },
    ROGUE = { "Assassination", "Combat", "Subtlety" },
    PRIEST = { "Discipline", "Holy", "Shadow" },
    SHAMAN = { "Elemental", "Enhancement", "Restoration" },
    MAGE = { "Arcane", "Fire", "Frost" },
    WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID = { "Balance", "Feral", "Restoration" },
}

-- points per tree, or nil
local function TreePoints()
    if not (C_ClassTalents and C_Traits) then return nil end
    local configID = C_ClassTalents.GetActiveConfigID()
    local config = configID and C_Traits.GetConfigInfo(configID)
    local treeID = config and config.treeIDs and config.treeIDs[1]
    if not treeID then return nil end
    local nodes, minX, maxX = {}, nil, nil
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
        local n = C_Traits.GetNodeInfo(configID, nodeID)
        if n and n.posX then
            nodes[#nodes + 1] = n
            minX = math.min(minX or n.posX, n.posX)
            maxX = math.max(maxX or n.posX, n.posX)
        end
    end
    if not minX or maxX <= minX then return nil end
    local points, width = { 0, 0, 0 }, (maxX - minX) / 3
    for _, n in ipairs(nodes) do
        local tree = math.min(3, math.floor((n.posX - minX) / width) + 1)
        points[tree] = points[tree] + (n.ranksPurchased or 0)
    end
    return points
end

-- the spec's name, or nil: no points spent, or two trees have the most
function mod.Spec()
    local _, class = UnitClass("player")
    local names, points = mod.SPECS[class], TreePoints()
    if not (names and points) then return nil end
    local best, tree = 0, nil
    for i, p in ipairs(points) do
        if p > best then best, tree = p, i
        elseif p == best then tree = nil end
    end
    return tree and names[tree]
end
