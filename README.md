# mmt_modules

Community modules for [MMT (Manage My Team)](https://github.com/bnetworking/MMT), the WoW
Forever multiboxing addon. Each folder is its own addon and MMT module.

Install: copy the module folders you want next to `MMT` in `Interface\AddOns` on every
account of your team, restart the game, then switch them on in `/mmt` > Modules.

## Modules

| Module | What it does |
|---|---|
| [MMT_QuickSettings](MMT_QuickSettings) | A small box on screen that switches team settings with one click. Starts with the follow mode (Train / Leader / Party). |

## MMT_QuickSettings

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
`MMT.SetFollowMode`. These are not in a released MMT yet.

## License

GPL-3.0, like MMT.
