# Lap Racer

A 3D driving game made with [Godot 4.8](https://godotengine.org). Drive a lap of the circuit and beat your best time.

![The car in the first corner](docs/screenshot.png)

## Play
1. Install Godot 4.8 or newer.
2. Open `car-game/project.godot` in Godot and press F5. The first start takes a little longer while it prepares the graphics.

| Key | Action |
|---|---|
| W A S D or arrow keys | Drive, brake, steer |
| Space | Handbrake |
| R | Back to the track |
| M | Sound on or off (starts off) |
| F11 | Full screen |

## Tests
Run `node tests/run.mjs`. The [testing plan](docs/testing-plan.md) says what it checks.

## On a phone
Open the [browser version](https://racer.dekolor.ro) and turn the phone sideways. The car keeps its own speed: steer with the arrows on the left and brake on the right. The menu button has the choices for tilt steering, a gas pedal and steering help.

## Credits
The car model is by Eric Chadwick, licensed CC BY 4.0. The scanned textures and nature models are from [Poly Haven](https://polyhaven.com), CC0. Full details are in [car-game/CREDITS.md](car-game/CREDITS.md).
