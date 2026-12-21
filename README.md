# Lights Out: Night Shift

Round-based horror escape. Every round generates a brand-new school maze. Repair 6 generators to open the exit while Mr. Snuggles (a teddy bear with glowing red eyes) patrols, hunts on sight, and searches where it last saw you. Hide in lockers, sprint, and manage your flashlight battery.

## What's in this folder

- `LightsOut.rbxlx` is the place file. Open it in Roblox Studio with **File > Open from File**.
- `src/` holds all the code, as a [Rojo](https://rojo.space) project (`default.project.json`). Use it to keep the code in this repository and sync it into Studio with `rojo serve`.
- The map, lighting and UI are all built by code when the game starts, so press **Play** to see the world. In Edit mode the place looks empty.

## Setup (about 15 minutes)

1. Open `LightsOut.rbxlx` in Roblox Studio, then **File > Publish to Roblox** as a new experience.
2. **Game Settings > Security**: turn on **Enable Studio Access to API Services**, so saving works in Studio.
3. In the [Creator Hub](https://create.roblox.com), open the experience, go to **Monetization**, and create these Game Passes and Developer Products. The prices below are suggestions.
4. Paste each ID into `ReplicatedStorage > Shared > Config` (`src/shared/Config.luau`). Any item left at `0` shows "not set up yet" instead of a purchase prompt.
5. To test pass perks in Studio, set `Config.StudioOwnsAllPasses = true`. Set it back to `false` before publishing.
6. Make an icon and thumbnails. The intro camera shots are good places to take screenshots from.
7. Max players: 6-10. Complete Roblox's maturity questionnaire honestly (it has mild fear/jumpscares).

### Game Passes
| Config key | Name | Suggested price |
| --- | --- | --- |
| `VIP` | VIP | R$ 249 |
| `BrightFlashlight` | Bright Flashlight | R$ 149 |
| `MarathonLungs` | Marathon Lungs | R$ 99 |
| `MonsterSense` | Monster Sense | R$ 199 |

### Developer Products
| Config key | Name | Suggested price |
| --- | --- | --- |
| `SecondChance` | Second Chance | R$ 25 |
| `Batteries` | Fresh Batteries | R$ 10 |
| `CoinsSmall` | 400 Coins | R$ 35 |
| `CoinsLarge` | 3,000 Coins | R$ 199 |

## Lighting

- Darkness by default. The only light comes from motivated sources: flickering lamps, red emergency lights, your flashlight
- The facility lights up as you repair generators, so light becomes the reward
- Red eye-lights on the monster: you see two red dots before you see the shape
- Warm, safe-feeling lobby to contrast with the cold facility

Lighting Technology is set to **Future** in the place file. Each zone's colour grade and the intro shots are set in the server code, so they're easy to tweak.

## Before you advertise (from the top Roblox dev videos)

- Playtest with friends and fix the bugs first. Roblox judges a game partly on its first ad results.
- Test on a phone (Studio: **Test > Device**). Mobile problems are the top cause of dislikes.
- Ads: try a few days at a small daily budget, then watch Day 1 / Day 7 retention and average play time in Analytics before spending more.
- Update quickly while the game is growing.

## Code map

- `src/server/Main.server.luau` sets up lighting, data, the game loop and purchase handling.
- `src/server/DataService.luau` handles saving (retries, autosave, shutdown save, and never overwrites a save that failed to load).
- `src/server/MonetizationService.luau` handles game passes, developer products (with safe receipt processing) and timed boosts.
- `src/server/MapKit.luau` and `LightingKit.luau` hold the world-building and lighting helpers.
- `src/client/` has the HUD, shops, intro cinematic (`Cinematic.luau`) and UI kit (`UIKit.luau`).

## v2 changes (graphics, UI and performance overhaul)

- GlobalShadows off for the indoor map (big performance win); only some red emergency lights and your flashlight cast shadows. Shadow-casting parts cut from 611 to 154.
- Ambient raised slightly so it's dark but readable. Two-tone corridor walls, posters, papers, chairs, bins, highlighted generators with hazard stripes, moonlight shaft at the exit.
- New HUD: round chip, 6 generator pips that light up, battery/stamina bars, round thumb buttons for sprint/flashlight, monster sense meter, tile menu, store with badges.
- Simulated headlessly against a mock Roblox engine: zero script errors, every button pressed, every game pass and product purchase checked (including duplicate receipts).

## v3 changes (retention + polish)

- Free **Gifts** menu: playtime gifts unlock after 2 to 40 minutes in a session, with a red badge on the tile when one is ready. Claims are checked on the server, so they can't be cheated.
- Daily login calendar: 7-day streak with a big day-7 reward that pops up when today's reward is waiting.
- The monster is creepier: one glowing eye and one button eye, a toothy torn grin, stuffing spilling out, and a red gaze light that shows where it's looking. Once all generators are on, a path leads to the exit.
- Confetti burst on big wins (finishing, escaping, surviving, rebirthing).
- Reward amounts live in `Config.Rewards` (src/shared/Config.luau). Keep them well below your Robux packs.
- Re-tested in the headless simulator: zero script errors; gifts can't be claimed early, twice, or with bad input; the daily reward only works once per day.

## v4 changes (launch readiness)

- **See HANDOFF.md** for a step-by-step publish guide for a Roblox developer: which IDs to create, a test checklist and Roblox's launch requirements.
- Session-locked saving: server hopping can no longer load an old save. Older saves upgrade automatically.
- Every remote is rate-limited and error-safe.
- Settings menu (gear, top-right): low-graphics mode, sound on/off, guide path on/off, and a box for redeem codes.
- Redeem codes, badge hooks, and Roblox analytics (onboarding funnel and economy events).
- Fixed: turning a setting off didn't save.
