# Bob and Weave

A Fight Night–style physics boxing game for iPhone, built in Godot 4.8.
Every boxer is an "active ragdoll": real physics bodies pulled toward a
hidden "ghost pose" by springs. Physics decides whether a punch lands and
how hard; the game only reads the result.

This is the **first playable build**: steps 1 to 8 of the build order in the
Physics boxing game plan.

## Play it on your Windows PC

1. Download Godot 4.8 (Standard, Windows) from godotengine.org and unzip it.
   No installer: just run the Godot `.exe`.
2. In the Project Manager, click **Import**, pick this folder's
   `project.godot`, then **Import & Edit**.
3. Press **F5** (or the ▶ play button at the top right) to play.

Or skip Godot: `BobAndWeave-windows.zip` holds a ready-made `BobAndWeave.exe`.
Unzip it and double-click. Windows may warn that it doesn't know the app;
choose **More info > Run anyway**.

## Play it on your iPhone

Open https://ringshark.github.io/Bob-and-weave/ in Safari and turn the phone
sideways. That page is the web build in the `docs` folder. To update it after
changing the game: in Godot, **Project > Export**, pick **Web**, click
**Export Project** (it saves into `docs`), then commit and push.

## Controls

| Action | Keyboard | iPhone (hold it sideways) |
|---|---|---|
| Step in, out, circle | W A S D or arrows | Drag your left thumb on the left side |
| Jab / cross | J / K | Flick your right thumb up-left / up-right (a plain tap is a jab) |
| Left / right hook | U / I | Flick left / right |
| Left / right uppercut | N / M | Flick down-left / down-right |
| To the body | hold Shift with a punch | Start the flick low on the screen |
| Block | hold Space | Hold the COVER pad in the bottom right corner |
| Lean (slip, duck, pull back) | hold Space + W A S D | Hold COVER and push your left thumb |
| Help him up when down | any key | Tap fast |

The right thumb works like the right stick in Fight Night Champion. You can
keep it down and flick again after sliding back to where it started.

**Counters:** lean out of the way of a punch, or block it, then hit back within
about half a second. The punch does extra damage (more after a slip) and shows
COUNTER. Keep your head moving: a lean you hold for too long gets found.

A game controller works too: left stick moves, right stick flicks punches,
left trigger aims them at the body, right trigger blocks, and X / Y / A / B
are jab / cross / left hook / right hook. The menus still need a tap or mouse.

## What's in it

- **Menu**: two computer boxers spar behind it.
- **Career**: train in the gym, then fight up a ladder of four opponents. You
  have four stats (power, speed, stamina, chin), each from 1 to 10. You get 2
  training sessions to start, 2 more for a win and 1 for a loss or draw; each
  session adds 1 to a stat. Beat all four to be champion. The career is saved
  on the device (Safari can erase a website's saved data if you don't visit
  for a while).
- **Quick fight**: one 60-second round against an average computer boxer.
  In every fight: KO if a boxer doesn't beat the count of 10, TKO on three
  knockdowns, otherwise a decision on damage landed.
- **Heavy bag**: practise punches; the number shows each punch's damage.

Damage comes from how fast the glove is moving when it lands (light taps do
nothing). Head shots rock a boxer (wobble), and another big one drops him.
Damage to the head builds up all fight. Punching and covering up cost
stamina; a tired boxer's punches and guard get slower and weaker. Covering
up blocks straights and uppercuts; hooks can get round it, and a guard held
too long starts to sag. Slip sideways against straights, duck under hooks,
or pull back from anything.

## Where things are

| File | What it does |
|---|---|
| `scripts/boxer.gd` | The boxer's body, springs, punches, stamina, damage, knockdowns |
| `scripts/boxer_skin.gd` | Wraps the character model around the physics body, and recolours it |
| `scripts/body_language.gd` | Looks only: rhythm between punches, wind-up, hip turn and follow-through for each punch, and reeling from hits |
| `scripts/arcade_boxer.gd`, `scripts/arcade_skin.gd` | "TEST: animated boxing" on the menu: recorded moves for the body, hits decided by timing and distance, physics for knockdowns |
| `art/boxing_moves.res` | The recorded moves (jab, cross, step), made by `tools/import_moves.gd` |
| `art/` | The boxer model (made with Meshy) and its textures |
| `assets/` | Full-size original files from Meshy. The game skips this folder; slimmed copies go in `art/` |
| `scripts/poses.gd` | The ghost poses (guard, cover up, jab, cross) as angles you can edit |
| `scripts/ai_boxer.gd` | The computer boxer |
| `scripts/player_controller.gd` | Keyboard controls |
| `scripts/touch_controls.gd` | iPhone two-thumb controls |
| `scripts/button_controls.gd` | The button layout for iPhone (JAB, CROSS, BLOCK, flick to slip), used in the animated test mode. Switch it on the menu |
| `scripts/camera_rig.gd` | Over-the-shoulder camera and knockdown views |
| `scripts/fight.gd` | Round clock, the count, KO and decision |
| `scripts/career.gd` | Stats, training, record, saving, and the list of opponents |
| `scripts/gym.gd` | The gym screen between fights |
| `scripts/hud.gd` | Stamina bars, clock, messages |
| `scripts/hit_fx.gd` | Hit freeze, thud sound, phone buzz |
| `scripts/ring.gd`, `scripts/heavy_bag.gd` | The ring and the bag |
| `tests/test_runner.gd` | Automatic checks run from the command line |

Good numbers to try changing first: `MOVE_SPEED`, `PUNCH_EXTEND_TIME`,
`DAMAGE_SPEED_FLOOR` and the stamina costs at the top of `boxer.gd`, and the
opponents' numbers in `LADDER` at the top of `career.gd`.

## Automatic checks (optional)

From this folder, with Godot on your PATH:

```
godot --headless --path . --fixed-fps 60 -- --mode=fight --autoplay --test=fight --quit=70
```

runs a full computer-vs-computer round and prints punches, knockdowns and the
result. `--mode=bag --test=punch --quit=8` prints punch speeds and damage on
the bag. `--mode=gym --test=career --quit=1` checks training and saving, and
`--mode=gym --test=flow --roundlen=3 --save=user://flow.cfg --quit=60` taps
through gym, fight and back. `--save=` keeps tests away from your real career.
