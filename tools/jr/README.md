# tools/jr

`jr.js` is a copy of the engine of the Analogizer guide's mascot
(`docs/guide/assets/js/jr.js` in RndMnkIII/Analogizer). `export_frames.js` runs it
under Node and writes `jr_frames.json`: every pose, frame by frame, that
`tools/gen_jr.py` turns into the tile, map and pointer ROMs of the core.

If the web copy changes, copy it here again and regenerate:

    node tools/jr/export_frames.js          # jr_frames.json
    python3 tools/gen_jr.py                 # src/fpga/core/cfgtool/data/jr*.hex and jr_pkg.sv

`gen_jr.py` checks that every frame of the JSON is reproduced exactly by the tile
and map ROMs. The texts are in `tools/help_texts.py` (`python3 tools/gen_help.py`).

`make_wave_gif.py` makes the animated GIF of Jr. waving used in the README (`docs/img/jr_wave.gif`).
