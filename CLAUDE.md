# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Non-Negotiables

- If a Foundry API pattern isn't in `Foundry-v14-API.md`, search before writing, not after
- If a call can't be verified, flag it explicitly rather than guessing
- Always write a descriptive commit message
- Docs stay in three files: `README.md` (for people), this file (how the system works, and its rules) and `Foundry-v14-API.md` (how Foundry works). Update these instead of adding new `.md` files. History belongs in git, not in a milestones list

## Project Overview

Roll for Shoes is a **Foundry VTT v14 game system**, not a module: it lives in `Data/systems/`, uses `system.json`, and its template paths start with `systems/roll-for-shoes/`. It is pure JavaScript, Handlebars and CSS with no build step, no package.json and no external dependencies. Foundry loads the files directly.

`bash scripts/check.sh` runs the mechanical checks; run it before pushing. CI runs the same script on every push and pull request; see the script for what it covers. Everything above "This repo's own checks" is shared with SceneForge, so a change there has to go to both repos.

To develop, copy or symlink the repo into your Foundry `Data/systems/roll-for-shoes/` folder and reload Foundry in the browser.

## Pull requests and deploys

Commit to a branch, push it by name and open a pull request, so the user can test each change before it reaches `main`. The user does all merges, tags and releases. A release is tagged with exactly the version (for example `0.1.0`, no `v`) and has `system.json` and `system.zip` attached; CI fails it otherwise. Bump `version` and the version in the `download` URL together.

Deploys to the user's live Foundry server are automatic (`.github/workflows/deploy.yml`), so never ask the user to deploy or press **Run workflow** to test a PR:

- Opening or updating a PR puts its branch on the server once the checks pass. A PR with merge conflicts doesn't deploy until they're fixed.
- Merging deploys `main`. Closing without merging puts `main` back, unless the server is showing another open PR.
- The server shows one version at a time and the latest deploy wins, so say so if another PR is open.

After pushing, tell the user what to try in Foundry once the deploy finishes. They need to refresh Foundry, or restart the server if `system.json` changed.

## Game rules (constants in `src/helpers/config.mjs`)

- Every character starts with "Do Anything 1", which can't be deleted
- Roll as many d6 as the skill's level and add status modifiers. Meet or beat the DC; ties go to the roller
- All sixes: the player names a new child skill, one level higher. Whether the name fits the action is up to the table, not the code
- Failure earns 1 XP
- Spending 1 XP per **non-six** die turns every die to a six. That buys a new skill only; it never changes the result of the roll

| `difficultyMode` | Easy | Medium | Hard | Elite | Legendary | Mythic |
|---|---|---|---|---|---|---|
| `standard` (default) | 3 | 6 | 9 | 12 | 15 | 18 |
| `moreXp` | 4 | 8 | 12 | 16 | 20 | 24 |

## Source layout

```
roll-for-shoes.mjs               Entry point: every hook, sheet registration, socket listener
src/
├── apps/
│   ├── dc-tracker.mjs           RfsDcTracker: difficulty card for all users; only the GM can change it
│   └── pc-display.mjs           RfsPcDisplay: portraits of the actors in the PC folder
├── data/actor-data.mjs          TypeDataModel schemas (CharacterData, NpcData)
├── documents/actor.mjs          RfsActor: skill, XP, status and item changes; roll history (last 50, in a flag)
├── helpers/
│   ├── config.mjs               RFS constants, DC tiers, theme list
│   ├── settings.mjs             Settings, applyTheme(), buildAdvancementCardContent()
│   └── templates.mjs            Template preloading, Handlebars helpers
├── rolls/skill-roll.mjs         RfsSkillRoll: all skill roll logic
├── sheets/
│   ├── token-sheet.mjs          RfsTokenSheet: default sheet, frameless, floats over the token
│   ├── character-sheet.mjs      Classic character sheet, selectable per actor
│   └── npc-sheet.mjs            Classic NPC sheet, fixed or full mode
└── ui/
    ├── roll-splash.mjs          RollSplash: full-screen flourish after a roll
    └── roll-verdict-dialog.mjs  RfsVerdictDialog: claim a skill or spend XP
styles/                          rfs-base.css defines the variables; one file per surface; themes/ overrides
templates/                       Handlebars files, in the same groups as src/
```

## How it works

### Rolling

1. Clicking a skill calls `RfsSkillRoll.roll(actor, skill)`. Players roll from their own sheet; the GM doesn't start it.
2. `_resolveDifficulty()` uses `options.difficulty` if it was passed, otherwise the `globalDc` setting. There is no per-challenge DC.
3. Dice So Nice shows the dice if it's installed; otherwise Foundry's dice sound plays.
4. A failure adds 1 XP. Every roll is added to the actor's history.
5. `RollSplash.show(kind)` runs for the roller, and for others through the socket if `splashAudience` says so.
6. `RfsVerdictDialog` opens only when there is something to do: all sixes, or a failure with enough XP to spend. A plain success shows the splash only.

Gaining a skill posts a public `.rfs-advancement` chat card with no buttons. Players always name their own skills.

**XP cost** is `nonSixCount`, not `dice.length`. `roll()` passes it to the dialog as `xpCost`, so the number shown and the number spent stay the same.

`RfsSkillRoll.opposed()` posts a card comparing two actors and gives the loser 1 XP. Nothing in the interface calls it yet; it's reachable as `game.rfs.RfsSkillRoll`.

A full-mode NPC's skill roll is separate: `RfsNpcSheet._onRollSkill` posts a plain roll to chat with no DC, XP or verdict.

### Verdict dialog

`renderVerdict(mount, data)` draws the inside of `RfsVerdictDialog` itself. It keeps its state in local variables and replaces `mount.innerHTML` at each step, so Foundry's re-render isn't involved. The guard in `_onRender` stops it running twice. Its buttons use `data-ref` and are wired there, not in a chat hook.

### Chat buttons

Chat card buttons use `data-action` and are wired in the `renderChatMessageHTML` hook. `rfsClaimAdvancement` is on opposed roll cards. `rfsOpenSheet` is still wired, but no current card uses it.

### Difficulty tracker and portraits

- The tracker is drawn first, because the portraits measure its right edge and sit 16 px beside it.
- `globalDc` is a world setting, so only a GM can write it.
- Portraits come from the actor folder named in `pcFolder` (default "PCs", made on the first GM load). One click pans to the token and selects it; a double click opens the sheet for an owner or GM.
- Deleting an actor in that folder also deletes its tokens in every scene. Only GM clients do this.

### Sheets

- All sheets use `HandlebarsApplicationMixin(ActorSheetV2)` with `submitOnChange: true`.
- `RfsTokenSheet` is the default for characters and NPCs, and reuses the classic sheets' action handlers. How it anchors to the token is explained at the top of the file and in `Foundry-v14-API.md`.
- `sortSkillsForDisplay()` adds `depth` and `originalIndex`. Form fields must use `originalIndex`, so the display order can't scramble the stored array.
- `mergeSkillFormData()` must run in `_processFormData`. Without it, saving a skill's name wipes its `id`, `level` and `parentId`.
- `_preClose` on the classic character sheet submits the form, so an edit isn't lost when the sheet closes mid-typing.
- The classic character sheet's Roll History tab is built but commented out in the template.

### Settings

| Key | Scope | What it does |
|---|---|---|
| `theme` | world | Theme for everyone; default `vellum` |
| `npcDefaultMode` | world | Meant to set `fixed` or `full` for new NPCs, but nothing reads it yet |
| `splashAudience` | world | Who sees the splash: `roller`, `roller_gm` or `all` |
| `difficultyMode` | world | `standard` or `moreXp` DC tiers |
| `targetNamePicker` | world | How the GM picks a tier: `chips`, `menu`, `rail` or `none` |
| `syncTokenName` | world | Renaming an actor renames its tokens |
| `pcFolder` | world | Folder the portraits come from |
| `globalDc` | world, hidden | The current DC |
| `sheetTextSize` | client | Sheet text size |

### Socket

The only message is `splashShow`, on `system.roll-for-shoes`. `"socket": true` must stay in `system.json`; changing it needs a server restart, not just a refresh.

## Styles and themes

- `rfs-base.css` defines the variables on `:root`. Shared stylesheets use only variables defined there, because one that only a single theme defines makes text vanish in the others.
- A theme overrides variables inside `[data-rfs-theme="<id>"]`, which `applyTheme()` sets on `<body>`. A variable built from a theme variable has to be set on the component, not `:root`, or it never picks up the theme.
- Class names start with `rfs-` and follow BEM. No hardcoded colours or sizes outside the variables.
- `.rfs-verdict` rules are scoped under that class to beat Foundry's own element styles.

**To add a theme:**

1. Create `styles/themes/<id>.css` with the overrides inside `[data-rfs-theme="<id>"]`.
2. Add `"<id>": "RFS.Theme.<Name>"` to `RFS.themes` in `src/helpers/config.mjs`.
3. Add the file to `styles` in `system.json`. Missing this gives a theme that can be picked but does nothing, with no error.
4. Add the name to `lang/en.json`.
5. Look at every screen in the new theme.

## Still to do

- `RfsTokenSheet` needs testing at the table
- Portraits in `RfsPcDisplay` don't always show correctly. One likely cause: the `createActor` hook redraws them only for GMs, so players miss new characters
- The advancement card's second line reads the same for a natural all-sixes and an XP purchase (`Meta` and `MetaXp`)
- Later theming means colour settings plus a GM-supplied image, not generated art
