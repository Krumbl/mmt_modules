-- Party Watch: the recent abilities of one member, a row of spell icons
-- beside its frame. The newest sits next to the frame (gold edge); each new
-- one pushes the others one step out, sliding. An icon holds, then fades
-- over the "Fade after" time; past "Icons shown" it slides out and goes.
-- A red cross marks a cast someone interrupted. Mouseover: the spell
-- tooltip and how long ago; Shift-click: onto the ignore list.

local _, mod = ...
local MMT = MMT
local M = mod.M

local Act = {}
mod.Activity = Act

local CROSS = "Interface\\RaidFrame\\ReadyCheck-NotReady"

-- direction: where the row grows from the anchor, and how an icon steps
local DIRS = {
    LEFT  = { point = "RIGHT",      rel = "LEFT",        dx = -1, dy = 0 },
    RIGHT = { point = "LEFT",       rel = "RIGHT",       dx = 1,  dy = 0 },
    UP    = { point = "BOTTOMLEFT", rel = "TOPLEFT",     dx = 0,  dy = 1 },
    DOWN  = { point = "TOPLEFT",    rel = "BOTTOMLEFT",  dx = 0,  dy = -1 },
}

local function ShowTip(icon)
    local e = icon.entry
    if not e then return end
    GameTooltip:SetOwner(icon, "ANCHOR_TOP")
    local ok = mod.Has(e.spellID) and pcall(GameTooltip.SetSpellByID, GameTooltip, e.spellID)
    if not ok then pcall(GameTooltip.AddLine, GameTooltip, e.name or "?") end
    GameTooltip:AddLine(("%s, %.0f s ago%s"):format(e.who or "?", GetTime() - e.born, e.cut and " (interrupted)" or ""),
        0.62, 0.62, 0.62)
    GameTooltip:AddLine("Shift-click: never show this spell", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function NewIcon(s)
    local b = CreateFrame("Button", nil, s)
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetAllPoints()
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("TOPLEFT", 1, -1)
    b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cross = b:CreateTexture(nil, "OVERLAY")
    b.cross:SetAllPoints()
    b.cross:SetTexture(CROSS)
    b:SetScript("OnEnter", ShowTip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if not IsShiftKeyDown() or not self.entry then return end
        local name = mod.Plain(self.entry.name)
        if not name then MMT.Print("Party Watch: the spell's name is hidden in combat, try again after.") return end
        mod.AddIgnored(name, self.entry.texture)
    end)
    return b
end

local function Free(s, e)
    e.icon:Hide()
    e.icon.entry = nil
    table.insert(s.pool, e.icon)
end

local function Clear(s)
    for i = #s.entries, 1, -1 do Free(s, s.entries[i]) s.entries[i] = nil end
    s:SetScript("OnUpdate", nil)
end

local function OnUpdate(s, dt)
    local db = M.db
    local now = GetTime()
    local step = db.actSize + db.actSpacing
    local speed = db.actSlide > 0 and dt / db.actSlide or 100
    local d = DIRS[db.actDirection] or DIRS.LEFT
    local fade, count = db.actFade, db.actCount
    for i = #s.entries, 1, -1 do
        local e = s.entries[i]
        local target = i - 1
        if e.pos < target then e.pos = math.min(target, e.pos + speed)
        elseif e.pos > target then e.pos = math.max(target, e.pos - speed) end
        local age = now - e.born
        local a = 1
        if fade > 0 then
            local hold = fade * 0.4
            if age > hold then a = 1 - (age - hold) / (fade - hold) end
        end
        if e.pos < 0 then a = a * (1 + e.pos) end                         -- sliding in
        if e.pos > count - 1 then a = a * math.max(0, count - e.pos) end  -- sliding out
        if e.kill or a <= 0 or (fade > 0 and age >= fade) or i > count + 1 or e.pos >= count then
            Free(s, e)
            table.remove(s.entries, i)
        else
            local off = e.pos * step
            e.icon:ClearAllPoints()
            e.icon:SetPoint(d.point, s, d.point, d.dx * off, d.dy * off)
            e.icon:SetAlpha(math.max(0, math.min(1, a)))
            if i == 1 then e.icon.edge:SetColorTexture(1, 0.82, 0.29, 1) else e.icon.edge:SetColorTexture(0, 0, 0, 1) end
        end
    end
    if #s.entries == 0 then s:SetScript("OnUpdate", nil) end
end

function Act.New(unit)
    local s = CreateFrame("Frame", "MMTPartyWatchActivity_" .. unit, UIParent)
    s.unit = unit
    s.entries, s.pool = {}, {}
    s:SetSize(1, 1)
    s:Hide()
    return s
end

function Act.Place(s, anchor)
    s.anchor = anchor
    local db = M.db
    if not anchor or not db.actShow then Clear(s) s:Hide() return end
    local d = DIRS[db.actDirection] or DIRS.LEFT
    s:ClearAllPoints()
    s:SetSize(db.actSize, db.actSize)
    s:SetPoint(d.point, anchor, d.rel, db.actX, db.actY)
    mod.Cast.Layer(s, anchor)   -- a strata above the party frame (see Cast.Layer)
    for _, e in ipairs(s.entries) do
        e.icon:SetSize(db.actSize, db.actSize)
        e.icon:EnableMouse(db.actTooltips)
    end
    s:Show()
    if #s.entries > 0 then s:SetScript("OnUpdate", OnUpdate) end
end

-- a new ability: spellID may be secret (then the icon still shows, the
-- ignore list can't be checked). texture / name: test mode.
function Act.Add(s, spellID, cut, texture, name)
    local db = M.db
    if not s.anchor or not db.actShow then return end
    if db.actCombatOnly and not InCombatLockdown() then return end
    if cut and not db.actMarkInterrupt then return end
    -- spellID, name and texture may be secret: only mod.Has / mod.Plain look at them
    if not mod.Has(name) then name = mod.SpellName(spellID) end
    if mod.Ignored(spellID, name) then return end
    if not mod.Has(texture) then texture = mod.SpellTexture(spellID) end
    if not mod.Has(texture) then
        M:Debug("activity %s: no icon for spell %s", tostring(s.unit), mod.IsSecret(spellID) and "(secret)" or tostring(spellID))
        return
    end

    local icon = table.remove(s.pool) or NewIcon(s)
    icon:SetSize(db.actSize, db.actSize)
    icon:EnableMouse(db.actTooltips)
    pcall(icon.tex.SetTexture, icon.tex, texture)
    icon.cross:SetShown(cut and true or false)
    local key = mod.KeyOf(s.unit)
    local e = { icon = icon, born = GetTime(), pos = -0.99, cut = cut, spellID = spellID, name = name, texture = texture,
        who = key and MMT.ShownName(key) or mod.Plain((UnitName(s.unit))) }
    -- hidden spell (a party member's cast-time spell): the caster's Party Watch
    -- names it a moment later (Act.Resolve)
    -- (an interrupted cast never finished: the caster sends nothing for it)
    e.unresolved = (mod.IsSecret(spellID) and not cut) or nil
    icon.entry = e
    icon:SetAlpha(0)
    icon:Show()
    table.insert(s.entries, 1, e)
    s:SetScript("OnUpdate", OnUpdate)
end

-- the caster told us the ID of a cast-time spell it finished: the oldest
-- hidden icon of the last seconds is that spell. Ignored: the icon goes;
-- else it gets its name and tooltip. False when no icon waited for it.
function Act.Resolve(s, spellID)
    local now = GetTime()
    for i = #s.entries, 1, -1 do
        local e = s.entries[i]
        if e.unresolved and now - e.born < 4 then
            e.unresolved = nil
            e.spellID = spellID
            e.name = mod.SpellName(spellID)
            if mod.Ignored(spellID, e.name) then
                e.kill = true
                s:SetScript("OnUpdate", OnUpdate)
            end
            return true
        end
    end
    return false
end
