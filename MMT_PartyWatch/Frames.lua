-- Party Watch: which frame each unit's cast bar and activity row sit on,
-- the free-standing column for units without one, the cast events, and the
-- test mode.
--
-- A unit's frame, by the "Attach to" setting:
--   AUTO      HUF's party frames (HUF.Group.buttons), else Blizzard's
--   HUF       HUF's party frames only
--   BLIZZARD  CompactPartyFrame members, PartyFrame.MemberFrameN, PartyMemberFrameN
--   FREE      none
-- The player also takes its own unit frame (HUF's or PlayerFrame) when the
-- party frames leave it out. Anything without a frame goes to the free
-- column, in team order. Our frames are plain frames anchored to the party
-- frames, so they can move in combat too.

local _, mod = ...
local MMT = MMT
local M = mod.M

local widgets = {}   -- [unit] = { cast = cast bar, act = activity row, anchor = frame }
mod.widgets = widgets

local function Widget(unit)
    local w = widgets[unit]
    if not w then
        w = { cast = mod.Cast.New(unit), act = mod.Activity.New(unit) }
        widgets[unit] = w
    end
    return w
end

local function Visible(f)
    return type(f) == "table" and f.IsVisible and f:IsVisible() and true or false
end

local function HUFFrame(unit)
    local H = _G.HUF
    if type(H) ~= "table" then return end
    local buttons = H.Group and H.Group.buttons
    if buttons then
        for _, b in pairs(buttons) do
            if Visible(b) and b:GetAttribute("unit") == unit then return b end
        end
    end
    if unit == "player" and H.singles and Visible(H.singles.player) then return H.singles.player end
end

local function BlizzardFrame(unit)
    for i = 1, 5 do
        local f = _G["CompactPartyFrameMember" .. i]
        if Visible(f) and (f.unit == unit or f.displayedUnit == unit) then return f end
    end
    local pf = _G.PartyFrame
    if type(pf) == "table" then
        for i = 1, 4 do
            local f = pf["MemberFrame" .. i]
            if Visible(f) and f.unit == unit then return f end
        end
    end
    local n = unit:match("^party(%d)$")
    local f = n and _G["PartyMemberFrame" .. n]
    if Visible(f) then return f end
    if unit == "player" and Visible(_G.PlayerFrame) then return _G.PlayerFrame end
end

local function FindFrame(unit)
    local how = M.db.attach
    if how == "FREE" then return nil end
    if how ~= "BLIZZARD" then
        local f = HUFFrame(unit)
        if f or how == "HUF" then return f end
    end
    return BlizzardFrame(unit)
end

-- on this client? The team windows setting (every client / lead client only), party only
if MMT.TeamWindow then MMT.TeamWindow("partywatch", "Party Watch bars") end   -- not in older MMTs: every client
function mod.ShownHere()
    if IsInRaid() then return false end
    return not MMT.ShowHere or MMT.ShowHere("partywatch")
end

---------------------------------------------------------------------------
-- The free-standing column: a slot with the name per unit, Shift + drag moves it
---------------------------------------------------------------------------
local column = CreateFrame("Frame", "MMTPartyWatchColumn", UIParent)
column:SetSize(150, 28)
column:SetClampedToScreen(true)
column:SetMovable(true)
column:Hide()
local slots = {}
local SLOT_W = 150

local function PlaceColumn()
    local p = M.db.point or M.defaults.point
    column:ClearAllPoints()
    column:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end
mod.PlaceColumn = PlaceColumn

local moving = false
local function StartMove()
    if M.db.locked or not IsShiftKeyDown() then return end
    moving = true
    column:StartMoving()
end
local function StopMove()
    if not moving then return end
    moving = false
    column:StopMovingOrSizing()
    local point, _, relPoint, x, y = column:GetPoint()
    M.db.point = { point, relPoint, math.floor(x + 0.5), math.floor(y + 0.5) }
end

local function SlotHeight()
    local db = M.db
    if db.castShow and db.castPosition == "FRAME" then return math.max(28, db.castHeight + 2 * db.castInset + 14) end
    return 28
end

local function Slot(i, unit)
    local s = slots[i]
    if not s then
        s = CreateFrame("Button", nil, column)
        local bg = s:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 0.55)
        s.name = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s.name:SetPoint("TOPLEFT", 5, -4)
        s:RegisterForDrag("LeftButton")
        s:RegisterForClicks("RightButtonUp")
        s:SetScript("OnDragStart", StartMove)
        s:SetScript("OnDragStop", StopMove)
        s:SetScript("OnClick", function() if IsShiftKeyDown() then MMT.ToggleConfig("mod:PartyWatch") end end)
        s:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Party Watch")
            GameTooltip:AddLine(M.db.locked and "Shift-right-click for settings" or "Shift-drag to move, Shift-right-click for settings",
                0.62, 0.62, 0.62, true)
            GameTooltip:Show()
        end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
        slots[i] = s
    end
    local db = M.db
    local h = SlotHeight()
    local gap = 6
    if db.castShow and db.castPosition ~= "FRAME" then gap = gap + db.castHeight + 2 end
    if db.actShow and (db.actDirection == "UP" or db.actDirection == "DOWN") then gap = gap + db.actSize + 4 end
    s:SetSize(SLOT_W, h)
    s:ClearAllPoints()
    local top = (db.castShow and db.castPosition == "ABOVE") and -(db.castHeight + 2) or 0
    s:SetPoint("TOPLEFT", column, "TOPLEFT", 0, top - (i - 1) * (h + gap))
    local key = mod.KeyOf(unit)
    s.name:SetText(key and MMT.ShownName(key) or mod.Plain((UnitName(unit))) or unit)
    s:Show()
    return s
end

---------------------------------------------------------------------------
-- Layout: every unit to its frame (again on roster, lead and setting changes)
---------------------------------------------------------------------------
function mod.Layout()
    if not M.db then return end
    local here = M.enabled and mod.ShownHere()
    local free = {}
    for _, unit in ipairs(mod.UNITS) do
        local w = Widget(unit)
        w.anchor = nil
        if here and mod.Wanted(unit) then
            w.anchor = FindFrame(unit)
            if not w.anchor then free[#free + 1] = unit end
        end
    end
    table.sort(free, function(a, b) return mod.Order(a) < mod.Order(b) end)
    if #free > 0 then PlaceColumn() end
    for i, unit in ipairs(free) do widgets[unit].anchor = Slot(i, unit) end
    for i = #free + 1, #slots do slots[i]:Hide() end
    column:SetShown(#free > 0)
    for _, w in pairs(widgets) do
        mod.Cast.Place(w.cast, w.anchor)
        mod.Activity.Place(w.act, w.anchor)
    end
end

-- many changes in a row (roster, login): one layout after them
local queued = false
function mod.QueueLayout(delay)
    if queued then return end
    queued = true
    C_Timer.After(delay or 0.3, function()
        queued = false
        mod.Layout()
    end)
end

---------------------------------------------------------------------------
-- Cast events of player and party1-4 (the combat log is reserved here)
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local EVENTS = { "UNIT_SPELLCAST_SUCCEEDED" }
for _, e in ipairs(mod.Cast.EVENTS) do EVENTS[#EVENTS + 1] = e end

local WasStarted   -- below, with the player's cast starts

local function OnCastEvent(event, unit, castGUID, spellID, interruptedBy)
    local w = widgets[unit]
    if not w or not w.anchor then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- instants hidden: the player's own spell gets its icon only if a cast or
        -- channel began with it (a moment later, as a channel's start may come after).
        -- Party members' instants never get here: the game sends no event for them.
        if unit == "player" and not M.db.actInstants then
            local t = GetTime()
            C_Timer.After(0.15, function()
                if WasStarted(castGUID, spellID, t) then mod.Activity.Add(w.act, spellID, false) end
            end)
            return
        end
        mod.Activity.Add(w.act, spellID, false)
        return
    end
    mod.Cast.OnEvent(w.cast, event, castGUID, spellID, interruptedBy)
    -- an interrupted cast: a crossed-out icon, as the bar shows "Interrupted" for it
    -- (a channel already got its icon at the start)
    if event == "UNIT_SPELLCAST_INTERRUPTED" then
        mod.Activity.Add(w.act, spellID, true)
    end
end

---------------------------------------------------------------------------
-- Own casts through the team. This client sends no cast events for a party
-- member's instant spells, and for its cast-time spells the spell is secret.
-- So each client sends the spells it finished, read on its own character
-- where they are plain:
--   TWI:<id>,c<id>,...   <id>: an instant (receivers add its icon)
--                        c<id>: a cast-time spell or channel (receivers already
--                        have its icon from the game event; the ID names it,
--                        and lets the ignore list remove it)
-- At most one message a second (MMT's send queue allows ~10 quick ones, then
-- one a second, shared with the core). The sender filters only auto attacks
-- (the ignore list is the receiver's), and instants when "Show instant
-- spells" is off. Nothing is sent in a messaging lockdown (see Locked).
---------------------------------------------------------------------------
local started = {}      -- recent casts / channels of the player: { guid, spellID, t }
local outbox = {}       -- spell IDs waiting to be sent
local flushAt = 0

-- messaging lockdown (boss encounter, Mythic+ run, PvP match): the core would
-- hold the message and send it when it ends, and the receivers would show
-- those casts as new. So they are dropped.
local function Locked() return MMT.CommLocked ~= nil and MMT.CommLocked() end

local function Flush()
    flushAt = 0
    if #outbox == 0 then return end
    if Locked() then wipe(outbox) return end
    local msg = "TWI:" .. table.concat(outbox, ",")
    wipe(outbox)
    if IsInGroup() and not IsInRaid() then MMT.SendToTeam(msg, true, "NORMAL") end
end

local function NoteStart(castGUID, spellID)
    table.insert(started, 1, { guid = mod.Plain(castGUID), id = mod.Plain(spellID), t = GetTime() })
    started[6] = nil
end

-- a cast or channel that began with this spell: not an instant
function WasStarted(castGUID, spellID, t)
    local guid, id = mod.Plain(castGUID), mod.Plain(spellID)
    for _, s in ipairs(started) do
        if guid and s.guid == guid then return true end
        if id and s.id == id and math.abs(s.t - t) < 0.5 then return true end   -- a channel
    end
    return false
end

local function PlayerSucceeded(castGUID, spellID)
    if not M.db.sendInstants or not IsInGroup() or IsInRaid() or Locked() then return end
    local id = mod.Plain(spellID)
    if not id or mod.Ignored(id) then return end   -- no name: only the auto attack IDs
    local t = GetTime()
    -- a moment later, so a channel's start (it may come after) is known
    C_Timer.After(0.15, function()
        local cast = WasStarted(castGUID, id, t)
        -- instants hidden here: not sent either (the team shares this setting)
        if not cast and not M.db.actInstants then return end
        outbox[#outbox + 1] = (cast and "c" or "") .. id
        if #outbox >= 12 then Flush() return end
        if flushAt == 0 then
            flushAt = t
            C_Timer.After(1, Flush)
        end
    end)
end

M:Listen("TEAM_MESSAGE", function(key, _, text)
    local list = text:match("^TWI:([c%d,]+)$")
    if not list or MMT.IsSelf(key) then return end
    for _, unit in ipairs(mod.UNITS) do
        local w = widgets[unit]
        if unit ~= "player" and w and w.anchor and mod.KeyOf(unit) == key then
            for cast, id in list:gmatch("(c?)(%d+)") do
                id = tonumber(id)
                if cast == "c" then mod.Activity.Resolve(w.act, id)
                elseif M.db.actInstants then mod.Activity.Add(w.act, id, false) end
            end
            return
        end
    end
end)

-- an error (e.g. a secret value compared) goes to the debug log, not lost silently
ev:SetScript("OnEvent", function(_, event, unit, ...)
    if type(unit) ~= "string" or not widgets[unit] then return end
    local castGUID, spellID = ...
    M:Debug("%s %s: spell %s, frame %s", event, unit, mod.IsSecret(spellID) and "(secret)" or tostring(spellID),
        widgets[unit].anchor and (widgets[unit].anchor:GetName() or "yes") or "none")
    if unit == "player" then
        if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
            NoteStart(castGUID, spellID)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local ok, err = pcall(PlayerSucceeded, castGUID, spellID)
            if not ok then M:Debug("send instant: %s", tostring(err)) end
        end
    end
    local ok, err = pcall(OnCastEvent, event, unit, ...)
    if not ok then M:Debug("%s %s: %s", event, unit, tostring(err)) end
end)

local function Register(on)
    for _, e in ipairs(EVENTS) do
        if on then
            local ok = pcall(ev.RegisterEvent, ev, e)
            if not ok then M:Debug("event %s not available", e) end
        else
            pcall(ev.UnregisterEvent, ev, e)
        end
    end
end

---------------------------------------------------------------------------
-- Test mode: made-up casts and abilities on every frame shown, for 20 s
---------------------------------------------------------------------------
local FAKE = {
    { "Greater Heal", "Spell_Holy_GreaterHeal", 2.5 },
    { "Flash Heal", "Spell_Holy_FlashHeal", 1.5 },
    { "Renew", "Spell_Holy_Renew", 0 },
    { "Frostbolt", "Spell_Frost_FrostBolt02", 2.5 },
    { "Fire Blast", "Spell_Fire_Fireball", 0 },
    { "Shadow Bolt", "Spell_Shadow_ShadowBolt", 2.5 },
    { "Drain Life", "Spell_Shadow_LifeDrain02", 4, true },
    { "Lightning Bolt", "Spell_Nature_Lightning", 2 },
    { "Thunder Clap", "Spell_Nature_ThunderClap", 0 },
    { "Arcane Missiles", "Spell_Nature_StarFall", 3, true },
}
-- each member's own class spells (name, icon, cast time, channel); other classes get the mix above
local FAKE_CLASS = {
    WARRIOR = {
        { "Heroic Strike", "Ability_Rogue_Ambush", 0 },
        { "Mortal Strike", "Ability_Warrior_SavageBlow", 0 },
        { "Thunder Clap", "Spell_Nature_ThunderClap", 0 },
        { "Shield Slam", "INV_Shield_05", 0 },
        { "Slam", "Ability_Warrior_DecisiveStrike", 1.5 },
        { "Battle Shout", "Ability_Warrior_BattleShout", 0 },
    },
    PALADIN = {
        { "Holy Light", "Spell_Holy_HolyBolt", 2.5 },
        { "Flash of Light", "Spell_Holy_FlashHeal", 1.5 },
        { "Judgement", "Spell_Holy_RighteousFury", 0 },
        { "Consecration", "Spell_Holy_InnerFire", 0 },
        { "Hammer of Justice", "Spell_Holy_SealOfMight", 0 },
    },
    HUNTER = {
        { "Aimed Shot", "INV_Spear_07", 3 },
        { "Steady Shot", "Ability_Hunter_SteadyShot", 1.5 },
        { "Arcane Shot", "Ability_ImpalingBolt", 0 },
        { "Multi-Shot", "Ability_UpgradeMoonGlaive", 0 },
        { "Serpent Sting", "Ability_Hunter_Quickshot", 0 },
    },
    ROGUE = {
        { "Sinister Strike", "Spell_Shadow_RitualOfSacrifice", 0 },
        { "Backstab", "Ability_BackStab", 0 },
        { "Eviscerate", "Ability_Rogue_Eviscerate", 0 },
        { "Slice and Dice", "Ability_Rogue_SliceDice", 0 },
        { "Kick", "Ability_Kick", 0 },
    },
    PRIEST = {
        { "Greater Heal", "Spell_Holy_GreaterHeal", 2.5 },
        { "Flash Heal", "Spell_Holy_FlashHeal", 1.5 },
        { "Renew", "Spell_Holy_Renew", 0 },
        { "Power Word: Shield", "Spell_Holy_PowerWordShield", 0 },
        { "Mind Blast", "Spell_Shadow_UnholyFrenzy", 1.5 },
        { "Mind Flay", "Spell_Shadow_SiphonMana", 3, true },
    },
    SHAMAN = {
        { "Lightning Bolt", "Spell_Nature_Lightning", 2 },
        { "Chain Lightning", "Spell_Nature_ChainLightning", 2 },
        { "Healing Wave", "Spell_Nature_MagicImmunity", 3 },
        { "Chain Heal", "Spell_Nature_HealingWaveGreater", 2.5 },
        { "Earth Shock", "Spell_Nature_EarthShock", 0 },
    },
    MAGE = {
        { "Frostbolt", "Spell_Frost_FrostBolt02", 2.5 },
        { "Fireball", "Spell_Fire_FlameBolt", 3 },
        { "Fire Blast", "Spell_Fire_Fireball", 0 },
        { "Frost Nova", "Spell_Frost_FrostNova", 0 },
        { "Arcane Missiles", "Spell_Nature_StarFall", 3, true },
        { "Blizzard", "Spell_Frost_IceStorm", 8, true },
    },
    WARLOCK = {
        { "Shadow Bolt", "Spell_Shadow_ShadowBolt", 2.5 },
        { "Immolate", "Spell_Fire_Immolation", 2 },
        { "Corruption", "Spell_Shadow_AbominationExplosion", 0 },
        { "Curse of Agony", "Spell_Shadow_CurseOfSargeras", 0 },
        { "Drain Life", "Spell_Shadow_LifeDrain02", 4, true },
    },
    DRUID = {
        { "Wrath", "Spell_Nature_AbolishMagic", 2 },
        { "Starfire", "Spell_Arcane_StarFire", 3 },
        { "Healing Touch", "Spell_Nature_HealingTouch", 3 },
        { "Rejuvenation", "Spell_Nature_Rejuvenation", 0 },
        { "Moonfire", "Spell_Nature_StarFall", 0 },
        { "Tranquility", "Spell_Nature_Tranquility", 8, true },
    },
}
local function FakeSpells(unit)
    local ok, _, class = pcall(UnitClass, unit)
    if ok and type(class) == "string" and not mod.IsSecret(class) and FAKE_CLASS[class] then
        return FAKE_CLASS[class]
    end
    return FAKE
end
local testTicker
function mod.StopTest()
    if testTicker then testTicker:Cancel() testTicker = nil end
    for _, w in pairs(widgets) do if w.cast.fake then mod.Cast.Stop(w.cast, true) end end
end

function mod.Test()
    mod.StopTest()
    mod.Layout()
    local left = 40
    testTicker = C_Timer.NewTicker(0.5, function()
        left = left - 1
        if left <= 0 or not M.enabled then mod.StopTest() return end
        for _, w in pairs(widgets) do
            if w.anchor and not w.cast:IsShown() and math.random() < 0.45 then
                local list = FakeSpells(w.cast.unit)
                local f = list[math.random(#list)]
                local tex = "Interface\\Icons\\" .. f[2]
                if f[3] > 0 then mod.Cast.Fake(w.cast, f[1], tex, f[3], f[4]) end
                mod.Activity.Add(w.act, nil, math.random() < 0.1, tex, f[1])
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Module state
---------------------------------------------------------------------------
-- every bar checked against the game 4 times a second, for missed cast events
local checkTicker
local function CheckBars()
    for _, w in pairs(widgets) do
        local ok, err = pcall(mod.Cast.Check, w.cast)
        if not ok then M:Debug("cast bar check %s: %s", tostring(w.cast.unit), tostring(err)) end
    end
end

M.OnEnable = function()
    Register(true)
    mod.Layout()
    mod.QueueLayout(2)   -- party frames that show a moment after login
    if not checkTicker then checkTicker = C_Timer.NewTicker(0.25, CheckBars) end
end
M.OnDisable = function()
    Register(false)
    if checkTicker then checkTicker:Cancel() checkTicker = nil end
    mod.StopTest()
    for _, w in pairs(widgets) do
        mod.Cast.Place(w.cast, nil)
        mod.Activity.Place(w.act, nil)
    end
    column:Hide()
end
M.OnProfileChanged = function() mod.Layout() end
M.OnSyncReceived = function() mod.Layout() end

M:On("GROUP_ROSTER_UPDATE", function() mod.ForgetUnits() mod.QueueLayout() end)
M:On("PLAYER_ENTERING_WORLD", function() mod.QueueLayout(1) end)
M:On("UNIT_NAME_UPDATE", function(unit) if widgets[unit] then mod.QueueLayout() end end)
M:Listen("TEAM_CHANGED", function() mod.ForgetUnits() mod.QueueLayout() end)
M:Listen("LEAD_CHANGED", function() mod.QueueLayout() end)
M:Listen("PROFILE_CHANGED", function() mod.QueueLayout() end)
M:Listen("LOGIN", function() mod.QueueLayout(1) end)
