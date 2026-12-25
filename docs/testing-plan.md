# Testing plan

Every change goes through a pull request. The tests run by themselves on each pull request. GitHub blocks the merge until they pass and the branch includes the latest `main`. After a merge, GitHub builds the browser version, checks its files and puts it online.

## Run the tests

```
node tests/run.mjs
```

This needs Node 22 or newer, Godot 4.8 and Chrome or Edge. The browser version also needs `web_nothreads_release.zip`, from the Godot 4.8 export templates, in `export-files/`. Everything runs without a window or sound and at low priority. The first run takes about four minutes.

- Give the path to Godot first if it is not found: `node tests/run.mjs path/to/godot`
- Run one part only: `node tests/run.mjs game`, `node tests/run.mjs web`, or a name from the first table, such as `node tests/run.mjs crashes`

## The game, on every pull request

A small driver in `tests/game.gd` plays the real game with the same controls as a player. The parts run side by side.

| Name | What we check | Why |
|---|---|---|
| `files` | Every script, scene and shader loads | One typing mistake can stop the game |
| `start` | The game runs for 5 seconds with no errors | Some mistakes appear only while the game runs |
| `handling` | 0-100 km/h in 6.0 to 6.6 s, 120 to 126 km/h after 12 s flat out, never above 135 km/h | The car must keep its feel |
| `handling` | The car stays upright in 3 seconds of full lock, left and right, at 40, 80 and 120 km/h, with the throttle, the brake and the handbrake | The car must never tip over |
| `handling` | The road surface and the physics ground are both 0.03 m high | The car would float or sink |
| `track-lap` | A lap on the track is counted, takes 31.5 to 35 s and never counts as grass. The grass on both sides does | Lap times are the point of the game |
| `pit-lap` | A lap through the pit lane is counted and never counts as grass | The pit lane is part of the circuit |
| `crashes` | The car hits eight walls and buildings at 90 km/h, does not pass through, stays upright and can back off | The player must never get stuck |
| `recovery` | A car on its roof is put back on its wheels, and R puts the car back on the track | The player must never get stuck |
| `sound` | The game starts muted, and M turns the sound on and off | The game must start silent |
| `phone-controls` | Tilt steering in every screen direction, several fingers at once, sliding between buttons, pause, and buttons that fit seven screen sizes | Phones differ a lot |
| `phone-laps` | Laps by touch and by tilt, with and without steering help, are counted and never count as grass | The game must be easy on a phone |

The limits are a little wider than today's numbers. If a change to the feel of the car is intended, change the limits in `tests/game.gd` in the same pull request.

## The browser version, on every pull request

| What we check | Why |
|---|---|
| `web/build.mjs` finishes with no errors | The same build goes online |
| No file is over 25 MB | Cloudflare refuses larger files |
| The parts join into files of the size the page expects | The game would not load |
| The page starts in Chrome with no errors, the loading screen goes away and the game keeps drawing | Some mistakes appear only in the browser |
| The same page test for the phone version: it waits behind the menu, and Drive starts it | Phones load a lighter game of their own |
| `web/shaders.json` and `web/phone-shaders.json` have every shader the game uses | Missing shaders cause stutters in the first lap |

The test machines have no graphics card, and drawing the game without one takes many minutes. So the page test prepares every shader and runs the game, but skips the painting itself. It cannot see a wrong picture.

### When a shader list is out of date

This happens after a change to a shader or a material, and after a new Godot version. Record the list again on a computer with a graphics card:

1. `node web/build.mjs path/to/godot --record`
2. `node web/serve.mjs`
3. Open `http://localhost:8060/?record` in Chrome and drive a full lap, with some skids and some grass.
4. Wait until the browser console says `RECORDED`, then commit `web/shaders.json`.
5. Do the same for phones at `http://localhost:8060/?record&phone`, and commit `web/phone-shaders.json`.

## By hand

Do these before a merge that changes how the game looks, sounds or runs.

| What to check | Why it is not automatic |
|---|---|
| The picture, on the desktop and in the browser: light, colours, shadows, motion blur | It needs a graphics card and a person to judge it |
| At least 90 fps at 1080p on an RTX 4060 Laptop | It needs that computer |
| How the car feels, and how the engine sounds | It is a matter of taste |
| The browser version in Firefox and Safari | The tests use Chrome only |
| The phone version on a real iPhone and Android phone: loading, speed, tilt, sound | It needs real phones |
| F11 changes to full screen | The tests run without a window |

After a merge, open https://racer.dekolor.ro once and drive a few corners.
