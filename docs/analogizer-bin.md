# `analogizer.bin` format

**English** · [Español](analogizer-bin.es.md)

`/Assets/analogizer/common/analogizer.bin` is the file where Analogizer's settings are stored for every core that
reads them. It is 4 bytes: one 32-bit word, least significant byte first. This page is the reference for the tools that
write it and the cores that read it. [`analogizer-bin-vectors.json`](analogizer-bin-vectors.json) has over a hundred
examples (fields, bytes and what should come out) to test them with.

## Fields

| Bits | Field | Values | Since |
|---|---|---|---|
| 4:0 | SNAC controller | see the [list](#snac-controllers) | |
| 5 | Analogizer enabled | 0 off, 1 on | |
| 9:6 | Controller assignment | 0 port 1 to P1 · 1 port 1 to P2 · 2 ports 1,2 to P1,P2 · 3 ports 1,2 to P2,P1 · 4 ports 1,2 to P3,P4 · 5 ports 1-4 to P1-P4 | |
| 13:10 | Video output | 0 RGBS · 1 RGsB · 2 YPbPr · 3 Y/C NTSC · 4 Y/C PAL · 5-8 scandoubler with 0, 25, 50 and 75 % scanlines · 9 scandoubler HQ2x | |
| 14 | Blank the Pocket screen | 0 no, 1 yes | |
| 15 | OSD on Analogizer | 0 no, 1 yes | |
| 18:16 | Region | 0 auto, else NTSC · 1 auto, else PAL · 2 auto, else other · 3 NTSC · 4 PAL · 5 other | |
| 19 | Reserved | | |
| 21:20 | Lines | 0 native · 1 480i/576i · 2 480p/576p | Toolbox 1.1.0 |
| 23:22 | Rotation | 0 none · 1 90° clockwise · 2 90° counter-clockwise | Toolbox 1.1.0 |
| 25:24 | Refresh rate | 0 Auto · 1 original · 2 TV standard | Toolbox 1.2.0 |
| 31:26 | Reserved | | |

## Rules for tools

- With Analogizer off, the file is four zeroes. With no SNAC controller, the assignment is 0.
- **Start from the file that is there and keep the reserved bits as they are.** A tool that writes them as 0 erases, without
  saying so, what a newer one set.
- Lines and rotation keep their value when they do not apply to the video output: the cores know when to ignore them.
- Value 3 of lines, rotation and refresh rate is reserved. It is read as 0.
- **The file is exactly 4 bytes and must not grow.** Many published cores only look at the low four bits of the address and
  would take the word at 0x10, 0x20... for the settings, the PlayStation core turns Analogizer off if the size is not 4, and
  others keep menu settings at +4, +8 and +10h. New data goes in a separate file.

## Rules for cores

Everything at 0 in bits 31:19 is a file from before these options, and it must work.

**Lines** apply to video 0, 1 and 2. At 50 Hz, 480i means 576i and 480p means 576p. 480p and 576p are 31 kHz and can damage
a CRT that only does 15 kHz.

**Rotation** needs 480i or 480p. With native lines it is ignored.

**Refresh rate** is taken when the core starts:

| | Native lines | 480i or 480p |
|---|---|---|
| Auto, RGBS and RGsB | original | TV standard |
| Auto, YPbPr | **TV standard** | **TV standard** |
| Auto, Y/C and scandoubler | original | (does not exist) |
| Original | original | original |
| TV standard | TV standard | TV standard |

- TV standard is 60000/1001 Hz (59.94), or 50 Hz when the game runs on PAL timing. A core gets there by changing its video
  or master clock, with the game in reset.
- It is for games that are near: **from 57 to under 62 Hz**. A game out of that range stays at its original rate, unless the
  core can convert it by repeating or dropping frames.
- A core that does not reach the exact rate, or gives something up for it (speed, pitch, a frame of delay, compatibility with
  some TVs), says so in its own documentation.
- With Analogizer off, the rate is always the original one.

With native lines the rate is exact, but 240p never was a broadcast standard: 262 lines in place of 262.5. Some modern TVs
refuse it on YPbPr whatever the rate. 480i is what they expect.

## SNAC controllers

| Code | Controller | Code | Controller |
|---|---|---|---|
| 0x00 | None | 0x0C | PS/2 keyboard and mouse, NES |
| 0x01 | DB15 | 0x0D | PS/2 keyboard and mouse, SNES |
| 0x02 | NES | 0x0E | PS/2 keyboard and mouse, DB15 |
| 0x03 | SNES | 0x0F | PS/2 keyboard and mouse |
| 0x04 | PC Engine, 2 buttons | 0x11 | PlayStation digital |
| 0x05 | PC Engine, 6 buttons | 0x13 | PlayStation analog |
| 0x06 | PC Engine multitap | 0x14 | JVS |
| 0x09 | DB15 fast | 0x15 | Nintendo 64 |
| 0x0B | SNES, A/B and X/Y swapped | | |
