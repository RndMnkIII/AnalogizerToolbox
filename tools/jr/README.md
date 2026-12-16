# tools/jr

`jr.js` is a copy of the engine of the Analogizer guide's mascot
(`docs/guide/assets/js/jr.js` in RndMnkIII/Analogizer). `export_frames.js` runs it
under Node and writes `jr_frames.json`: every pose, frame by frame, that
`tools/gen_jr.py` turns into the tile, map and pointer ROMs of the core.

If the web copy changes, copy it here again and regenerate:

    node tools/jr/export_frames.js          # jr_frames.json
    python3 tools/gen_jr.py                 # src/fpga/core/cfgtool/data/jr*.hex and jr_pkg.sv

The export has two looks: the normal one and the Christmas one (Santa hat, white eyebrows and
beard; `XTOP` extra rows above the sprite for the hat). The core keeps both in two banks of
its tile ROMs and picks the bank from the Pocket's date (`xmas_date.sv`). The tiles are 4 bpp,
so each look has 15 colours plus transparent: in the Christmas bank the dark red of the hat
uses the nibble of cyan (the cyan bar of the CRT becomes sky blue there).

`gen_jr.py` checks that every frame of the JSON is reproduced exactly by the tile
and map ROMs. The texts are in `tools/help_texts.py` (`python3 tools/gen_help.py`).

`make_wave_gif.py` makes the animated GIF of Jr. waving used in the README (`docs/img/jr_wave.gif`).
