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
| Jab (left hand) | J | Touch the inner half of the right side (it fires the moment you touch) |
| Cross (right hand) | K | Touch the outer half of the right side |
| To the body | hold Shift with J or K | Tap low instead of high |
| Cover up | hold Space | Hold the COVER pad at the bottom middle |
| Help him up when down | any key | Tap fast |

## What's in it

- **Menu**: two computer boxers spar behind it.
- **Fight**: one 60-second round against the computer boxer. KO if he
  doesn't beat the count of 10, TKO on three knockdowns, otherwise a decision
  on damage landed.
- **Heavy bag**: practise punches; the number shows each punch's damage.

Damage comes from how fast the glove is moving when it lands (light taps do
nothing). Head shots rock a boxer (wobble), and another big one drops him.
Damage to the head builds up all fight. Punching and covering up cost
stamina; a tired boxer's punches and guard get slower and weaker. Covering
up blocks punches, but a guard held too long starts to sag.

## Where things are

| File | What it does |
|---|---|
| `scripts/boxer.gd` | The boxer's body, springs, punches, stamina, damage, knockdowns |
| `scripts/poses.gd` | The ghost poses (guard, cover up, jab, cross) as angles you can edit |
| `scripts/ai_boxer.gd` | The computer boxer |
| `scripts/player_controller.gd` | Keyboard controls |
| `scripts/touch_controls.gd` | iPhone two-thumb controls |
| `scripts/camera_rig.gd` | Over-the-shoulder camera and knockdown views |
| `scripts/fight.gd` | Round clock, the count, KO and decision |
| `scripts/hud.gd` | Stamina bars, clock, messages |
| `scripts/hit_fx.gd` | Hit freeze, thud sound, phone buzz |
| `scripts/ring.gd`, `scripts/heavy_bag.gd` | The ring and the bag |
| `tests/test_runner.gd` | Automatic checks run from the command line |

Good numbers to try changing first: `MOVE_SPEED`, `PUNCH_EXTEND_TIME`,
`DAMAGE_SPEED_FLOOR` and the stamina costs at the top of `boxer.gd`, and the
computer boxer's `skill` (0 to 1) in `main.gd`.

## Automatic checks (optional)

From this folder, with Godot on your PATH:

```
godot --headless --path . --fixed-fps 60 -- --mode=fight --autoplay --test=fight --quit=70
```

runs a full computer-vs-computer round and prints punches, knockdowns and the
result. `--mode=bag --test=punch --quit=8` prints punch speeds and damage on
the bag.
