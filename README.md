# kitejump-garmin

A Garmin Connect IQ watch app that estimates the **vertical height of kitesurf jumps**.
Built for the Garmin Descent G1 / G1 Solar (device id `descentg1`), written in Monkey C.

> Work in progress. Heights are estimates from hang time (`h = g * T^2 / 8`), not measurements.
> A jump that travels sideways hangs as long as a high one, so flat jumps read too high.

**Version 0.1.0** (pre-release). The version is shown on the watch Status screen and set in
`app/resources/strings/strings.xml` (Connect IQ manifests have no version field).

## Why this exists

I kitesurf with a Garmin Descent G1 Solar. Surfr, the popular kitesurf tracking app, no longer runs its
current Garmin app (Surfr 4) on the Descent G1. Its own support pages list the G1 with the oldest
96 KB-memory watches, which stay on a separate "Legacy" app instead. I wanted a simple way to get a rough
jump height on my own wrist, without paying for an app and without depending on one, so I built this.

It is a hobby project. It is not affiliated with or endorsed by Surfr or Garmin.

## How it works

- Reads the watch accelerometer (about 26.4 samples/s on this watch) and looks for a takeoff,
  a drop towards weightlessness, then a landing hit.
- Ignores "jumps" when GPS speed is too low (wrist movement on the beach, waiting).
- Three sensitivities (Low / Medium / High) plus a dry-land Test mode.
- Records an activity with raw accelerometer and gyroscope data, GPS speed, and developer fields
  (jump height, count, best, average, skipped jumps, START-button markers).
- Press START on the main screen right after a real jump to mark it; used to tune the detector.

## Layout

| Folder | What it is |
| --- | --- |
| `app/` | The KiteJump app |
| `probe/` | Sensor probe used to measure sample rate and noise |
| `recorder/` | Raw sensor recorder used in early tests |

## Building

Install the Connect IQ SDK and the Monkey C extension for VS Code, create your own developer key,
then build for `descentg1`. The key is never part of this repository.

## Data (not in this repository)

The app records each session to a FIT activity file on the watch. Those files are **not** stored here,
because they contain GPS tracks of where the rider was. They hold, per session:

- raw accelerometer and gyroscope samples (about 26.4 samples/s on the Descent G1),
- GPS speed once per second,
- developer fields: jump height, jump speed, session best / average / count, skipped jumps,
  and a marker each time START is pressed after a real jump.

To tune the detector, record your own sessions, copy the `.fit` files from `GARMIN/Activity` on the watch
and decode them with a FIT library (for example `fitdecode` for Python). The `data/` folder and all `.fit`
files are listed in `.gitignore` so they are never committed.

## Licence

MIT. See [LICENSE](LICENSE). Use it, change it, share it.
