# mmt_modules

Community modules for [MMT (Manage My Team)](https://github.com/bnetworking/MMT), the WoW
Forever multiboxing addon. Each folder is its own addon and MMT module, except `MMT_MyMacros`,
which only holds your macros for `MMT_Macros`.

Install: copy the module folders you want next to `MMT` in `Interface\AddOns` on every
account of your team, restart the game, then switch them on in `/mmt` > Modules.

## Modules

| Module | What it does |
|---|---|
| [MMT_QuickSettings](MMT_QuickSettings) | A small box on screen that switches team settings with one click. Starts with the follow mode (Train / Leader / Party). |
| [MMT_PartyWatch](MMT_PartyWatch) | See what the team is doing: cast bars on the party frames and their recent abilities next to them. |
| [MMT_Macros](MMT_Macros) | **Pre-release.** Macros per class, spec and zone with team variables, made in the game or in a file ([MMT_MyMacros](MMT_MyMacros)). |
| [MMT_Layouts](MMT_Layouts) | Action bars for the whole team: store setups (healer, tank, ...) and send each character its own, or send your current bars and click casting. |
| [MMT_PartyOrder](MMT_PartyOrder) | Blizzard's party frames in the order of your team's character slots. |

## Versions

As in MMT, each module has its own version (`## Version` in its `.toc`, shown in `/mmt` >
Modules).

- A change to a module raises its version in the same commit: the last number for fixes and
  normal features (0.1.9 is followed by 0.1.10), the middle one for a big step.
- The commit title names it: `Quick Settings 0.1.2: what changed`.
- Changes to the README or pictures only: no new version.

## MMT_QuickSettings

![Quick Settings: the Follow button and its tooltip with the three modes](media/quicksettings.png)

- Left-click a button: the next mode; right-click: back. Greyed out in combat.
- A button whose change costs much opens a list to pick from instead, such as "Layout" from
  [MMT_Layouts](MMT_Layouts).
- A click sends the setting to the whole team (message `QSET:<id>:<value>`), so every
  window with the module takes it over.
- Shift + drag moves the box, Shift-right-click opens its settings. Each button can be
  switched off there, and "Stack buttons vertically" puts them below each other instead of
  side by side.
- Where the box shows (every client or the lead client only): MMT's FTL page,
  "Team windows show on", gear > "Quick Settings box".
- Other modules can add buttons:

```lua
MMT.AddQuickToggle{
    id    = "example",
    label = "Example",
    modes = { { value = "A", text = "A" }, { value = "B", text = "B" } },
    get   = function() return value end,
    set   = function(v) ... end,      -- runs here and on every client that receives it
    menu  = true,                     -- optional: a click opens a list instead of stepping
    localOnly = true,                 -- optional: set runs here only, nothing is sent
}
```

**Needs** MMT 1.4.3 or newer for the team windows setting (`MMT.TeamWindow`, `MMT.ShowHere`);
an older one shows the box on every client. The Follow button also needs `MMT.SetFollowMode`,
which isn't in a released MMT yet (as of 1.4.13); without it the button does nothing. The module
still loads and says in chat what is missing.

## MMT_PartyWatch

![Party Watch: cast bars on the party frames, recent abilities to their left](media/partywatch.png)

Called Team Watch (`MMT_TeamWatch`) up to 0.1.0. When updating, delete the old folder and switch Party
Watch on in `/mmt` > Modules; your settings move over by themselves.

- **Cast bars** on each party frame: on the frame (over the power bar), below or above it;
  spell icon left, right or off; spell name, time left, "Interrupted"; height, width,
  offsets and colours. Default: on the frame, icon on the left.
- **Recent activity**: the abilities each member used last, as icons beside the frame. The
  newest has a gold edge, older ones slide out and fade. Direction (left, right, up, down),
  icons shown, size, spacing, fade and slide time. A red cross marks an interrupted cast.
  "Show instant spells" off: only cast-time spells and channels get icons, and instants
  are no longer sent to the team.
  Default: to the left of the frame, sliding and fading.
- Frames: HUF's party frames when HUF is loaded, else Blizzard's, else a free-standing
  column (Shift + drag). Party only; nothing shows in a raid.
- Members: every team member is on by default, the lead too; each can be switched off.
  Others in the group are off by default.
- Where it shows: every client or the lead client only ("Lead window only..." on the Frames and
  Members tab, as on the Info window and Quest Tracker pages, or MMT's FTL page, "Team windows
  show on").
- Ignore list by spell name (auto attacks by default), on the Recent Activity tab: type a name,
  spell ID or link and press Enter, remove one with its "x", or Shift-click an icon on screen.
- Test button on the settings page: made-up casts for 20 seconds.
- The combat log is reserved for the Blizzard UI on this client, so casts come from the unit
  spell cast events. Party members' spell IDs are secret there; they go straight to the bars
  and icons. The game sends no event at all for a party member's instant spell, so each
  character's Party Watch sends the spells it finished to the team (message
  `TWI:<id>,c<id>,...`, at most one a second): an instant adds its icon, a cast-time spell
  (`c`) names the icon the game event already showed, so the ignore list can remove it.
  Nothing is sent while the game blocks addon messages (boss encounters, Mythic+ runs, PvP
  matches): there, party members' instants don't show and their cast-time spells can't be
  ignored. **Install it on every account.**
- Bars and icons sit one frame strata above the party frame. Edit Mode reshuffles the party
  frames' levels within their own strata, and anything at that strata stopped drawing
  until a /reload.
- A check four times a second puts a bar right if a cast start or stop event was missed.

## MMT_PartyOrder

Puts Blizzard's party frames in the order of your team's character slots, the same on every
client. Switch it on in `/mmt` > Modules; off brings back the game's own order.

- Raid-style party frames include your own character; the portrait frames show only the others.
- Characters outside the team come last. Nothing changes in a raid.
- The frames can't move in combat, so a change shows when the fight ends.
- Only the place on screen changes: `party1` to `party4` in macros and key bindings stay the game's.
- HUF's party frames are not sorted.

## MMT_Macros

> **Pre-release:** it works, but is still being tested and changed. Keep a copy of macros you don't
> want to lose.

![Macros: the list with the versions per spec and zone, and the editor with the text as this character gets it](media/macros.png)

You make the macros in the game, in a text file, or both. Every character gets the ones for its
class, spec and zone as real WoW macros, with the team's names filled in, and they are rewritten when the zone, the
leader, the follow mode or the team changes (after combat, if you are in a fight).

Spells a character doesn't know yet are left out of its macros, so a new low-level team can use the
same macros: `/castsequence reset=target Stormstrike, Flame Shock, Earth Shock` becomes `Flame Shock,
Earth Shock` until it learns Stormstrike, then the macro is written again with it. A `/cast` or
`/castsequence` with no spell left is dropped, and `#showtooltip Stormstrike` becomes `#showtooltip`.
Items, `/use` and pet spells are left in.

### Macros made in the game

Install `MMT_Macros` on every account and switch Macros on in `/mmt` > Modules. `MMT_MyMacros` isn't
needed for this.

1. `/mmt` > Macros > **New**: name, class, spec and zone, then Create.
2. Write the text, with the variables below if you like, and Save. Under it you see the text with
   the names filled in.
3. Drag the macro onto your action bar.
4. **Sync to team** sends your macros and edits to the other characters. It replaces all Macros
   settings there, also macros made on that character: make them on one character and sync from it.

- **Versions:** "Add version" makes another macro with the same name and text for another class,
  spec or zone, e.g. one for dungeons. They share one button on the bar. "Show" > All macros
  lists those this character doesn't use now.
- **Change...** changes the name, class, spec and zone of a macro made in the game.
- **Macros from the file** can be edited here too. The file itself isn't changed: the edit is kept
  in MMT's settings, and "Use the file's" deletes it. If the file's text changes later, the file's
  is used, with a message in chat, and "Use my edit" brings yours back. To always keep your edits,
  switch off "Changes in the file replace edits made here" on the Settings tab.
- **Delete** doesn't remove the macro from the game's own macro window (`/macro`): delete it there
  on each character.

### Macros in a file

1. Copy `MMT_Macros` and `MMT_MyMacros` into `Interface\AddOns`.
2. In `MMT_MyMacros`, copy `Macros.example.lua` to `Macros.lua` and change the macros in it. The
   top of the file explains every field and variable. Until `Macros.lua` exists, the game warns
   "Error loading ... Macros.lua" if you have Lua errors switched on; it is harmless.
3. Start the game and switch Macros on in `/mmt` > Modules.
4. Drag the macros onto your action bars once, from `/mmt` > Macros.

After every edit: `/reload`. Windows running from the same WoW folder share the file; on
another PC, copy it there too. To update, copy the new folders over the old ones: your
`Macros.lua` isn't part of the download and stays.

```lua
MMT.AddMacros("My macros", {
    { name = "mmtmHeal", class = "PRIEST", body = [[
        #showtooltip Heal/Lesser Heal
        /cast [@{leader}] Heal/Lesser Heal
    ]] },
    { name = "mmtmAttack", class = "MAGE", zone = "dungeon", body = [[
        /assist {FTL}
        /cast Frostbolt
    ]] },
    { name = "mmtmAttack", class = "MAGE", zone = "world", body = [[
        /assist {FTL}
        /cast Fireball
    ]] },
})
```

| Variable | Becomes |
|---|---|
| `{FTL}` | The leader, as on MMT's FTL page. On the leader itself its lines are left out (FTL page setting). |
| `{leader}` | The same name, but its lines stay on the leader itself. For heals: a healer you play heals itself. |
| `{FOLLOW}` | Whom this character follows, by MMT's follow mode. |
| `{team1}`, `{team2}`, `{team3}` ... | The characters in the order of MMT's team list, counting only those online or in your group, so one profile can hold several teams on the same accounts. A line naming one who isn't there is left out. |
| `{notLeader}` | At the start of a line: leaves the line out on the leader. |

- **Fallback spells:** `/cast Heal/Lesser Heal` casts the first of these spells the character
  knows, so name the best one first. A new priest gets Lesser Heal, and Heal once it learns it.
  Works in `/cast`, for each step of a `/castsequence`, and in `#showtooltip`.
- **Which one a character gets:** the one for its spec, then its class, then one without a class;
  among those the one for its zone before one without a zone. With no match it gets an empty macro, so the bars
  can be the same on every character.
- **Spec** (`spec = "Balance"`, with a class) is the talent tree with the most points. Without
  points, or with two trees level, the character gets the macro for its class.
- **Zone:** dungeons and raids are `dungeon`, everything else is `world`.
  `/mmtmacros zone auto|dungeon|world` or the settings page sets it on this character; with Quick
  Settings on, its Macros button switches the whole team.
- **Names** start with `mmtm` and have at most 16 characters. The module owns the macros
  with these names: text changed in the game's own macro window is put back. A macro you take out of
  the file stays in the game until you delete it there.
- **Viewer:** `/mmt` > Macros (or `/mmtmacros show`) lists the macros of this character, of one
  class, or all of them. Click one to see and edit its text, and to see it with the names filled in
  and whether the game has it. A `*` marks macros edited in the game.
- Problems (too long, unknown class, macro tab full, ...) are listed in chat and on the settings
  page. `/mmtmacros` writes the macros right away.
- MMT's own FTL macros are separate and stay as they are.

### Sharing a set of macros

Copy `MMT_MyMacros`, rename the folder and its `.toc` file to the same new name (e.g.
`MMT_Macros_HealerTeam`), give the set its own name in `MMT.AddMacros`, and share the folder.
Several sets work side by side, each with a switch on the settings page. A set is code like any
other addon: install only sets from people you trust.

## MMT_Layouts

![Layouts: the setup each character gets in the Dungeon scenario, which of your bars go to members set to "My current bars", and what goes with every layout](media/layouts.png)

Puts action bars on the whole team from one character. Settings: `/mmt` > Modules >
Layouts, or `/mmtlayout`. **Install it on every account.**

Called Team Layout (`MMT_TeamLayout`) up to 0.3.1. When updating, delete the old folder and switch
Layouts on in `/mmt` > Modules; your setups and scenarios move over by themselves.

![The setup editor: macros on the left, Bar 1 and the druid form bars on the right](media/layouts-editor.png)

![The setup editor's click casting: a priest's spells on the left, a row of mouse buttons per modifier on the right](media/layouts-clicks.png)

- **Setups** are stored bars, e.g. "Healer", "DPS", "Tank" ("Edit setups...", or
  `/mmtlayout edit`). Drag a macro from the list to a button, or click it and then the
  buttons it goes on; right-click empties a button. Spells and items can be dragged in too.
  The dropdown above the list switches from your macros to the spells of any team member, e.g.
  your priest's while you play a druid. They go as the highest rank the character knows.
  A spell from your own spellbook or bars keeps its rank: the button shows it ("R3") in the
  corner. Click it to choose another rank or "Highest rank"; hovering a spell that goes as the
  highest shows "max" there, to pin one.
  "Copy my bars" fills the bars ticked in the setup with your own buttons. Building one doesn't touch your own bars.
- A setup only touches the bars that are ticked in it. "Use Bar 1 in stances and forms too"
  also puts Bar 1 on the bars a warrior, druid, rogue or priest sees in a stance, form or stealth.
- A form can have buttons of its own: in the editor, "Show" > Druid forms (Bear, Cat, Moonkin),
  Warrior stances, Rogue stealth or Priest Shadowform. Only characters of that class take them, so
  one "Tank" setup can hold both bear and warrior buttons.
- A setup can hold click casting too: "Show" > Click casting, a row per modifier (none, Shift,
  Ctrl, Alt) and a button per mouse button. Drag spells, macros, Target or Open menu onto it, or
  "Copy my clicks". With "Set click casting with this setup" ticked, it replaces the whole click
  casting of everyone who gets the setup, of any class: build a priest's from the priest's spells
  while you play the shaman. A spell or macro they don't have is left out; if they have none of
  them, they keep their own.
- **Scenarios** say who gets what, e.g. "Dungeon" with one healer and one tank, "Questing" with
  everyone on DPS. Each character gets a setup, your current bars, or is left as it is (the
  default: nothing changes for a character until you pick something for it).
- **Send now** (`/mmtlayout send`, or `/mmtlayout send Dungeon`) gives everyone their own.
  Each one answers what it changed and what it couldn't. Offline members are skipped: tick "Only
  online members" to list only you and those online or in your group.
  A trial account can receive but not send: it gets its layout while it is in your group, and
  shows "no answer" as it can't confirm.
- With [MMT_QuickSettings](MMT_QuickSettings), the "Layout" button in its box opens a list of the
  scenarios. Picking one sends it at once; picking the current one sends it again.
- The "My current bars" tile says which of your bars go to the members set to "My current bars",
  as they are when you press Send now, and who gets them. A setup has its own bars.
- "Sent with every layout": click casting (the game's own Click Casting window) goes to everyone
  who isn't left as is, but only to your own class; "Also clear empty slots" counts for setups too.
- Nothing is sent by itself, and nothing changes in combat: a member in combat applies it
  when the fight is over.
- Only slots that differ change. An empty slot is emptied there too ("Also clear empty slots",
  on by default). An action the member can't have leaves its slot as it is.
- Macros go by name, so the member needs a macro with the same name; the text isn't sent. With
  [MMT_Macros](MMT_Macros) one name can have its own text per class. Spells go as the rank the
  member knows.
- "When a layout arrives": apply at once (default) or ask first, per client.
- `/mmtlayout undo` puts back what this character had before the last one (one step). Actions
  that can't be sent, such as flyouts, don't come back.
- Setups and scenarios are kept in the MMT profile of the account you build them on. "Sync to
  team" copies them to the others and replaces theirs, so build them on one account.
- Messages: `TLS:<id>:<data>` and the answer `TLA:<id>:<status>:<text>`; `TLB:<id>` asks a member
  for its spells, `TLK:<id>:<data>` answers.

## License

GPL-3.0, like MMT.
