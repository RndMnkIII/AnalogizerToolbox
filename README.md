# Analogizer Toolbox (openFPGA core for Analogue Pocket)

**English** · [Español](README.es.md)

<p align="center"><img src="docs/img/banner.png" width="521" alt="Analogizer Toolbox banner"></p>

This is the Pocket companion of the desktop app
[Analogizer Configurator](https://github.com/RndMnkIII/AnalogizerConfigurator): same
settings, no computer needed.

Set up Analogizer from the Pocket itself, with no external tools, and test your
controllers and video output. It handles two configuration files, each with its
own settings. No CPU: everything is SystemVerilog.

| File | Read by |
|---|---|
| `/Assets/analogizer/common/analogizer.bin` | Analogizer-compatible cores |
| `/Assets/jtpatreon/common/crtcfg.bin` | Jotego's cores (jtcores) |

Contents:
[installation](#installation) ·
[how to use it](#how-to-use-it) ·
[jtcores](#jotegos-cores-jtcores) ·
[testing controllers](#testing-controllers-pads) ·
[testing video](#testing-video-crt) ·
[G-Con45 light gun](#testing-the-g-con45-light-gun-guncon) ·
[Analogizer Jr.](#analogizer-jr-help-assistant) ·
[what's new](#whats-new) ·
[troubleshooting](#troubleshooting) ·
[for developers](#for-developers) ·
[acknowledgements](#acknowledgements)

## Installation

1. Download `RndMnkIII.AnalogizerToolbox.zip` from the
   [latest release](https://github.com/RndMnkIII/AnalogizerToolbox/releases/latest) and unzip it
   (or generate the `release/` folder yourself: see
   [building and packaging](#building-and-packaging)).
2. Copy its contents (`Assets`, `Cores`, `Platforms`) to the root of the SD card.
   Check that `/Assets/analogizer/common/` and `/Assets/jtpatreon/common/` exist:
   the files are written there. If you copy by hand and they are missing, create
   them. (The zip holds a small text file in each so that every unzip tool creates them.)
   **Merge the folders, do not replace them** (the macOS Finder replaces
   them unless told otherwise): `jtpatreon` holds files that belong to the
   jtcores.
3. On the Pocket: category **Utility**, platform **Analogizer Toolbox**.

If you already have an `analogizer.bin` or a `crtcfg.bin` (made with the official
tools, for instance), there is no need to delete them: the core reads them and
starts from there.

## How to use it

The usual four steps:

1. Open the core and check what is saved.
2. Choose your options in the tabs. The jtcores have their own tab (**JT**),
   independent from the others.
3. Press **START** to save what you changed.
4. Leave with **Analogue → Quit**.

### 1. At start-up: what is saved

After the splash screen (2.5 s; any button skips it) you get a summary of the
files as they are on the SD card:

| Line | Meaning |
|---|---|
| `Analogizer` | `ENABLED`, or `DISABLED (not used)` if the file turns it off |
| `Video` | Saved video output |
| `Picture` | Lines on the TV (native, 480i/576i or 480p/576p), the rotation if there is one, and the refresh rate (`AUTO`, `ORIG` or `TV STD`) |
| `SOG switch` | Position the adapter's SOG switch must be in |
| `SNAC` | SNAC controller type |
| `A/B switch` | A/B switch position for that controller |
| `Players` | Which SNAC port goes to each player (`-` without a SNAC controller) |
| `Region` | Region for the cores that use it |
| `Pocket LCD` | Pocket screen on (`ON`) or blanked |
| `Core OSD` | Core OSD on the Analogizer output too |
| `File bytes` | The 4 bytes of the file, in hexadecimal |
| `JTCORES` | Video, SNAC and bytes of `crtcfg.bin`, or `Not found` if it does not exist |

If `analogizer.bin` does not exist you see `analogizer.bin NOT FOUND` and the
steps to create it. **Nothing is written to the card until you press START in the
menu.**

Press any button to enter the menu. From any tab, **SELECT** goes back to the
summary. The summary always shows what is on the card, not what you are editing:
if you have pending changes, it says so at the bottom.

### 2. Choosing options

| Button | Action |
|---|---|
| Left/Right, L, R | Change tab |
| Up/Down | Move the cursor |
| A | Mark the option (in SETUP, toggle ON/OFF or go to the next value) |
| SELECT | See what is saved (hold it ~1 s: [Jr. explains the option](#analogizer-jr-help-assistant)) |
| **START** | **Save your changes** |
| Analogue → Quit | Leave |

The option you are on has an amber bar; the marked one has a filled circle.
Moving the cursor changes nothing: you have to press A.

| Tab | What you choose |
|---|---|
| **VIDEO** | RGBS, RGsB, YPbPr, Y/C NTSC, Y/C PAL or scandoubler (0, 25, 50, 75 % and HQ2x, at 31 kHz) |
| **SNAC** | Controller on the SNAC port: none, DB15, NES, SNES, PC Engine (2 and 6 buttons, multitap), DB15 Fast, SNES with A/B↔X/Y, PS/2 keyboard and mouse (four combinations), PlayStation digital or analog, JVS board or Nintendo 64 |
| **MAP** | Which SNAC port each player gets (P1 to P4) |
| **REG** | Region: auto detect (falling back to NTSC, PAL or other) or force one |
| **SETUP** | Enable Analogizer, keep the Pocket screen on, core OSD on Analogizer, and the [picture on the TV](#picture-on-tv): lines, refresh rate and rotation |
| **PADS** | [Test controllers](#testing-controllers-pads) (does not change any file) |
| **CRT** | [Test video modes](#testing-video-crt) (only changes the file if you press Y and then START) |
| **JT** | The [jtcores](#jotegos-cores-jtcores)' own settings (`crtcfg.bin`) |

<a id="picture-on-tv"></a>
**Picture on TV**, in SETUP, is for the cores that support it:

| Option | Values | Needs |
|---|---|---|
| Lines on TV | `NATIVE`, `480i/576i`, `480p/576p` | RGBS, RGsB or YPbPr |
| Refresh rate | `AUTO`, `ORIGINAL`, `TV STANDARD` (59.94 Hz, 50 Hz in PAL) | |
| Turn picture | `OFF`, `90 CW`, `90 CCW` (stands vertical games upright) | 480 lines |

- `AUTO` shows what it picks: the TV standard for YPbPr and for 480 lines, the game's original rate for the rest. RGB monitors
  and CRTs usually take odd rates; a TV on YPbPr often does not.
- What does not apply to the chosen video output is grey, with the reason, and A does not change it.
- `RESULT` sums up the signal. Below it is a warning if it is 31 kHz, if the TV may not accept the rate, or if games may run
  slightly faster.
- Cores take the refresh rate when they start.

### 3. Saving

If there are unsaved changes, an amber band `NOT SAVED: PRESS START` appears at
the bottom. Press **START** and wait for `SAVED OK - YOU CAN QUIT`.

START writes only what is needed:

- The file whose settings you changed. If you changed both, it writes both:
  `analogizer.bin` first, then `crtcfg.bin`.
- Also the file of the tab you are on, if it does not exist yet: on **JT** that is
  `crtcfg.bin`; on the other tabs, `analogizer.bin`.
- If nothing is pending, it rewrites the file of the tab you are on.

The 4 bytes of `analogizer.bin` are shown at the right of that line (on the JT
tab, those of `crtcfg.bin`).

If you turn **Enable Analogizer** off, `analogizer.bin` is written as four zeroes
and its other options are not stored. `crtcfg.bin` does not change: for the
jtcores, use `Video off` on the JT tab.

### 4. Leaving and using your other cores

Leave with **Analogue → Quit**. Compatible cores read their file when they start.
Before powering the CRT or plugging in controllers, set the adapter switches as
the summary says.

### Adapter switches

The core warns you when they have to be moved.

| SNAC controller | A/B switch |
|---|---|
| DB15, NES, SNES, PC Engine, multitap and PS/2 modes | A |
| PlayStation digital and analog | B |
| Nintendo 64 | A (**my own assumption**, not in any official documentation) |
| JVS | check the adapter's documentation |

**SOG**: ON only for RGsB and YPbPr; OFF for everything else.

When the mode you pick on **VIDEO** or **JT** moves the SOG switch or changes
between 15 and 31 kHz, a window reminds you.

**Unplug the controllers before changing the SNAC type**, and plug in the new one
after setting the A/B switch.

## Jotego's cores (jtcores)

The jtcores do not read `analogizer.bin`: they use `crtcfg.bin`, which has another
format and fewer options. The **JT** tab has its own settings, which **do not
depend on those of the other tabs**:

| Column | Options |
|---|---|
| VIDEO | RGBS, RGsB, YPbPr, Y/C NTSC, Y/C PAL, scandoubler 0, 25, 50 or 75 %, `Video off` |
| SNAC | none, DB15, NES, SNES, PC Engine (2 and 6 buttons, multitap), DB15 Fast, SNES swap, PlayStation |

Below the two columns are the path of the file on the SD card
(`/Assets/jtpatreon/common/crtcfg.bin`) and, on the `SWITCHES` row, the SOG and
A/B positions this choice needs.

- Changing VIDEO or SNAC changes nothing on JT, and the other way round.
- Without a `crtcfg.bin`, the tab starts at RGBS with no SNAC, and the file is not
  created until you save from that tab or change something on it.
- An existing `crtcfg.bin` is shown as it is. A PlayStation analog code shows as
  `PlayStation` (the jtcores do not use the sticks).
- If the file holds a value the Toolbox does not know, it shows RGBS or no
  SNAC, and the value is only replaced if you save from the JT tab.
- There is no HQ2x, PS/2, JVS, Nintendo 64, region, player assignment, LCD
  blanking or OSD. The first controller to press a button is player 1.
- The adapter is shared by all cores: before starting a jtcore, set the switches
  as this tab shows and plug the matching pad. With a PS/2 keyboard or mouse, or
  N64 pads, selected on the SNAC tab, JT also asks you to unplug them.
- PlayStation needs a recent jtcore: support arrived in jtframe in October 2025.

## Testing controllers (PADS)

1. With a SNAC controller selected, press A: a notice asks you to unplug
   everything and set the A/B switch. Press A and plug the controller in.
2. You see the four players, where each one comes from, the buttons being pressed
   and the sticks. With N64 it also shows which ports (1 to 4) answer.
3. To leave: **SELECT + left/right**. With SNAC active it asks you to unplug the
   controller before turning SNAC off.

Without a SNAC controller, the same screen works for the Pocket and Dock pads.

### PS/2 keyboard and mouse

The **PS/2 kbd+mouse** SNAC types (0x0C to 0x0F) need the PS/2 adapter
(`hardware/PS2_Keyboard_and_Mouse_SNAC_Adapter` in the `Analogizer` repository)
and the A/B switch at **A**. During the test, the bottom row shows:

- `KEY`: the last key code received (hexadecimal).
- `MOUSE`: accumulated X and Y travel, wheel (−128 to +127) and the L, M and R
  buttons. The right button resets the counters. `MOUSE --` means no mouse was
  detected; you can plug it in at any time.

| Signal | Cartridge pin |
|---|---|
| KCLK / KDAT | pin30 / bank0[7] |
| MCLK / MDAT | pin31 / bank0[5] |
| Controller data (types 0x0C to 0x0E) | bank0[4] |

## Testing video (CRT)

| Button | Action |
|---|---|
| A | Try the mode under the cursor / confirm it |
| X | Change the timing |
| B | Full-screen test patterns (L/R changes the pattern, Y hides the label) |
| Y | Mark in the menu the mode you are watching (saved with START) |

Unless confirmed, every change undoes itself after 10 s: if the screen goes black,
wait. If a mode moves the SOG switch or changes between 15 and 31 kHz, a
**VIDEO MODE CHANGE** window says what to set first: A applies the mode, B
cancels. The window also appears when the change is undone (time-out or leaving
the tab). **31 kHz can damage a 15 kHz only CRT.** Leaving the tab restores the
start-up output.

| Timing | H | V | Composite sync |
|---|---|---|---|
| CORE 240p (the menu's) | 15.71 kHz | 59.95 Hz | plain |
| NTSC 240p / 480i | 15.75 kHz | 60.11 / 59.99 Hz | with equalising and serration |
| PAL 288p / 576i | 15.63 kHz | 50.08 / 50.00 Hz | with equalising and serration |

There is no interlacing with the scandoubler. To check YPbPr: select it, set SOG
to ON, press X until NTSC or PAL and use the bars and the grid (the central box of
alternating lines shows the interlacing).

<a id="sprite-test-ypbpr"></a>
### Sprite test

The last option of the CRT list, **Sprite test: Jr.**, moves copies of Analogizer
Jr. over the Analogizer output (the Pocket screen shows the settings). It uses the
video type that is already on (RGBS, RGsB, YPbPr, Y/C or scandoubler; RGBS if the
Analogizer was off), so it does not change the type, the SOG switch or the
frequency: set them first, for example with the video test. If a video test is
still waiting to be confirmed, entering the sprite test undoes it.

| Button | Action |
|---|---|
| Left / Right | Timing: NTSC 240p, NTSC 480i, PAL 288p, PAL 576i |
| Up / Down | Number of sprites, 1 to 16 |
| A | Pause |
| X | Background: grid with interlace box, moving bar, black |
| Y | Speed, 1 to 3 pixels per field |
| B | Back to the CRT tab |

It starts in NTSC 240p (PAL 288p if the output is at 50 Hz or Y/C PAL). They are the
timings of the X key of the video test, without CORE 240p. With the scandoubler
(31 kHz) the interlaced ones are skipped.

| Timing | H | V | Active | Pixel clock |
|---|---|---|---|---|
| NTSC 240p / 480i | 15.75 kHz | 60.11 / 59.99 Hz | 320 x 240 / 480 | 6 MHz |
| PAL 288p / 576i | 15.63 kHz | 50.08 / 50.00 Hz | 320 x 288 / 576 | 6 MHz |

The image is the same in the four: in 240p and 288p each line is drawn twice as
tall, so the sprites, the text and the grid keep their size. The box of alternating
lines shows the interlacing (in the progressive ones it is just stripes).

## Testing the G-Con45 light gun (GunCon)

You need:

- The gun on the SNAC port with the PlayStation adapter, A/B at **B**.
- The sync cable on the **link port**, the same set-up as with the Analogizer
  PlayStation core (SO as open drain; the adapter provides the pull-up).
- A **15 kHz CRT**. It does not work with an LCD or with the 31 kHz modes.

On the SNAC tab choose **PSX**, go to **PADS**, press **Y** and accept the notice
with **A**. The screen turns light (the gun needs light) and shows the status, the
raw gun values, the computed position in the picture (320x240), a red crosshair,
blue marks for the shots and the measured extremes.

| Control | Action |
|---|---|
| Trigger | Mark the shot (8 marks) or finish calibration |
| Gun A button, or Pocket A | Calibrate: shoot the centre of the target |
| Gun B button | Clear marks and statistics |
| Up/Down | Lines the picture is advanced before VSYNC (0 to 12) |
| X | NTSC / PAL (fixed if the output is Y/C); kept as a setting |
| Y | Link port sync: `HS XNOR VS` or `COMPOSITE` |
| SELECT | Clear calibration and marks |
| B | Leave (asks you to unplug the gun) |

The video output is the one the core was already using (or the one marked on VIDEO
if it started without Analogizer). Calibration, delay, sync and NTSC/PAL are kept
as Pocket menu settings. `LIGHT` is the grey of the background: lower it from the
menu to see how little light the gun can work with on your CRT.

Things to keep in mind:

- **NTSC:** each gun read takes about 0.47 ms and must fit between the last line
  and VSYNC. That is why the picture is advanced 9 lines, as in the PlayStation
  core. Below +7 the read overlaps the vertical sync. On the CRT the picture moves
  up by those lines and the top ones may be hidden.
- The sync separator and the line counting of the gun's chip are undocumented: the
  fixed offset is removed by calibrating. In PAL with `COMPOSITE` there may be a
  1 line difference.
- `HS XNOR VS` is the default, the one the PlayStation core uses. `COMPOSITE` is
  there for experiments.

## Analogizer Jr. (help assistant)

Jr. is the pixel-art mascot of the Analogizer guide, now inside the core. He is
drawn on top of the menu, with a speech bubble for every text, on the Pocket
screen and on the Analogizer analog output.

| What | How |
|---|---|
| Meet him | After the start-up summary a bubble says what to press. Any button removes it; if you do nothing it goes away 6 s after you close the summary. It only appears once each time the core starts |
| Help for the option under the cursor | **Hold SELECT about 1 second** on any tab |
| Summary (as before) | Press SELECT briefly. It now opens when you release the button |
| While he is open | Up/Down, Left/Right, L and R keep moving the cursor or the tab and the bubble follows. **A** shows the rest of the text, then the next page, and closes him on the last one. B, X, Y, START and SELECT close him and do nothing else |
| Turn him off | Pocket menu: **Jr. assistant** Off. With it Off the Toolbox behaves exactly as before |
| Language | Pocket menu: **Jr. language**, English or Spanish |
| Christmas look | From **1 December to 6 January** he wears a Santa hat, with white eyebrows and beard. The core takes the date from the Pocket when it starts, so there is nothing to set. Without a date from the Pocket he keeps his usual look |

- He does not show over the splash screen, a notice, the test patterns or the
  controller test. He does in the tabs and in the GunCon test.
- The texts only say what this README and the screens say. Where something is an
  assumption (for example, the A/B switch of the Nintendo 64 adapter), the text says so.
- **GunCon test:** hold SELECT and Jr. explains the controls of the test. Shoot him
  with the gun: he makes a surprised face and says *Don't shoot me!* for 3 seconds.
  It counts as a hit if the shot falls on his body (with 2 pixels of margin). If
  the gun sees no light because you are aiming at a dark part of his drawing, the
  last good position of the previous few reads is used. While he is open, the
  pad's A, B, X, Y, START and SELECT close him instead of acting (Up/Down still
  change the VSync lines); the gun's own buttons work as always. **Not tried with a
  real gun.**

## Pocket menu settings

The core's menu on the Pocket has these settings (`interact.json`). They are not
part of `analogizer.bin`: the Pocket stores them for this core.

| Setting | Values | Default |
|---|---|---|
| TV output | Auto, 60 Hz, 50 Hz | Auto |
| Gun test standard | As TV output, NTSC, PAL | As TV output |
| Gun link sync | HS XNOR VS, Composite | HS XNOR VS |
| Gun VSync NTSC / PAL | 0 to 12 lines | 9 / 0 |
| Gun calibration X / Y | -128 to 128 pixels | 0 |
| Gun screen light | 64 to 255 (grey of the test background) | 204 |
| Gun: restore defaults | resets everything about the gun | |
| Jr. assistant | On, Off | On |
| Jr. language | English, Spanish | English |

- **TV output** is the frequency the Toolbox itself uses on Analogizer. Auto
  means 60 Hz, except with Y/C PAL, which uses 50 Hz (PAL 288p). With Y/C NTSC
  and the 31 kHz modes it is always 60 Hz.
- What you change with the buttons in the gun test also shows in the menu. **Not
  checked on the console:** whether the Pocket stores it if you never open the
  menu before leaving.
- While the menu is open, the Toolbox ignores the buttons.

## What's new

**1.2.0**
- **Refresh rate** (Auto, original, TV standard) in the SETUP tab, saved in bits 24 and 25 of `analogizer.bin`.
- SETUP puts lines, refresh rate and rotation together, greys out what does not apply and shows the resulting signal.
- The bits of `analogizer.bin` this version does not know are no longer erased when saving.
- The format has its own [reference](docs/analogizer-bin.md), with examples for other tools and cores.

**1.1.0** (1 Jan 2027)
- **Lines on TV** (native, 480i/576i, 480p/576p) and **Turn picture** (90° CW or CCW) in the SETUP tab, saved in
  bits 20 to 23 of `analogizer.bin`. Only the cores that implement them use them.

**1.0.6** (2026-12-19)
- **Sprite test** now works with the video type that is on (RGBS, RGsB, YPbPr, Y/C or scandoubler), not only
  YPbPr, and uses the timings of the X key of the video test without CORE 240p: **NTSC 240p, NTSC 480i,
  PAL 288p and PAL 576i**. The 480p/576p (31 kHz) modes are gone, and so are the notices and the 10 s
  countdown that went with them. Item renamed *Sprite test: Jr.*

**1.0.5** (2026-12-16)
- **Sprite test** on the CRT tab: Analogizer Jr. bouncing in 480i, 576i, 480p and 576p over YPbPr.
- The build no longer fails on a hold check of 0.045 ns in the 48 to 6 MHz synchronisers (they are now
  excluded from the hold check, and the log lists any path that does not meet timing).
- Jr. and his bubble are now also checked on the analogue output in NTSC 240p, NTSC 480i, PAL 288p and
  PAL 576i. No change to the core: they were already drawn correctly in all four.

**1.0.4** (2026-12-16)
- **Christmas look for Analogizer Jr.**: from 1 December to 6 January he wears a Santa hat, with white
  eyebrows and beard, in every pose. The date comes from the Pocket when the core starts.
  To try it out of season, change the date in the Pocket's settings and start the core again.

**1.0.3** (2026-12-15)
- **Jr. assistant** is On by default: in 1.0.2 it could start Off. The setting is now stored the other
  way round and is a new one, so if you had set it to Off in 1.0.2, set it again.
- The `Assets` folders are in the zip again: each holds a small text file, because some unzip
  tools skip empty folders.
- He now introduces himself as *Analogizer Jr.* (before: just *Jr.*).
- The README credits Juan Carlos Pastor for the design of Analogizer Jr.

**1.0.2** (2026-12-15)
- **Analogizer Jr.**, a help assistant inside the core ([how it works](#analogizer-jr-help-assistant)):
  hold SELECT about 1 second on any tab and he explains the option under the cursor in a
  speech bubble; he introduces himself after the start-up summary.
- In the G-Con45 test he can be called too, and if you shoot him he says *Don't shoot me!*
- Two new Pocket menu options: **Jr. assistant** (On/Off, On by default) and **Jr. language**
  (English/Spanish, English by default). With the assistant Off the Toolbox behaves as before.
- A short SELECT opens the summary when you release the button (it used to open on press).
- The font has the Spanish accents and the inverted marks ¿ ¡.

**1.0.1** (2026-12-14)
- The fixed 31 kHz notes on VIDEO and CRT show only when a 31 kHz mode is highlighted, picked
  or being output.
- A **VIDEO MODE CHANGE** window appears when a mode moves the SOG switch or goes between
  15 and 31 kHz. On CRT it asks before applying and replaces the second press of A; on VIDEO,
  JT, time-out and leaving the tab it is a reminder.

**1.0.0**: first release.

## Troubleshooting

| What you see | What is going on | What to do |
|---|---|---|
| `analogizer.bin NOT FOUND` or `NO FILE: PRESS START` | The file does not exist yet | Choose your options and press START |
| I changed VIDEO or SNAC and the jtcore is the same | The files are independent | Change it on the JT tab too |
| `NOT SAVED: PRESS START` | There are unsaved changes | Press START before leaving |
| `ERROR n OPENING FILE` / `ERROR n WRITING FILE` | The Pocket returned error `n` | Check that `/Assets/analogizer/common/` exists and that the SD card has room and is writable; press START again |
| `NO crtcfg.bin: START` | The jtcores file does not exist yet | Press START on the JT tab |
| `ERROR n ON crtcfg.bin` | `crtcfg.bin` was not written (`analogizer.bin` was, if it was pending too) | Check that `/Assets/jtpatreon/common/` exists and press START again |
| `NO REPLY FROM POCKET` | No answer in 5 s | Press START again; if it repeats, leave and open the core again |
| `UNKNOWN (0x..)` in the summary | The file holds a value this version does not know | To replace it, mark another option on its tab and save |
| `DISABLED (not used)` | The file has Analogizer turned off | SETUP → Enable Analogizer → START |
| Nothing on the CRT at start-up | The analog output uses what is saved: with no file, or disabled, it is off | Look at the Pocket screen and try a mode on CRT |
| I marked another video mode and the TV is the same | The marked mode applies the next time the core is opened | Save, leave and open it again; or try it on CRT |
| The SNAC pad does not respond in PADS | Switch or connection | Check A/B, leave the test and repeat it, plugging the pad in when asked |

## How the Toolbox behaves

- Its analog output uses the configuration it started with (except on CRT).
- The menu runs at 60 Hz, or 50 Hz depending on **TV output**.
- It does not blank the Pocket screen even if that option is marked.
- SNAC is only active on the PADS tab (and in the GunCon test).

## `analogizer.bin` format

4 bytes, little-endian:

| Bits | Field |
|---|---|
| 4:0 | SNAC controller (0x15 = N64) |
| 5 | Analogizer enabled |
| 9:6 | Controller assignment |
| 13:10 | Video output |
| 14 | Blank the Pocket screen |
| 15 | OSD on Analogizer |
| 18:16 | Region |
| 19 | Reserved |
| 21:20 | Lines: 0 native (240p/288p), 1 480i/576i, 2 480p/576p, 3 reserved |
| 23:22 | Rotation: 0 none, 1 90° clockwise (CW), 2 90° counter-clockwise (CCW), 3 reserved |
| 25:24 | Refresh rate: 0 Auto, 1 original, 2 TV standard (59.94 Hz, 50 Hz in PAL), 3 reserved |
| 31:26 | Reserved |

The full reference, with the rules for tools and cores, is in [docs/analogizer-bin.md](docs/analogizer-bin.md), and there are
[over a hundred examples](docs/analogizer-bin-vectors.json) to test any program that reads or writes the file.

With Analogizer disabled four zeroes are written; with SNAC at `None` the assignment is 0. The reserved bits are saved as
they were in the file.

## `crtcfg.bin` format (jtcores)

4 bytes, the first one is the most significant:

| Bits | Field |
|---|---|
| 31 | Analog output enabled |
| 30, 29, 28, 27 | Bypass, YPbPr, Y/C, PAL |
| 25, 23 | Composite sync, SOG |
| 22:21, 20 | Scanlines, scandoubler |
| 16:12 | SNAC controller (bit 16 puts the adapter in configuration B) |

Example: RGBS with a SNES pad is `82 00 30 00`. Taken from the
[jtcores](https://github.com/jotego/jtcores) code (`jtframe_pocket_base.sv`,
`bin/jtcrtcfg.py`) and cross-checked with
[pocket-plugin-jotego-analogizer-config](https://github.com/mattpannella/pocket-plugin-jotego-analogizer-config).

## Compatibility warnings

- **PS/2 keyboard and jtcores:** in configuration A, jtframe
  (`jtframe_analogizer.v`) always drives cartridge pin 30 as an output, and with
  the PS/2 adapter that line is the keyboard clock. **Unplug the PS/2 keyboard and
  mouse before opening a jtcore.**
- **N64 and jtcores:** code 0x15 does not exist in jtframe, which would take it as
  configuration B. The Toolbox never writes it to `crtcfg.bin`; even so,
  unplug the N64 pads before opening a jtcore.
- **N64 (0x15):** the Analogizer module in the repositories I checked does not
  implement N64. A core without support that uses `conf_AB = (type >= 16)` (as
  the Xain'd Sleena one does) will treat 0x15 as configuration B and drive
  **cartridge pin 31 as an output**. Do not connect N64 pads with a core that does
  not support them.
- **Scanlines 75 % and HQ2x (types 8 and 9):** the official `Analogizer`
  repository (commit f76fa6c) treats them as RGBS and RGsB. Xain'd Sleena treats
  them as scandoubler. What comes out depends on each core.
- **31 kHz:** in simulation, the module's scandoubler leaves the last 2 of the 320
  columns black.

## For developers

### Building and packaging

1. Open `src/fpga/ap_core.qpf` in Quartus and compile. The result is
   `src/fpga/output_files/ap_core.rbf`.
2. Package: `pack.bat` (Windows) or `bash pack.sh` (Linux). It reverses the bits
   of the `.rbf` and creates the `release/` folder and a `.zip`.

### Building on GitHub

No local Quartus needed: `.github/workflows/build.yml` compiles and packages the core with
Quartus in a Docker container on every push to `main` (changes to `.md` files aside), on pull
requests, or by hand from the *Actions* tab. Download the `AnalogizerToolbox-sd` artifact of
the run; inside it is the `.zip` to unzip at the root of the SD card. Pushing a tag such as
`v1.0.2` also publishes that `.zip` as a release. So does a push to `main` whose `version`
in `core.json` has no release yet: it creates `v<version>` with the notes in
`.github/release-notes/<version>.md`. To release, bump the version, add that notes file and merge.
The run fails if timing is not met.

### Layout

```
src/fpga/core/core_top.v              APF interface, bridge, controls and outputs
src/fpga/core/cfgtool/cfg_file.sv     loading and saving (commands 0192 and 0184)
src/fpga/core/cfgtool/jt_pkg.sv       crtcfg.bin format
src/fpga/core/cfgtool/menu_ctrl.sv    menu state, summary, notices and tests
src/fpga/core/cfgtool/ui_view.sv      screen drawing
src/fpga/core/cfgtool/ui_top.sv       menu, view and timing glue
src/fpga/core/cfgtool/video_timing.sv 240p, NTSC and PAL
src/fpga/core/cfgtool/test_pattern.sv test patterns
src/fpga/core/cfgtool/sprite_test.sv  sprite test: its own NTSC 240p/480i and PAL 288p/576i video at 48 MHz
src/fpga/core/cfgtool/splash_layer.sv splash screen
src/fpga/core/cfgtool/gun_test.sv     GunCon test
src/fpga/core/cfgtool/opt_regs.sv     Pocket menu settings (interact.json)
src/fpga/core/cfgtool/assist_top.sv   Analogizer Jr.: joins the four modules below
src/fpga/core/cfgtool/help_ctrl.sv    Jr. buttons (long SELECT), message, typewriter, GunCon hit
src/fpga/core/cfgtool/jr_anim.sv      Jr. frame and movement
src/fpga/core/cfgtool/jr_layer.sv     sprite layer (40x48 window, 4 bpp tiles, two looks)
src/fpga/core/cfgtool/xmas_date.sv    Pocket date -> Christmas look (1 Dec to 6 Jan)
src/fpga/core/cfgtool/bubble_layer.sv speech bubble and its text
src/fpga/core/cfgtool/jr_pkg.sv, help_pkg.sv, data/  generated by tools/gen_jr.py and gen_help.py
src/fpga/analogizer/guncon_sio.sv     GunCon polling (PSX SIO)
src/fpga/core/cfgtool/ui_pkg.sv, data/  generated by tools/gen_ui.py
src/fpga/core/n64/                    reading of 4 N64 pads (Joybus)
src/fpga/analogizer/                  Analogizer module (see below)
tools/gen_ui.py, font8.py             screens, characters and colours (Pillow)
tools/gen_jr.py, tools/jr/            Jr. frames, from the guide's jr.js (keep both copies in sync);
                                      make_wave_gif.py makes docs/img/jr_wave.gif
tools/gen_help.py, help_texts.py      Jr. texts, English and Spanish
tools/gen_art.py                      platform, icon and splash images (cairocffi)
tools/logo_shape.py                   Analogizer symbol, shared by both generators
tools/fonts/                          Space Grotesk (OFL licence)
dist/                                 core JSON files and images
sim/ui/run_ui.sh                      user interface and timing tests
sim/run.sh                            full core simulation
sim/mouse/run.sh                      PS/2 mouse test with the real SNAC module
sim/gun/run.sh                        GunCon test with a light gun model
sim/xmas/run.sh                       date rule of the Christmas look
sim/sprite/run_sprite.sh              sprite test: timings and one frame of each mode
```

The Pocket images are greyscale: there can be no colour there.

### Analogizer module used

It is the `src/fpga/analogizer` folder of `Analogizer_openFPGA-XaindSleena`
(commit 8b3421b), with these changes:

- In `openFPGA_Pocket_Analogizer.v`, the `i_jb_*` inputs (data pins as open
  drain, for N64) and `i_csync_ext*` (external composite sync, for NTSC and PAL).
  With both at 0 it behaves like the original.
- `ps2_mouse.sv`, new, instantiated in the SNAC module: initialises the mouse,
  detects the wheel and hot plugging, and gives up if there is no mouse so bank0
  is not left busy.
- `guncon_sio.sv`, new, instantiated in the SNAC module: with `i_gun_ena` it
  replaces the PSX controller on the same pins.
- Unused files (`csync.v`, `sync_fix.v`, `uart_tx.v`, `scanlines.v`,
  `scandoubler.v`, `yc_out.sv`) and commented-out code removed.

The folder in the official repository (commit f76fa6c) does not compile:
`hq2x_buf` in `hq2x.sv` is missing its `endmodule`.

Some third-party modules in that folder are GPL: check the headers before
publishing the repository.

### Verification

All in simulation, with Verilator 5:

- **Interface and timings** (`sim/ui/run_ui.sh`): 594 checks, no failures. With
  Jr. off the screens are identical, pixel by pixel, to those without him; with
  him on, the bench checks the sprite against the tile model, the bubble, the
  buttons (long and short SELECT, A, B, cursor), the language, the GunCon hit
  and the Pocket menu options. Both looks of Jr. (normal and Christmas) are
  checked pixel by pixel against the tile data.
- **Christmas date** (`sim/xmas/run.sh`): 15 checks, no failures: 30 Nov no; 1 Dec,
  24 Dec, 1 Jan and 6 Jan yes; 7 Jan no; no date from the Pocket, no change.
- **Sprite test** (`sim/sprite/run_sprite.sh`): 764 checks, no failures: line and
  field rates, sync pulses, porches, half line between fields (interlaced), identical
  frames (progressive), black in blanking, 16 sprites, change of timing while running.
  **It compiles with Quartus and meets timing (1.0.6 build: setup +2.54 ns, hold +0.30 ns);
  not yet tried on a screen.**
- **Full core** (`sim/run.sh`): 2803 checks, no failures, with the APF bridge
  peripheral and `core_bridge_cmd`, a simulated host and N64 pad models. The PLL,
  the data table and the SNAC module are stand-ins.
- **PS/2 mouse** (`sim/mouse/run.sh`): 126 checks, no failures, with the real SNAC
  module and a mouse model (the keyboard is a stand-in).
- **GunCon** (`sim/gun/run.sh`): 132 checks, no failures, with the interface, the
  real SNAC module and a gun model that times the beam from the link port sync:
  the crosshair lands where it aims (±1 px). The model is an idealisation; **it
  still has to be tried with a real gun**.
- **Analog output** with the real Analogizer module (no SNAC), reading the pins
  with the menu screen: RGBS and RGsB identical pixel by pixel; YPbPr and Y/C
  with correct luminance (colour was not measured); scandoubler and HQ2x at
  31.4 kHz.
- **jtcores**: both files are saved, separately and together, and read back in the
  core simulation, and the bytes of `crtcfg.bin` match those of the existing
  tools. **Not tried with any jtcore.** It is also not confirmed on a Pocket that
  listing `jtpatreon` as a platform of the core works as the documentation says,
  nor whether the Pocket creates missing folders.

**Version 1.0.4 compiles with Quartus Prime Lite 21.1 and meets timing (GitHub Actions). Testing on
hardware is still in progress.**

## Acknowledgements

<p align="center"><img src="docs/img/jr_wave.gif" width="144" alt="Analogizer Jr. waving"></p>

**Analogizer Jr.**, the mascot and help assistant, is a character designed by Juan Carlos Pastor
([@Denymetanol](https://github.com/Denymetanol)). Thank you!

## Licence

GPL-3.0, see [LICENSE](LICENSE). Some files come from other projects and keep their own
licence, stated in their headers. The Space Grotesk font is under the SIL Open Font License
([tools/fonts/OFL.txt](tools/fonts/OFL.txt)).
