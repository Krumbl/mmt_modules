# mmt_modules

Community modules for [MMT (Manage My Team)](https://github.com/bnetworking/MMT), the WoW
Forever multiboxing addon. Each folder is its own addon and MMT module.

Install: copy the module folders you want next to `MMT` in `Interface\AddOns` on every
account of your team, restart the game, then switch them on in `/mmt` > Modules.

## Modules

| Module | What it does |
|---|---|
| [MMT_QuickSettings](MMT_QuickSettings) | A small box on screen that switches team settings with one click. Starts with the follow mode (Train / Leader / Party). |
| [MMT_TeamWatch](MMT_TeamWatch) | See what the team is doing: cast bars on the party frames and their recent abilities next to them. |

## MMT_QuickSettings

![Quick Settings: the Follow button and its tooltip with the three modes](media/quicksettings.png)

- Left-click a button: the next mode; right-click: back. Greyed out in combat.
- A click sends the setting to the whole team (message `QSET:<id>:<value>`), so every
  window with the module takes it over.
- Shift + drag moves the box, Shift-right-click opens its settings. Each button can be
  switched off there.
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
}
```

**Needs** an MMT with the team windows API (`MMT.TeamWindow`, `MMT.ShowHere`) and
`MMT.SetFollowMode`. These are not in a released MMT yet. On an older MMT it still loads,
says in chat what is missing, shows the box on every client, and the Follow button does
nothing.

## MMT_TeamWatch

![Team Watch: cast bars on the party frames, recent abilities to their left](media/teamwatch.png)

- **Cast bars** on each party frame: on the frame (over the power bar), below or above it;
  spell icon left, right or off; spell name, time left, "Interrupted"; height, width,
  offsets and colours. Default: on the frame, icon on the left.
- **Recent activity**: the abilities each member used last, as icons beside the frame. The
  newest has a gold edge, older ones slide out and fade. Direction (left, right, up, down),
  icons shown, size, spacing, fade and slide time. A red cross marks an interrupted cast.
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
  character's Team Watch sends the spells it finished to the team (message
  `TWI:<id>,c<id>,...`, at most one a second): an instant adds its icon, a cast-time spell
  (`c`) names the icon the game event already showed, so the ignore list can remove it.
  **Install it on every account.**
- Bars and icons sit one frame strata above the party frame. Edit Mode reshuffles the party
  frames' levels within their own strata, and anything at that strata stopped drawing
  until a /reload.
- A check four times a second puts a bar right if a cast start or stop event was missed.

## License

GPL-3.0, like MMT.
