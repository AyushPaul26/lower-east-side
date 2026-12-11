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

Controller: left stick to move, right stick to look, A to jump, X to use, click the left stick to sprint.

## Tests

Both commands run without a window and exit with code 1 if anything fails. CI runs them on every push and pull request.

- `godot --headless --path lower_east_side --script res://tests/run_tests.gd`: unit tests for the cash, heat, bust and goal rules, map data checks and the card-game timing.
- `godot --headless --path lower_east_side -- --autotest`: a scripted pass through the whole loop (steal, sell, card game, cops, bodega, goal) that checks each step.

On a fresh clone, run `godot --headless --path lower_east_side --import` once first, or open the project in the editor.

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
