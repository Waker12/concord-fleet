# Concord Fleet — Ship Readability Proposals

**Status:** Proposal only — no production art or game data changed  
**Source of truth:** `art/ships.js`  
**Class authority:** `godot/scripts/core/db.gd` → `DB.CLASS`  
**Tracking:** [Master issue #57](https://github.com/Waker12/concord-fleet/issues/57), originally [#37](https://github.com/Waker12/concord-fleet/issues/37) and [#38](https://github.com/Waker12/concord-fleet/issues/38)

## 1. Scope and constraints

Issues #37 and #38 were closed as duplicates for tracking consolidation only. Their visual work remains open under Priority 3 of #57. This document turns that scope into concrete, reviewable polygon-data proposals. It does **not** implement any proposal.

Class labels below follow `DB.CLASS`, not the historic T1/T2/T3 production tiers.

| Gameplay class | Representative hulls |
|---|---|
| Light | Wasp, Lancer, Aegis, Warden, Wraith; also Gnat, Jackal and Brood |
| Medium | Hornet, Prism, Mender, Falchion, Tempest, Cinder, Pike, Harrier, Auger, Bombard, Breacher; also Vanguard, Herald, Magpie and Torch |
| Large | Bastion, Hive, Leviathan, Paladin, Anvil, Condor, Concordia and Scrap Mother |
| Capital | Tyrant, Halo, Heimdall, Minotaur, Dominion; also Maw and Kraken |

The proposals focus on representative hulls, not a wholesale redraw of every entry. Prospector and Constructor are utility craft rather than explicit keys in DB.CLASS (ship_class() falls back to medium for unknown IDs); they are excluded from this four-role combat hull pass. Carrier-launched fighter/bomber sprites are also outside this pass.

### Protected invariants

- IDs, roster membership, stats, costs, roles, bounds and all gameplay data remain unchanged.
- Keep the nose facing up (`-y`), existing steel/naval design language, dark outlines and blue/red team treatment.
- Do not move or resize any `turrets` entries, `engines`, `bounds`, rays, salvo points or projectile origins.
- Keep weapon-emitter colours fixed by damage type. Do not change `DB.WC`, `DB.GLOWC`, weapon types, or team colours.
- Reuse only existing polygon helpers and material keys: `P`, `M`, `R`, `MR`, `C`, and existing `D`, `H`, `P`, `T`, `V`, `glass`, `shield`, etc. Do not introduce a new colour/material system.
- No new runtime nodes, shaders, bloom, or per-frame drawing. These polygons are baked by the existing atlas painter.
- Keep geometry coarse enough to survive the Web/mobile hull bake density (`k_hull = 1.8`); do not spend polygon budget on tiny surface noise.

## 2. Existing art-data and painter behaviour

`art/ships.js` defines hull polygons in local pixel units. The nose is negative Y. Helpers include:

```js
P('D', points)                 // one polygon
M('P', points)                 // polygon mirrored across centreline
R('V', x1, y1, x2, y2)          // rectangle
MR('P', x1, y1, x2, y2)         // mirrored rectangle
C('D', x, y, radius)           // circular polygon
T('cannon', x, y, radius)      // turret transform/size; do not change
```

Existing painter values:
- `D`: dark base, recess and edge armour.
- `H`: primary raised hull/deck plate.
- `P`: secondary plate and armour overlays.
- `T`: faction/team marking.
- `V`: dark vent/radiator material.
- `glass`, `shield`, `crystal`, `rail` and related keys are existing specialised treatments. Keep their meanings and colours.

The painter already draws an octagonal hardpoint under primary turret types except `pd`, `flak`, `dish` and `heal`. For those excluded low-profile mounts, a hull-data D/P pad at the **existing** turret coordinate can make the physical mount easier to read. Do not add a second collar to a primary mount that already gets the painter's hardpoint.

## 3. Light class

Light hulls should read as compact escorts and fast frontline craft, not as miniature capitals. Their identifying cues should be the outline and one clear weapon/utility location. Internal detail stays sparse.

### Proposal A — Wasp: sharper interceptor wing planform

**Before:** The Wasp's main D outline is a compact delta. The outer tips and rear taper are present, but at low scale the wing-root step can merge into one simple triangle. Its pulse weapons are fixed salvo emitters, not `turrets`; do not add turret geometry.

**Proposed replacement** for the existing main D half-profile (conceptual only):

```js
P('D', sym([
  [0, -7],
  [3.1, -3.2],
  [3.8, 0.4],
  [8.7, 5.3],
  [7.5, 8.2],
  [2.1, 6.0],
  [1.3, 8.2],
  [0, 6.6]
]))
```

**After / reasoning:** The kink at the wing root creates a readable shoulder; the inward rear step leaves a clearer split-tail notch. Maximum existing X/Y extents remain ±8.7 and -7..8.2. Keep the current T wingtip markings and glass canopy.

**Material proposal:** Retain the existing D/H hull pair. Add one mirrored P wing-root plate inside the existing wing envelope:

```js
...M('P', [[3.0, 0.8], [6.0, 3.7], [5.1, 5.3], [2.7, 3.4]])
```

It should be a broad armour facet, not extra pinstripes.

**Turret readability:** No turret proposal for Wasp. Its twin pulse emitters are authored in `salvo`; leave their positions and existing weapon glow alone.

### Proposal B — Aegis: make the three defensive mounts read as hardware

**Before:** The Aegis has a wide escort hull, one central flak turret and two side PD turrets. Those types are excluded from the painter's generic hull-hardpoint pass, so the mounts can read as small objects sitting directly on the deck.

**Proposed additions** near the current aft deck detail:

```js
// Existing T('flak', 0, -3, 4.4)
C('D', 0, -3, 5.1),
C('P', 0, -3, 4.2),

// Existing T('pd', ±9.6, 4.6, 2.4)
...[-1, 1].flatMap(side => [
  C('D', side * 9.6, 4.6, 2.75),
  C('P', side * 9.6, 4.6, 2.1)
]),
```

**After / reasoning:** The low-value outer ring reads as a recessed mounting well; the smaller raised plate separates each gun from the deck. The side pads remain within the Aegis's existing ±12.6 hull half-width. Turret coordinates and radii stay untouched.

**Material proposal:** Use only the existing D/P steel pair. No new emissive colour and no team colour painted around a weapon.

### Proposal C — Lancer: distinguish the forward cannon saddle from its spinal rail

**Before:** The Lancer already has a long central rail and a single cannon turret at `(0, -6)`. At a glance, rail and turret can collapse into one narrow centreline detail.

**Proposed addition** to `parts`, behind the existing rail and before the bridge block:

```js
P('D', [
  [-4.4, -10.0], [-3.0, -11.2], [3.0, -11.2], [4.4, -10.0],
  [4.4, -2.8], [3.0, -1.8], [-3.0, -1.8], [-4.4, -2.8]
]),
P('P', [
  [-3.0, -9.5], [-2.2, -10.0], [2.2, -10.0], [3.0, -9.5],
  [3.0, -3.4], [2.2, -2.8], [-2.2, -2.8], [-3.0, -3.4]
]),
```

**After / reasoning:** The dark D polygon becomes a gun deck; the inset P polygon reads as a raised armoured mantlet foundation. It frames the existing turret without changing its transform or duplicating the painter's generic socket.

## 4. Medium class

Medium ships should have a recognisable mission-specific deck: missile cassette, crystal/beam core, torpedo bay, rail spine or specialist equipment. They need more visual mass than an escort, but not the broad side armour and heavy hardpoint rhythm of a large ship.

### Proposal A — Hornet: frame the six-cell missile cassette

**Before:** The Hornet's six missile cells are present in three paired rows on the flanks. At phone zoom, repeated wells can merge into small decorative bars against an otherwise box-shaped hull. Its central PD mount at `(0, 4.4)` is also excluded from the automatic hardpoint pass.

**Proposed frame polygons:** Insert before the current `[-15, -8, -1].flatMap(...)` missile-cell detail so the wells are drawn over the frame.

```js
// Mirrored cassette shoulder; inside the existing hull envelope.
...M('D', [
  [5.9, -16.8], [9.7, -17.2], [10.0, -13.8],
  [10.0, 2.8], [8.7, 4.4], [6.0, 2.8]
]),
...M('P', [
  [6.4, -15.8], [9.1, -15.8], [9.3, 1.8], [6.4, 2.0]
]),
```

**After / reasoning:** The D frame makes a coherent launcher module that reads as a side cassette, while the existing V wells and orange warhead tips remain visible on top. The result communicates “missile bank” before the viewer studies individual cells.

**PD mount pad:** Add `C('D', 0, 4.4, 3.8)` and `C('P', 0, 4.4, 3.0)` for the existing `T('pd', 0, 4.4, 3)` near the end of `parts`. This supplies a physical deck seat without changing the mount.

### Proposal B — Prism: put the crystal emitter in a layered armoured cradle

**Before:** The Prism already has a distinctive crystal prow, side radiator fins and central crystal/beam core. Its central primary turret receives the painter's generic hardpoint, but the surrounding core circles and turret seat share the same centre and may read as one undifferentiated disc at small scale.

**Proposed polygon addition:** Add a pair of mirrored support cheeks alongside the current core, outside the existing primary hardpoint (the painter already supplies that turret's socket).

```js
...M('D', [
  [5.4, -1.5], [7.8, 0.0], [8.0, 7.5], [6.0, 8.6]
]),
...M('P', [
  [5.8, 0.0], [7.2, 1.0], [7.3, 6.8], [6.1, 7.2]
]),
```

Place these in `parts` after the existing core deck polygon and before the bridge/vent detail. Keep them clear of the central turret footprint; do not add another circular socket.

**After / reasoning:** The dark cheeks read as structural supports holding the crystal cradle, while the original central circles and live primary turret remain the focal point. No duplicate hardpoint, weapon colour or emitter-size change is introduced.

**Material proposal:** Retain the current crystal glow and P radiator shoulder plates. Do not add emissive strips along the flank. Desired hierarchy: dark hull → light steel supports → existing crystal focal point.

## 5. Large class

Large ships need to be legible as a formation's heavy line assets. Their outline should show broad armour shoulders, clear waist transitions and a substantial aft propulsion block. Turret silhouettes should remain separate from hull panels.

### Proposal A — Bastion: deepen the waist break between side battery shelves

**Before:** The Bastion already has broad side sponsons, a long raised centre citadel and a stepped stern. Its main side silhouette through the mid/aft battery region is almost continuous; at mobile bake density, the waist notch can disappear into the side armour.

**Proposed contour edit:** In the main `P('D', sym([...]))` outline, replace:

```js
[22.2, -4], [22.6, 10.6], [20.4, 13.4], [22.6, 15.6], [22.6, 26]
```

with:

```js
[22.2, -4], [22.6, 8.0], [18.8, 13.4], [22.6, 18.8], [22.6, 26]
```

**After / reasoning:** This creates a deeper inward break between the side-battery shelves while keeping the original maximum half-width of 22.6. Existing side P panels remain in place.

**Material proposal:** Keep the present D/H/P hierarchy and vent bays. Do not add a new highlight colour; let the notch read through the existing outline and D recess.

**PD hardpoint pads:** Existing PD positions are `(±16, 30)` and `(±5.6, -38)`. PD is skipped by the generic hardpoint pass, so add a recessed D / inset P pad at each existing location. Append these to `parts` so the live turret art is drawn above the pads:

```js
...[[16, 30], [-16, 30], [5.6, -38], [-5.6, -38]].flatMap(([x, y]) => [
  C('D', x, y, 2.9),
  C('P', x, y, 2.3)
]),
```

The pads sit inside the existing hull envelope. Battery and laser mounts already receive the painter's primary socket; do not duplicate those.

### Proposal B — Paladin: sharpen the line-battleship waist

**Before:** The Paladin's ram blade and paired broadside sponsons are strong, but its narrow central waist has a relatively shallow inward step. In a crowded fleet, the long blade can make the hull read as one continuous arrow rather than a blade plus two separate gun decks.

**Proposed contour edit:** In the main D half-profile, change:

```js
[30, 6], [14, 8], [14, 20], [30, 24]
```

to:

```js
[30, 6], [11, 8], [11, 20], [30, 24]
```

Make the corresponding inner H contour change from `[29, 5], [13, 7], [13, 21], [29, 25]` to `[29, 5], [10.5, 7], [10.5, 21], [29, 25]`.

**After / reasoning:** A more decisive central neck makes the broadside shelves read as two separate armoured masses around the centreline blade. Existing maximum width and top/bottom extents remain unchanged.

**Turret readability:** The primary quad and battery mounts already have hull sockets. Four existing PD positions do not. Use modest backing pads at the two aft PD positions `(±12, 50)`. Leave the forward pair `(±5, -50)` unpadded because those small turrets sit at the narrow bow edge:

```js
...[[12, 50], [-12, 50]].flatMap(([x, y]) => [
  C('D', x, y, 2.7),
  C('P', x, y, 2.1)
]),
```

Keep them low-profile; they are deck fittings, not extra gun barrels.

## 6. Capital class

Capital hulls should be recognisable before the player counts their turrets: extreme longitudinal scale, a signature bow weapon or fortress structure, and deep segmented armour mass. Add detail only where it clarifies these major systems.

### Proposal A — Tyrant: strengthen the segmented armour belt

**Before:** The Tyrant has a narrow spinal mass-driver, long central hull and repeated paired side bulwarks. The P segments currently sit on the flanks, but their backing is close in value to the adjacent deck in a busy battle. Its four flak mounts are excluded from the automatic turret-socket pass.

**Proposed material addition:** Insert darker D backing strips immediately before the existing repeated P bulwark plates (`...[-25, -11, 3, 17].flatMap(y => M('P', ...))`).

```js
...[-25, -11, 3, 17].flatMap(y => M('D', [
  [12.8, y - 0.4],
  [21.2, y + 0.6],
  [21.2, y + 12.2],
  [12.8, y + 12.8]
])),
```

Leave the current P plates drawn after these strips. The D underlay produces a darker seam around each armour segment without adding glow or changing the central spinal stripe.

**Flak mount bases:** Existing flak turrets are at `(±16, -6)` and `(±16, 16)`. Add the two-layer circular deck seat at the end of `parts`, before the existing turret array is rendered:

```js
...[[16, -6], [-16, -6], [16, 16], [-16, 16]].flatMap(([x, y]) => [
  C('D', x, y, 5.8),
  C('P', x, y, 4.8)
]),
```

Keep pads beneath the turret artwork; do not change flak radii or the spinal emitter's existing `spinal` colour.

### Proposal B — Dominion: make the stepped arrowhead read as structural armour

**Before:** Dominion already has an unmistakable arrowhead planform and multiple side trenches. At mobile zoom, the large continuous D/H wedge can dominate smaller stepped side plates, making the edge batteries look like a row of details rather than armoured barbette terraces.

**Proposed material treatment:** Keep the main outline exactly as authored. Add one mirrored P armour cheek on each of the five existing stepped flank terraces, with D backing beneath it. This is a pattern to apply to existing terrace coordinate pairs, not five new silhouette protrusions:

```js
// Existing outer-edge steps in Dominion's D half-profile.
...[
  [14, -60, 18, -56],
  [24, -38, 28, -34],
  [34, -16, 38, -12],
  [44, 6, 48, 10],
  [54, 28, 58, 32]
].flatMap(([x0, y0, x1, y1]) => [
  ...M('D', [
    [x0, y0 + 1.0], [x1 - 1.0, y1 + 1.0],
    [x1 - 1.0, y1 + 8.0], [x0, y0 + 7.0]
  ]),
  ...M('P', [
    [x0 + 1.0, y0 + 1.8], [x1 - 2.0, y1 + 1.8],
    [x1 - 2.0, y1 + 6.8], [x0 + 1.0, y0 + 6.0]
  ])
])
```

**After / reasoning:** The D/P separation turns each existing stepped edge into a distinct armour shelf, helping the viewer parse the wedge as several structural sections. This is a material pass, not a wider hull; all existing weapon positions remain unchanged.

**Turret readability:** Retain the painter's primary sockets for quad, battery, pod and ion weapons. Dominion's six PD units already create a dense defence texture; do not ring every PD with another large pad. Improve the silhouette and terrace value hierarchy first.

## 7. Suggested rollout order

1. **Light:** Wasp silhouette and Aegis mount pads. These are small, clear edits and exercise both silhouette and low-profile turret treatment.
2. **Medium:** Hornet missile cassette frame and PD pad; Prism cradle separation. Validate that the missile cells remain visible over the new frame.
3. **Large:** Bastion waist contour and PD pads; Paladin waist refinement.
4. **Capital:** Tyrant bulwark backing and flak pads. Dominion terrace P/D treatment only if the Tyrant pass leaves capital silhouettes too similar.

Do not apply the entire list in one commit. View each hull in the same lineup before accepting the next.

## 8. Before/after validation plan (not performed)

For a later implementation PR after approval:

1. Capture the current deterministic visual gallery before editing.
2. Capture each proposed ship at full size and at normal mobile gameplay zoom using Web/mobile bake density (`k_hull = 1.8`).
3. Compare a flat black silhouette and a grayscale render. The hull should remain identifiable without faction colour or weapon glow.
4. Check that the role's defining shape reads first: interceptor wing, flak escort, missile cassette, crystal cradle, broadside shelves or spinal mass-driver.
5. Confirm the original bounds, turret coordinates/radii, engine coordinates and roster are unchanged.
6. Run art data export and verify no gameplay JSON values changed.
7. Run `./godot/dev.sh check`, the art/gallery tests and `./godot/dev.sh qa`.
8. Record atlas page count and estimated bytes before/after. Do not accept an atlas page increase without clear visual evidence.
9. Review the resulting gallery manually. Browser automation or a headless test cannot sign off the art.

**No before/after render, atlas measurement or visual/device review is claimed by this proposal.** The snippets are suggested data edits only and have not been applied to `art/ships.js`.

## 9. Design basis

Three practical readability rules underpin this proposal:
- Prioritise the black silhouette before internal material detail; the unit must still read when colour and shading are removed.
- Use broad value groups to clarify the hull's functional masses and role-specific equipment rather than increasing micro-detail.
- Test at actual gameplay scale and in a crowded frame, not only at full-size zoom.

References:
- [Neverknights — Silhouette and Readability](https://neverknights.de/en/tutorials/silhouette-readability/): silhouette-first recognition at multiple distances and reduced sizes.
- [Teardown Atlas — Composition and Readability](https://teardownatlas.com/environment-art/composition-and-readability): hierarchy of large value masses and important shapes that remain distinct in busy scenes.
- [DIVA portal — Gameplay readability in strategy games](https://www.diva-portal.org/smash/get/diva2%3A2115762/FULLTEXT01.pdf#page=42): small top-down strategy units have limited screen-space and excessive texture detail can make them visually noisy.

These sources inform the validation approach only; no outside vessel design is copied.
