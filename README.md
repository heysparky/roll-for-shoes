# Roll for Shoes — Foundry VTT System

A Foundry VTT v14 game system implementation of [Roll for Shoes](https://rollforshoes.com/) by Ben Wray.

Written by Claude.ai
Designed by heysparky (Karen McMullan)

Assets
- Game System Image by Linnaea Mallette (https://www.publicdomainpictures.net/en/view-image.php?image=390097&picture=tennis-shoes)
- Call for Roll [svg](https://thenounproject.com/icon/running-shoe-7236490/) by [MihiMiki](https://thenounproject.com/creator/berlianahadi3/)

## Features

- Skill trees that grow in play
- All-sixes advancement detection with child skill prompts
- XP tracker (earned on failure, spent for advancement re-rolls)
- Named status modifiers (positive & negative)
- NPC mode: **Fixed** (static difficulty) or **Full** (skills, XP and statuses)
- Difficulty tracker the GM sets and everyone sees
- Opposed rolls, from a macro for now
- **Themes**: change the look for everyone with one setting
  - Vellum (default): oxblood and gold
  - Dark Factory: steampunk
  - Clean Light

## Installation

In Foundry, go to **Game Systems → Install System** and paste this manifest URL:

```
https://raw.githubusercontent.com/heysparky/roll-for-shoes/main/system.json
```

This starts working once the first GitHub release is published. Until then, clone the repo as below.

Requires Foundry VTT v14.

## Development

Clone the repo into Foundry's `Data/systems` folder. There is no build step.

```bash
cd path/to/foundry/userData/Data/systems
git clone https://github.com/heysparky/roll-for-shoes.git
```

How the code works, and how to add a theme, is in [CLAUDE.md](CLAUDE.md). Notes on Foundry itself are in [Foundry-v14-API.md](Foundry-v14-API.md).

## License

The Unlicense
