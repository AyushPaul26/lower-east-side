# Lower East Side

A small open-world crime life-sim slice set on real Lower East Side streets, built in Godot 4.

## What you do

- Break into parked cars and sell what you find to the fence.
- Play the street card game.
- Buy the bodega and come back to collect from its register.
- Keep your heat low, or the cops come for you.

The goal is to own a business and bank $2000.

## Run

Open `lower_east_side/project.godot` in Godot 4.5 or later (Forward+ renderer) and press F5.

Controls: WASD to move, Shift to sprint, Space to jump, E to use, mouse to look, Esc to free the mouse.

`godot --path lower_east_side -- --autotest` runs a scripted pass through the whole loop and prints the results.

## Status

Playable slice: car break-ins and a fence, a street card game, a bodega to buy, heat and police, moving traffic, and street sound. Next on the list: street dice.

## Licence and credits

The code is licensed under the Apache License 2.0 (see `LICENSE`).

- Map data (`lower_east_side/data/les.json`) is derived from OpenStreetMap, (c) OpenStreetMap contributors, and is available under the Open Database License (ODbL).
- Character: GDQuest Open 3D Mannequin, CC-BY 4.0, by GDQuest and contributors.
- Fonts: League Gothic and Atkinson Hyperlegible, under the SIL Open Font License (licence files in `lower_east_side/assets/fonts`).
- Textures from ambientCG and the sky HDRI from Poly Haven, CC0.
- Vehicles and sound effects from Kenney's starter kits (github.com/KenneyNL), CC0.

Full asset credits are in `lower_east_side/assets/CREDITS.md`.
