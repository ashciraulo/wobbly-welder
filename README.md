# Wobbly Welder

A satisfying welding game in the spirit of PowerWash Simulator: bevel the plates, clean them up, and lay down a neat TIG "stack of dimes".
Built with **Godot 4.7** (GDScript, GL Compatibility renderer) for Steam, itch.io (web + desktop) and mobile.

**Play in your browser:** https://ashciraulo.github.io/wobbly-welder/

See [docs/DESIGN.md](docs/DESIGN.md) for the full design.

## What's playable now

- **Campaign, Job 1: Single-V butt joint.** Grind the bevels to the scribed line, wire wheel the clean zone, acetone and rag the oil, then TIG weld it with filler dabs. Scored out of 10,000 with a 1–3 star rating and a breakdown of every deduction.
- **Endless Weld (prototype).** Side-on view: steer along a wandering joint, weave through wide gaps, and dab filler as markers on the joint reach the weld pool. Spacing is irregular and travel speed creeps up.
- Robot mode is designed but not built yet.

## Controls

| | Mouse / keyboard | Touch |
| --- | --- | --- |
| Use tool / strike arc | hold left button and drag | drag one finger (tool sits just above it) |
| Dab filler | Space or right click | tap DAB with the other thumb |
| Pick tool / next stage | 1–5 / Enter | toolbar / Next button |

## Running it

1. Install [Godot 4.7](https://godotengine.org/download) (standard build).
2. Open this folder in Godot and press **F5**, or run `godot --path .` from here.

## Tests

The simulation (bevel, cleaning, weld heat/fill, scoring, dab timing) is plain GDScript with no rendering, so it runs headless:

```
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
```

## Web build (GitHub Pages / itch.io)

Every push to `main` builds the web version and deploys it to GitHub Pages (`.github/workflows/pages.yml`). Pages must be set to **Source: GitHub Actions** in the repo settings.

To build it yourself:

Install the 4.7 export templates, then:

```
godot --headless --path . --export-release "Web" build/web/index.html
```

Zip `build/web/` and upload it to itch.io as an HTML game. The preset uses the no-threads web build, so it works on itch without special headers.
