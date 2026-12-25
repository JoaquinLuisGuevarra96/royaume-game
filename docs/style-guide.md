# Art Bible (Pixel Art) — Royaume

Also called: **style guide**, **art style guide**, or **art bible**.  
This file is the single source of truth for pixel art in this project.  
When an existing sprite and this document disagree, this document wins and the sprite goes on the legacy list.

## 1. Visual pillars

1. **Readability first.** The shape must read at 1× (native size) and as a black silhouette.
2. **One hand, one scale.** All sprites share the 32×32 grid, the same palette, and the same light direction.
<!-- No light direction or neutral light if possible, to allow shadow generation in game. -->
3. **Flat, clean, deliberate.** No accidental pixels, no auto-anti-aliasing, no mud.

<!-- Document term already settled; no need for this: -->
<!-- ## 2. Conventional names for such documents

- **Art bible** — the common industry name. It holds written rules, annotated examples, and pass/fail criteria. Used daily by artists and reviewers.
- **Style guide / art style guide** — often the same document, or a lighter version. Answers "what should this look like?"
- **Production spec** — answers "how is it made and delivered?" (canvas, formats, naming, import). Often merged into the art bible.
- **Mood board** — reference images only. Used before direction is locked. Not a rulebook. -->

## 3. Canvas and grid

- Size: **32×32 px** for building and character icons.
- Transparent background. No solid black fill behind the sprite.
- One sprite per file in `game/assets/sprites/`.
<!-- Consider spritesheets. -->
- Align everything to whole pixels. No sub-pixel or automatic anti-aliasing.

## 4. Palette

- Use **color ramps**: 3–5 shades per material, from dark to light, with even brightness steps.
- Shift hue as a ramp gets darker or lighter (hue shifting). Keep saturation highest in the mid-tones.
- Keep **12–16 unique colors** per sprite.
- Avoid value-mud pairs: two colors with OKLab |ΔL| < 0.05 that touch.
- No near-duplicate colors (OKLab ΔE near 0).
- Pure black and pure white: 0% unless used as a deliberate accent.

### Reference palette (inn)

| Role | Hex |
|---|---|
| Roof fill | #b03838 |
| Roof shade | #7a2828 |
| Wall cream | #e8dcc8 |
| Beams / frames | #2a1c10 |
| Door | #4a3018 |
| Doorknob | #d4a840 |
| Window light | #6fa8dc |
| Window dark | #a8d0f0 |
| Chimney / stone / path | #8a8070 |
| Grass base | #4a6b3a |
| Grass dark | #3a5528 |
| Grass light | #5c8048 |

## 5. Outline rules

- Use a **1 px outline** for readability on any background.
- Outline color: a dark shade of the fill, or a dedicated dark (selective outline / sel-out).
- Do not mix outline styles in one sprite.
- Draw outlines by hand. Automatic anti-aliasing produces mud.

## 6. Shading and lighting

- Light direction: **top-left** (45°).
- Shading style: **flat cel shading** — 2–3 hard-edged tones per material. No gradients, no pillow shading (darkening every edge evenly).
- Darken by stepping down the same ramp. Do not borrow darks from another color family.
- Dithering: use only for large surfaces (skies, walls) and textures (stone, fabric). Avoid dithering on small sprites and moving parts.
- Anti-aliasing: add 1–2 intermediate-color pixels only at diagonal jaggies and curve transitions. Never on vertical/horizontal edges or high-contrast silhouettes.

## 7. Layout (buildings)

- Ground strip: 3 rows at the bottom (rows 29–31).
- Path: 6 px wide, centered.
- Building body: 22 px wide, centered.
- Roof base: 24 px wide, with a 1 px eave overhang on each side.
- Roof peak: 1–2 px wide. No blunt flat top wider than 4 px.
- Door: 4 px wide, centered, touches the floor beam and the ground.
- Windows: 4×4 px with a 1 px frame.
- Doorknob: 1–2 px gold.

## 8. Lines and edges

- Use consistent pixel runs for diagonals and curves (e.g., 2-2-2 or 3-2-1). Avoid random step lengths.
- Avoid doubles: a line must not be 2 px thick in some places and 1 px in others.
- Avoid L-doubles: no 2×2 diagonal corner doubles on contours.

## 9. Readability tests

1. **Silhouette test:** fill the sprite solid black. It must still read.
2. **1× test:** view at native size. If the shape does not read, simplify.
3. **Squint test:** blur or squint. Key regions must separate.
4. **Grayscale test:** compare in grayscale. Foreground and background must differ in brightness, not just hue.

## 10. Production specs

- File name: lowercase, underscore-separated (e.g., `counting_house.png`).
- Location: `game/assets/sprites/`.
- Export: PNG at 1× scale. Scale up only by whole numbers (2×, 4×) for display.
- Reimport in Godot after every change.

## 11. Validation (Pixelorama)

Run `validate_sprite` and `audit_pixel_art` before exporting. Pass criteria:

- No enclosed holes.
- No floating stray pixels.
- Interior orphan rate under 5%.
- 0 L-corner doubles.
- 0 banding pixels.
- Value-mud pairs: 0.
- Color count within budget (12–16).

## 12. Pass/fail example

- **Pass:** single cream wall color, 4–8 px roof peak, 12-row ground strip, 6×6 knob, 4 px eave overhang, no holes, no L-doubles, no mud pairs.
- **Fail:** mixed wall creams, blunt 4 px roof peak, 6-row ground strip, 2×2 knob, L-double, value-mud pair.

## 13. Workflow

1. Lock the grid and palette first.
2. Block the silhouette in one solid color. Fix shape and proportion here.
3. Block values (base, shadow, light) in greys.
4. Map greys to the color ramp, with hue shifting.
5. Clean edges and jaggies.
6. Add texture and detail last.
7. Test at 1×, then run validation.
8. Export and reimport in Godot.