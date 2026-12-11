# Lower East Side slice (step 2: the money loop)

Open this folder in Godot 4.5 (Import > select project.godot) and press F5.

On first run it downloads a few blocks of the Lower East Side (roughly Delancey,
Rivington, Stanton, Orchard, Ludlow, Essex) from OpenStreetMap and builds them as
grey boxes: real street layout, building footprints and heights, street names on
the asphalt. After that it loads from a cache, so it works offline.

Controls: WASD move, Shift sprint, Space jump, mouse look, Esc frees the mouse.

To change the area, edit BBOX at the top of scripts/main.gd and delete the cache
(Project > Open User Data Folder > les_cache.json).

Map data (c) OpenStreetMap contributors, ODbL.

## The loop

- Break into parked cars (E) to grab goods, carry them to the PAWN & GOLD fence to sell. Each break-in raises heat.
- Run the FIND THE QUEEN card game: press E when the needle is in the green (yellow = bigger payout). Can't run it while cops are around.
- Buy the BODEGA for $600. Its register fills while you're out; come back and collect.
- Heat: Noticed at 25, cops on foot at 50, more cops at 75. It cools off a few seconds after your last crime. Get caught and you lose half your cash.
- Goal: own the bodega and have $2,000.

Debug: `godot --path . -- --autotest` runs a scripted pass through the whole loop and prints results.
