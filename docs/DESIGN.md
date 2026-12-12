# Wobbly Welder: Design Doc

A calm, tactile welding game in the spirit of PowerWash Simulator. The joy is in
watching a messy, mill-scaled pair of plates turn into a clean joint with a neat
"stack of dimes" TIG bead, and in getting a better score each time.

Status: living document. Sections marked **(open question)** need a decision from Ash.

---

## 1. Platforms and tech

| Target | How |
| --- | --- |
| Steam (Windows / macOS / Linux) | Godot desktop export |
| itch.io | HTML5 (web) build + desktop zips |
| Android / iOS | Godot mobile export (landscape) |

- **Engine:** Godot 4.7, GDScript only (keeps the web export simple, no C#).
- **Renderer:** GL Compatibility on every platform, so web, low-end phones and desktop all look the same.
- **Base resolution:** 1280x720, `canvas_items` stretch with `expand` aspect so wide phones just see more bench.
- **Art:** procedural for now (drawn with `_draw()` and generated images). No external assets needed to play.
- **Audio:** procedural (generated noise loops for the arc, grinder, wire wheel, spray, rod dabs). Real recordings can replace them later.
- **Music:** three original loops, composed and synthesised by `tools/music/compose.py` (no samples, no third-party licences): *Shop Floor Shuffle* (menu, oom-pah kazoo swing), *Bench Time* (campaign, mellow vibes) and *Bead Runner* (endless, sneaky caper). The endless track avoids a hard backbeat since dab timing is deliberately irregular. Music dips while the grinder or wire wheel runs. Volumes for music and sound effects are saved and set from the "Turn it up!" panel (main menu music button, campaign pause → Sound). Re-run the script to regenerate `assets/music/*.ogg`.

## 2. Camera / view

2D top-down view of the plates lying on the welding bench. **(open question: 2D top-down vs 3D first-person; building 2D for now.)**

## 3. Controls (touch + mouse from day one)

| Action | Mouse / keyboard | Touch |
| --- | --- | --- |
| Use tool (grind, wire wheel, spray, wipe, strike arc) | Hold left mouse and drag | Hold one finger and drag. The tool sits a little above the finger so you can see it |
| Dab filler rod (TIG) / rhythm tap | `Space`, right mouse button | Tap the big **DAB** button with the other thumb |
| Pick tool | `1`–`5` or toolbar buttons | Toolbar buttons |
| Next stage | `Enter` or **Next** button | **Next** button |
| Pause / back | `Esc` | Back button |

Rule of thumb: one hand steers, the other hand feeds filler. This is the same in campaign welding and in rhythm mode, so skills carry over.

## 4. Game modes

### 4.1 Campaign (the core)

Each level is a job card:

- **Joint:** e.g. single-V butt, square butt, T-joint fillet, lap, outside corner, pipe (later).
- **Material and thickness:** mild steel 6 mm, stainless 3 mm, aluminium 4 mm...
- **Prep spec:** bevel angle, root face (land), root gap.
- **Weld spec:** weld size / cap width, reinforcement height, number of passes.

The player works through three stages. They can move on whenever they like; anything left undone costs points.

**Stage 1. Prep (angle grinder), seen end-on**
- The view looks along the joint at the ends of both plates, so the bevel angle is something you see, not a number.
- Point to tilt the angle grinder: the disc pivots at the root of the plate you're over (12° to 55°). Hold to grind; after a moment to settle the aim, the disc rides on the metal and cuts in steadily, with sparks and a whine. The plate you started on stays locked until you let go.
- Change the tilt mid-way and the face comes out faceted. Keep going too long and you grind away the root face (land).
- When you move on, each plate's bevel carries over to the bench view as a bright ground band as wide as the bevel.
- Score per plate: face angle within tolerance (55%), root face left at the spec (30%), flat face with no facets (15%). The results explain what to change ("too flat, hold the grinder more upright", "stop sooner").

**Tutorial vs later jobs.** Job 1 is the tutorial: it shows dashed target lines, the live tilt angle, the angle gauges, the chalk lines and the cleaning % gauges. Later jobs hide all of those (the weld stage keeps its heat dial and progress), so players judge the bevel and the cleaning by eye instead of grinding a number up to 100%.

**Stage 2. Clean**
- **Wire wheel:** strips mill scale and rust inside the clean zone (~15 mm each side of the joint; chalk lines mark it on the tutorial job). Satisfying grey-to-silver reveal.
- **Acetone:** spray to wet oily spots. Wet areas slowly evaporate.
- **Rag:** wipe wet areas to lift oil. Wiping dry oil does nothing, so the player has to spray then wipe.
- Score: % of zone free of scale, % of oil removed.

**Stage 3. TIG weld**
- Hold to strike the arc; the auto-darkening helmet kicks in (screen darkens, puddle glows).
- Heat builds where the torch dwells. Puddle forms once the metal is hot enough; puddle size grows with heat.
- **Puddle and input buffer:** the puddle is a blob of molten metal with its own heat, so it grows and shrinks over about a quarter of a second instead of jumping with every flick of the pointer. While the arc is on, the torch also eases along the joint toward the pointer at no more than 10 mm/s, so a jerky mouse or a thumb skipping on the screen doesn't throw the arc onto cold metal. Across the joint it follows almost directly, so weaving still works. If the pointer stays more than 8 mm away for 0.12 s, that's a deliberate move and the torch goes straight there. A finger lift of up to 0.12 s keeps the arc going. Dabs only take, and fusion only spreads, where the metal under the arc is actually molten, so racing ahead still gives cold dabs.
- **Dab** the filler rod into the puddle to add metal. Each dab leaves a ripple: a good rhythm and steady travel give the classic stack of dimes.
- Travel too fast: narrow, cold bead, lack of fusion at the toes. Too slow: wide, overheated, heat tint spreads, burn-through.
- Arc on without filler: the puddle eats base metal (undercut / concave bead).
- Dabbing a cold puddle: rod sticks, no metal added, penalty.
- Wide joints need a **weave** so the puddle wets both toes.
- Score: full length welded, both toes fused, right amount of filler (weld size), consistent ripple spacing, heat control.

**Scoring and stars**
- Every level has a max score (level 1: 10,000) split across Prep, Clean and Weld.
- Imperfections deduct points and are listed on the results screen ("Bevel 4° too steep on left plate", "12 mm of undercut", etc.).
- Stars: ★ 50%, ★★ 75%, ★★★ 90% of max. Best score and stars saved per level.

**Job variety (built).** 23 jobs in 4 chapters (`scripts/campaign/levels.gd`). Each job card only lists what differs from the defaults, and jobs unlock in order once the previous one has a star. The knobs that make jobs feel different:

- **Joint:** single-V butt (full prep stage), square butt (thin sheet, no grinding, burns through sooner), lap fillet (the top plate's edge melts first, so aim toward the bottom plate or you melt the edge away), T fillet (more metal soaks up heat; hug the wall and you undercut it). Fillets have no prep stage and a fillet leg instead of a bevel.
- **Material** (`materials.gd`): mild steel; stainless (holds heat, heat tint costs double); aluminium (needs lots of heat, then the whole plate soaks it up so you must speed up as you go; white oxide to wheel off); titanium (see Gas below).
- **Root gap:** even, wide, taper, pinch or wavy ("Steve's work"). A wider gap needs more filler, burns through sooner, and the arc has little to bite on in the middle, so you weave to the edges.
- **Coating:** mill scale, heavy rust, fluoro pink paint (slow to wheel off), grime, oxide. Titanium's oil spots are "finger grease".
- **Tacks:** already in the joint; melt them in and don't pile filler on them.
- **Draught:** gusts through the roller door push the shielding gas off the puddle (wind streaks warn you). Weld through a gust and you get pinholes; let go of the arc and wait it out. Post-flow gas (arc off, torch held down) is pushed less.
- **Gas cover and titanium:** the gas cloud follows the cup and keeps flowing for 3 s where the arc stops. Hot titanium outside the gas oxidises: silver, straw, blue, purple, grey. Some titanium jobs have a trailing shield. Jobs where gas matters score a separate Gas section.

Scores are always out of 10,000: prep 3000 / clean 2000 / weld 5000, with no-prep jobs moving prep points to clean and weld, and gas jobs taking 2000 to 2500 for Gas. `tests/tune_levels.gd` sweeps a scripted welder (`tests/bot.gd`) over every job to confirm each can be 3-starred; `run_tests.gd` keeps the winning settings as a regression check.

**Tone.** Playful shop banter throughout (`scripts/ui/quips.gd`): a foreman's sticky note on work orders (Steve the apprentice and his grinder habit, Gazza the foreman, Big Kev), funny results headlines per star count, toasts for cold dabs, burn-through, gusts and titanium going blue, menu taglines.

Still to come: multi-pass, pipe, positional welds, amperage pedal, tungsten contamination, upgrades (better discs, bigger cup).


### 4.2 Endless weld

Not a rhythm game: there is no beat or tempo. The Guitar Hero comparison is only about "markers arrive, you react".

- Side-on (horizontal) view, no prep or clean. The torch sits on the right of the screen and the joint scrolls in from the left.
- **Steer:** right thumb drags up/down (or move the mouse up/down) to keep the puddle on a wandering joint.
- **Wide sections** need a weave: the puddle has to touch both edges. A dotted pink zig-zag on the joint shows the weave to follow, "WEAVE AHEAD" warns before it starts, and travel slows while weaving. An edge counts as wetted for a short stretch of travel after the puddle last touched it, so a steady side-to-side swing keeps both edges good.
- **Live feedback:** the ring round the puddle is split in two. Its top half shows the top edge, its bottom half the bottom edge: green while the puddle is wetting that edge, flashing red with an arrow when it isn't.
- **The bead looks like a TIG bead:** a rounded silver bead with oxide colours at the toes, fine freeze ripples and a bold dime for every dab. Bad welding shows in the bead itself: missed markers leave sunken dips, stray dabs leave blobs, cold-lapped stretches go dull grey and off-joint stretches go dark and sooty, with the unfused gap still showing beside them.
- **Filler markers sit on the joint itself** where metal is needed. Their spacing wanders and sometimes they vanish on tight sections, and travel speed surges and eases, so the timing is never regular. Dab (left thumb on the DAB button, Space, or click) as each marker reaches the weld pool: Perfect / Good / Miss.
- Travel speed slowly creeps up.
- A **bead quality** meter drains on missed spots, stray blobs, and drifting off the joint; refills on perfect dabs. At zero the run ends.
- Combo multiplier up to x4. High score saved.

### 4.3 Robot mode (planned, not built yet)

- A welding robot travels along a long joint at a steady speed.
- Defects (rust, oil, spatter, mill scale, tack bumps) appear on the joint ahead of it.
- The player switches tools to fix each defect before the robot reaches it. Each defect needs the right tool (grinder for tacks/spatter, wire wheel for rust, acetone + rag for oil).
- Defects that reach the robot cause a weld flaw; three flaws ends the run.
- Travel speed and defect rate increase over time. Goal: high score.

## 5. Code layout

```
project.godot
scenes/                 tiny .tscn files that just attach a root script
scripts/autoload/       GameState (save data, level list), Sfx (procedural sounds), Music (tracks, buses, volume)
scripts/core/           shared helpers (input, surface grids)
scripts/campaign/       level data, plate surface sim, weld sim, scoring, level scene
scripts/rhythm/         endless weld mode (track, bead, timing judge, scene)
scripts/ui/             menus, results
tests/                  headless logic tests: godot --headless --script res://tests/run_tests.gd
docs/                   this doc
```

The simulation (surface cells, weld samples, scoring) is plain GDScript classes with no rendering, so it can be unit tested headless and tuned without the UI.

**Performance (web especially):** GDScript is slow in the browser, so scenes draw on layers (`Painter`) and only redraw what changes. Static scenery (bench, props, plates, menu backdrop, endless-mode plate chunks) is drawn once; the campaign weld redraws only while the arc is on; the endless bead redraws only the chunk being welded. Glows are one textured quad (`DrawUtil.glow`), not stacks of translucent circles, and long strips go to the GPU as one pre-indexed triangle list (`DrawUtil.strip`). The web build caps devicePixelRatio at 1.5 (export preset head include).

Debug flags for the web build: `?perf` shows FPS and script time; `?autopilot` makes endless mode play itself (for screenshots and benchmarks).

## 6. Open questions for Ash

1. 2D top-down (current) vs 3D first-person.
2. Should tools be locked per stage (current: prep → clean → weld) or all available at once like a sandbox?
3. Realism level: TIG uses a hand-fed filler rod, not wire feed. The game says "dab filler". OK?
4. Monetisation / pricing model per platform (affects mobile UI: ads? one-off purchase?).
