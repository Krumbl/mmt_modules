-- MMT macros: the template for your own file.
--
-- 1. Copy this file to Macros.lua, in this folder. The game loads only
--    Macros.lua; updates never touch it.
-- 2. Change the macros below in Macros.lua.
-- 3. Switch "Macros" on in /mmt > Modules. After every edit: /reload.
-- 4. Drag the macros onto your action bars once, from /mmt > Macros.
--
-- FIELDS
--   name     starts with "mmtm", at most 16 characters
--   body     the macro, between [[ and ]]. Indentation and empty lines are removed
--   class    optional: "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
--            "SHAMAN", "MAGE", "WARLOCK" or "DRUID"
--   spec     optional, with a class: its talent tree, e.g. "Balance" or "Fire".
--            The character's spec is the tree with the most points
--   zone     optional: "dungeon" (dungeons and raids) or "world"
--   icon     optional: an icon name, e.g. "Ability_Tracking". Without it the
--            game takes the icon of the macro's spell
--   account  optional: true puts it on the General tab, which all characters of
--            the account share. Otherwise it goes on the character's own tab (18)
--
-- Use one name several times, with different class, spec and zone. Each
-- character gets the best match: its spec, then its class, then no class; among
-- those its zone before no zone. With no match it gets an empty macro, so the bars look the same on
-- every character.
--
-- VARIABLES
--   {FTL}      the leader: the character you are playing now (/mmt > FTL). On
--              the leader itself its lines are left out
--   {leader}   the same name, but its lines stay on the leader itself: a healer
--              you play heals itself
--   {FOLLOW}   whom this character follows, by MMT's follow mode
--   {team1}    the first character in MMT's team list, whoever leads; {team2}
--              the second, and so on. Only characters online or in your group
--              count, so one profile can hold several teams on the same
--              accounts. A line that names a character who isn't there is left out
--   {notLeader}  at the start of a line: leaves the line out on the leader
--
-- SPELLS
--   A spell the character doesn't know yet is left out. "Heal/Lesser Heal" (best
--   first) is the first of them it knows, in /cast, /castsequence and
--   #showtooltip: a new priest casts Lesser Heal until it learns Heal
--
-- The leader changes only outside combat: macros can't be changed in a fight.
--
-- The text may have at most 255 characters with the names filled in.
--
-- To share your macros: copy this folder, rename the folder and the .toc file
-- to the same new name, and change "My macros" below to the name of your set.

MMT.AddMacros("My macros", {

    -- Everyone -----------------------------------------------------------
    { name = "mmtmFollow", icon = "Ability_Tracking", body = [[
        /stopattack
        /follow {FOLLOW}
        /assist {FTL}
    ]] },

    -- Attack: help the leader -----------------------------------------------
    -- a priest also opens with Mind Blast in the world
    { name = "mmtmAttack", class = "PRIEST", zone = "dungeon", body = [[
        #showtooltip Smite
        /assist {FTL}
        /stopmacro [channeling][help][dead][noexists][noharm]
        /castsequence reset=target Shadow Word: Pain, Holy Fire, null
        /cast Smite
    ]] },
    { name = "mmtmAttack", class = "PRIEST", zone = "world", body = [[
        #showtooltip Smite
        /assist {FTL}
        /stopmacro [channeling][help][dead][noexists][noharm]
        /castsequence reset=target Shadow Word: Pain, Holy Fire, Mind Blast, null
        /cast Smite
    ]] },
    { name = "mmtmAttack", class = "MAGE", body = [[
        #showtooltip Fireball
        /assist {FTL}
        /stopmacro [channeling][help][dead][noexists][noharm]
        /castsequence reset=target Fireball, Fire Blast, null
        /cast Fireball
    ]] },

    -- Heal: the leader ---------------------------------------------------------
    { name = "mmtmHeal", class = "PRIEST", body = [[
        #showtooltip
        /castsequence [@{leader}] reset=combat Power Word: Shield, Renew, Heal/Lesser Heal, Heal/Lesser Heal
        /cast [@{leader}] Heal/Lesser Heal
    ]] },
    { name = "mmtmHeal", class = "DRUID", body = [[
        #showtooltip
        /castsequence [@{leader}] reset=combat Regrowth, Rejuvenation, Healing Touch
    ]] },
    { name = "mmtmHeal", class = "SHAMAN", body = [[
        #showtooltip Healing Wave
        /cast [@{leader}] Healing Wave
        /assist {FTL}
    ]] },

    -- Area damage ------------------------------------------------------------
    { name = "mmtmAoe", class = "MAGE", body = [[
        #showtooltip
        /cast Arcane Explosion
    ]] },
    { name = "mmtmAoe", class = "WARLOCK", body = [[
        #showtooltip
        /stopmacro [channeling]
        /cast Rain of Fire
    ]] },
})
