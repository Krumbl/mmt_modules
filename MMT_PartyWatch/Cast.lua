-- Party Watch: one cast bar (a frame with the spell icon and a StatusBar).
-- Placed on, below or above a party frame (Frames.lua says which one).
-- Readable cast times drive the bar from an OnUpdate, with the time left as
-- text; secret ones go to the game's own timer (SetTimerDuration, as HUF
-- does), and the time left stays hidden then. Adapted from HUF's Cast.lua.

local _, mod = ...
local M = mod.M
local IsSecret = mod.IsSecret

local Cast = {}
mod.Cast = Cast

-- Plain colour, no texture file: the file fill (WHITE8X8) was lost now and then on
-- this client (/fstack: "UnknownAsset"), and the bar went invisible until a reload.
local function Flat(t) t:SetColorTexture(1, 1, 1, 1) end

Cast.EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_STOP",
}
local START = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_DELAYED = true,
    UNIT_SPELLCAST_CHANNEL_UPDATE = true }

function Cast.New(unit)
    local c = CreateFrame("Frame", "MMTPartyWatchCast_" .. unit, UIParent)
    c.unit = unit
    c:Hide()
    c.bg = c:CreateTexture(nil, "BACKGROUND")
    c.bg:SetAllPoints()
    c.bg:SetColorTexture(0, 0, 0, 0.8)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.bar = CreateFrame("StatusBar", nil, c)
    local fill = c.bar:CreateTexture(nil, "ARTWORK")
    Flat(fill)
    c.bar:SetStatusBarTexture(fill)
    c.bar:SetMinMaxValues(0, 1)
    c.barBg = c.bar:CreateTexture(nil, "BACKGROUND")
    c.barBg:SetAllPoints()
    c.barBg:SetColorTexture(0.16, 0.18, 0.21, 1)
    -- text and time get secret strings: their size must come from the anchors alone
    -- (all four sides fixed), never from the text, or it turns secret too (see Cast.Place)
    c.time = c.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.time:SetPoint("TOPRIGHT", -4, 0)
    c.time:SetPoint("BOTTOMRIGHT", -4, 0)
    c.time:SetWidth(36)
    c.time:SetJustifyH("RIGHT")
    c.text = c.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.text:SetPoint("TOPLEFT", 4, 0)
    c.text:SetPoint("BOTTOMRIGHT", -32, 0)
    c.text:SetJustifyH("LEFT")
    c.text:SetWordWrap(false)
    -- "Interrupted" / "Failed": a wash over the fill, so a running game timer can't hide it
    c.flash = c.bar:CreateTexture(nil, "ARTWORK", nil, 7)
    c.flash:SetAllPoints()
    Flat(c.flash)
    c.flash:Hide()
    return c
end

---------------------------------------------------------------------------
-- Time left from the game when the times are secret: a duration text
-- binding writes the cast's remaining time into the font string itself
-- (C_DurationUtil / C_StringUtil, Forever API docs), so we never read it.
---------------------------------------------------------------------------
local function TimeBinding(c)
    if c.binding ~= nil then return c.binding or nil end
    c.binding = false
    if not (C_DurationUtil and C_DurationUtil.CreateDurationTextBinding
        and C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
    local ok, b = pcall(function()
        local f = C_StringUtil.CreateNumericRuleFormatter()
        f:AddBreakpoint({ threshold = 0, step = 0.1, format = "%.1f" })
        local binding = C_DurationUtil.CreateDurationTextBinding()
        binding:SetFontString(c.time)
        binding:SetFormatter(f)
        binding:SetUpdateInterval(0.05)
        binding:SetZeroDurationText("")
        binding:SetExpiredText("")
        return binding
    end)
    if ok then c.binding = b else M:Debug("time left binding: %s", tostring(b)) end
    return c.binding or nil
end

local function BindTime(c, duration)
    local b = TimeBinding(c)
    if not b then c.time:Hide() return false end
    local ok, err = pcall(b.SetDuration, b, duration)
    if ok then ok, err = pcall(b.SetEnabled, b, true) end
    if not ok then M:Debug("time left: %s", tostring(err)) c.time:Hide() return false end
    c.time:SetShown(M.db.castTime)
    return true
end

local function UnbindTime(c)
    if c.binding then pcall(c.binding.SetEnabled, c.binding, false) end
end

---------------------------------------------------------------------------
-- Position and look (the settings)
---------------------------------------------------------------------------
-- left and right edge on the anchor (point "TOP"/"BOTTOM" of c on rel of the anchor)
local function Span(c, anchor, point, rel, lx, rx, y, w)
    c:SetPoint(point .. "LEFT", anchor, rel .. "LEFT", lx, y)
    if w > 0 then c:SetWidth(w) else c:SetPoint(point .. "RIGHT", anchor, rel .. "RIGHT", rx, y) end
end

-- One strata above the party frame, never its own: Edit Mode shuffles the party
-- frames' levels within their strata (LOW), and after that something of theirs
-- draws over anything else in it, our bars too, until a reload, though the game
-- still reports ours as on top. A strata above isn't touched by that.
local ABOVE = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN",
    FULLSCREEN = "FULLSCREEN_DIALOG", FULLSCREEN_DIALOG = "TOOLTIP", TOOLTIP = "TOOLTIP" }
function Cast.Layer(f, anchor)
    f:SetFrameStrata(ABOVE[anchor:GetFrameStrata()] or "MEDIUM")
    f:SetFrameLevel(math.min(anchor:GetFrameLevel() + 10, 9000))
end

function Cast.Place(c, anchor)
    c.anchor = anchor
    local db = M.db
    if not anchor or not db.castShow then Cast.Stop(c, true) return end
    c:ClearAllPoints()
    Cast.Layer(c, anchor)
    local x, y, w = db.castX, db.castY, db.castWidth
    if db.castPosition == "ABOVE" then
        Span(c, anchor, "BOTTOM", "TOP", x, x, 2 + y, w)
    elseif db.castPosition == "BELOW" then
        Span(c, anchor, "TOP", "BOTTOM", x, x, -2 + y, w)
    else   -- on the frame, over its power bar
        local i = db.castInset
        Span(c, anchor, "BOTTOM", "BOTTOM", i + x, -i + x, i + y, w)
    end
    local h = db.castHeight
    c:SetHeight(h)

    c.icon:ClearAllPoints()
    c.bar:ClearAllPoints()
    c.icon:SetWidth(h)
    -- Every part's size from fixed anchors on the frame's own edges, never from its
    -- content or another part. A party member's spell makes the icon, text and time
    -- secret, and a region whose size depends on a secret is not drawn after Edit
    -- Mode lays the UI out (until a reload; seen on this client).
    if db.castIcon == "LEFT" then
        c.icon:SetPoint("TOPLEFT")
        c.icon:SetPoint("BOTTOMLEFT")
        c.bar:SetPoint("TOPLEFT", h + 1, 0)
        c.bar:SetPoint("BOTTOMRIGHT")
    elseif db.castIcon == "RIGHT" then
        c.icon:SetPoint("TOPRIGHT")
        c.icon:SetPoint("BOTTOMRIGHT")
        c.bar:SetPoint("TOPRIGHT", -(h + 1), 0)
        c.bar:SetPoint("BOTTOMLEFT")
    else
        c.bar:SetAllPoints()
    end
    c.icon:SetShown(db.castIcon ~= "OFF")

    -- background opacity: the black backing (0.8 at full) and the bar's empty part
    local a = db.castBgAlpha
    c.bg:SetColorTexture(0, 0, 0, 0.8 * a)
    c.barBg:SetColorTexture(0.16, 0.18, 0.21, a)

    local size = math.max(8, math.min(12, h - 4))
    local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    c.text:SetFont(font, size, "OUTLINE")
    c.time:SetFont(font, size, "OUTLINE")
    c.text:SetPoint("BOTTOMRIGHT", db.castTime and -(size * 3) or -4, 0)
    c.time:SetWidth(size * 3)
    if not c.fake and not c.flashing then Cast.Start(c) end
end

---------------------------------------------------------------------------
-- Casting
---------------------------------------------------------------------------
local function OnUpdate(c)
    if not c.startMS then return end
    local now = GetTime() * 1000
    local v = (now - c.startMS) / math.max(1, c.endMS - c.startMS)
    if c.channel then v = 1 - v end
    c.bar:SetValue(math.max(0, math.min(1, v)))
    c.time:SetFormattedText("%.1f", math.max(0, c.endMS - now) / 1000)
    if now > c.endMS + 200 then Cast.Stop(c, true) end
end

local function EndFlash(c)
    if c.flashTimer then c.flashTimer:Cancel() end
    c.flashTimer = nil
    c.flashing = nil
    c.flash:Hide()
end

-- this client has no ClearTimerDuration: an empty duration stops the game timer
local function ClearTimer(c)
    c:SetScript("OnUpdate", nil)
    c.startMS = nil
    UnbindTime(c)
    if c.timed then
        c.timed = nil
        if C_DurationUtil and C_DurationUtil.CreateDuration and Enum and Enum.StatusBarInterpolation then
            pcall(c.bar.SetTimerDuration, c.bar, C_DurationUtil.CreateDuration(),
                Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
        end
    end
end

-- the bar off (an "Interrupted" still showing stays until its time is up)
function Cast.Stop(c, force)
    if c.flashing and not force then return end
    if c:IsShown() and not c.flashing then c.stoppedAt = GetTime() end
    ClearTimer(c)
    EndFlash(c)
    c.fake = nil
    c:Hide()
end

local function Color(c, col) c.bar:SetStatusBarColor(col.r, col.g, col.b) end

-- the unit's current cast or channel on the bar; false when it casts nothing
function Cast.Start(c)
    if not c.anchor or not M.db.castShow then Cast.Stop(c, true) return false end
    if c.fake then return true end
    local unit = c.unit
    local channel = false
    local name, _, texture, startMS, endMS = UnitCastingInfo(unit)
    if type(name) == "nil" then
        name, _, texture, startMS, endMS = UnitChannelInfo(unit)
        channel = true
    end
    if type(name) == "nil" then Cast.Stop(c) return false end
    c.stoppedAt = nil
    EndFlash(c)
    ClearTimer(c)
    c.channel = channel
    Color(c, channel and M.db.channelColor or M.db.castColor)
    c.bar:SetMinMaxValues(0, 1)
    Flat(c.bar:GetStatusBarTexture())   -- again each cast, should it be lost anyway
    local how
    if not IsSecret(startMS) and not IsSecret(endMS) and type(startMS) == "number" and type(endMS) == "number" then
        c.startMS, c.endMS = startMS, endMS
        c:SetScript("OnUpdate", OnUpdate)
        c.time:SetShown(M.db.castTime)
        how = "times"
    else
        c.time:Hide()   -- secret: the time left can't be worked out
        -- the game's own timer: SetTimerDuration(duration, interpolation, direction);
        -- on this client interpolation may not be nil (Forever API docs)
        if c.bar.SetTimerDuration and Enum and Enum.StatusBarTimerDirection and Enum.StatusBarInterpolation then
            local fn = channel and UnitChannelDuration or UnitCastingDuration
            local ok, d = false, nil
            if fn then ok, d = pcall(fn, unit) end
            if ok and mod.Has(d) then
                local dir = channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime
                local set, err = pcall(c.bar.SetTimerDuration, c.bar, d, Enum.StatusBarInterpolation.Immediate, dir)
                if set then
                    c.timed = true
                    how = BindTime(c, d) and "game timer + time left" or "game timer"
                else M:Debug("cast bar %s: SetTimerDuration failed (duration %s): %s", unit,
                    IsSecret(d) and "secret" or "readable", tostring(err)) end
            else
                M:Debug("cast bar %s: no duration (%s)", unit, ok and "nothing returned" or tostring(d))
            end
        end
        if not how then
            -- no way to time it: a full bar with the spell until the cast ends (STOP event)
            c.bar:SetValue(1)
            how = "full bar"
        end
    end
    pcall(c.icon.SetTexture, c.icon, texture)
    pcall(c.text.SetText, c.text, name)
    c.text:SetShown(M.db.castName)
    c:Show()
    if c.startMS then OnUpdate(c) end
    M:Debug("cast bar %s: %s%s, %s, timer API %s/%s, shown %s %dx%d", unit, IsSecret(name) and "secret name" or "name",
        IsSecret(startMS) and " + secret times" or "", how, tostring(c.bar.SetTimerDuration ~= nil),
        tostring((channel and UnitChannelDuration or UnitCastingDuration) ~= nil), tostring(c:IsVisible()),
        c:GetWidth() or 0, c:GetHeight() or 0)
    return true
end

-- a full bar in a colour with a word, for `seconds` ("Interrupted", "Failed")
function Cast.Flash(c, text, col, seconds)
    if not c.anchor or not M.db.castShow then return end
    ClearTimer(c)
    EndFlash(c)
    c.flash:SetVertexColor(col.r, col.g, col.b, 1)
    c.flash:Show()
    c.text:SetText(text)
    c.text:SetShown(M.db.castName)
    c.time:Hide()
    c:Show()
    c.flashing = true
    c.flashTimer = C_Timer.NewTimer(seconds, function()
        c.flashTimer = nil
        c.flashing = nil
        Cast.Stop(c, true)
    end)
end

-- one handler for every cast event (args after the unit)
-- Interrupted, as Blizzard's own cast bar does it: any INTERRUPTED event of the
-- cast on the bar (moving counts too; interruptedBy only names who did it, and
-- is secret for party members). A channel stop counts when interruptedBy is
-- readable and set; secret, it can't be told from a finished channel.
function Cast.OnEvent(c, event, _, _, interruptedBy)
    if c.fake then return end
    local wasCasting = (c:IsShown() and not c.flashing) or (c.stoppedAt and GetTime() - c.stoppedAt < 0.5)
    local channelCut = event == "UNIT_SPELLCAST_CHANNEL_STOP" and mod.Plain(interruptedBy) ~= nil
    if START[event] then
        Cast.Start(c)
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or channelCut then
        if wasCasting and M.db.castInterrupt then Cast.Flash(c, "Interrupted", M.db.interruptColor, 1)
        else Cast.Stop(c) end
    elseif event == "UNIT_SPELLCAST_FAILED" then
        local was = c:IsShown() and not c.flashing
        -- still casting: a key pressed again during the cast failed, not the cast
        if not Cast.Start(c) and was then Cast.Flash(c, "Failed", M.db.failedColor, 0.5) end
    else   -- stop: a new cast may already run
        Cast.Start(c)
    end
end

-- a missed event (a STOP or START the bar never got): the bar again as the
-- game has it. A ticker calls this; type() is all it looks at, so secret is fine.
function Cast.Check(c)
    if not c.anchor or not M.db.castShow or c.fake or c.flashing then return end
    local casting = type((UnitCastingInfo(c.unit))) ~= "nil" or type((UnitChannelInfo(c.unit))) ~= "nil"
    if casting == c:IsShown() then return end
    M:Debug("cast bar %s: %s, put right", c.unit, casting and "a cast not shown" or "shown with no cast")
    if casting then Cast.Start(c) else Cast.Stop(c) end
end

-- test mode: a made-up cast with readable times
function Cast.Fake(c, name, texture, seconds, channel)
    if not c.anchor or not M.db.castShow then return end
    EndFlash(c)
    ClearTimer(c)
    c.fake = true
    c.channel = channel
    Color(c, channel and M.db.channelColor or M.db.castColor)
    c.bar:SetMinMaxValues(0, 1)
    Flat(c.bar:GetStatusBarTexture())
    local now = GetTime() * 1000
    c.startMS, c.endMS = now, now + seconds * 1000
    c:SetScript("OnUpdate", function(self)
        OnUpdate(self)
        if not self.startMS then self.fake = nil end
    end)
    c.icon:SetTexture(texture)
    c.text:SetText(name)
    c.text:SetShown(M.db.castName)
    c.time:SetShown(M.db.castTime)
    c:Show()
end
