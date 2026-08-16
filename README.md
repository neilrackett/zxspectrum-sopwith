# ZX Sopwith

Sopwith for the ZX Spectrum 48K, by [Neil Rackett](https://neilrackett.com/zxspectrum)

## About

ZX Sopwith is a port of the game "Sopwith", which was originally by BMB
Compuscience Canada. The original author David L. Clark has kindly released
the source code under the GNU GPL.

This is a port of [ST Sopwith](https://github.com/neilrackett/atarist-sopwith),
which came in turn from [Fragglet](https://github.com/fragglet/sdl-sopwith)'s
SDL port of the DOS original. You fly a biplane, and you have until the fuel
runs out to flatten every building the other side owns before they flatten
yours.

The flight model is the original one, angle for angle: the same sixteen
headings, the same gravity table, the same four-tic throttle, the same map of
three thousand pixels. What is different is everything underneath, which had
to be rebuilt for a machine with a monochrome bitmap, no multiply instruction
and 41K to put a whole game in.

## Run

Load `sopwith.z80` into an emulator or
[MD/Speccy](https://neilrackett.com/atarist) on a SidecarTridge Multi-device,
or `sopwith.tap` on real hardware.

## Controls

| Key       | Kempston | Action              |
| --------- | -------- | ------------------- |
| **Q**     | Up       | Pull up             |
| **A**     | Down     | Pull down           |
| **P**     | Right    | Throttle up         |
| **O**     | Left     | Throttle down       |
| **SPACE** | Fire     | Machine gun         |
| **F**     |          | Flip the plane over |
| **B**     |          | Drop a bomb         |
| **H**     |          | Fly home            |
| **M**     |          | Sound on and off    |
| **1**     |          | Abandon the flight  |

The DOS original uses comma, full stop and slash, which on a Spectrum are all
symbol shifted and so cannot be held down alongside anything else.

A **Kempston joystick** flies and fires, and the keyboard stays live alongside
it for the four things one button cannot reach. Throttle sits on left and
right because a throttle is not a direction anyone expects to steer with, and
up and down are wanted for the stick itself. The button also starts a novice
game from the title screen, so a stick alone can get you into the air. With no
interface fitted the port floats, so a reading that could not have come from a
joystick is thrown away and an unattached machine sees nothing.

Land back on your own runway to refuel and rearm. You get five planes.

## Build

1. Install [zxspectrum-toolkit-docker](https://github.com/neilrackett/zxspectrum-toolkit-docker)
1. Open the command line and navigate to the project directory
1. Run `zxcmd make` to compile the code
1. Files will be created in the `dist` folder

| Target              | Output                                        |
| ------------------- | --------------------------------------------- |
| `make` / `make all` | `sopwith.tap` and `sopwith.z80`               |
| `make tap`          | tape image, for real hardware                 |
| `make z80`          | snapshot, via `.sna` and `snapconv`           |
| `make sna`          | the snapshot on its own                       |
| `make size`         | where the memory went, and whether it fits    |
| `make profile`      | cycle counts from `z88dk-ticks`               |
| `make clean`        | remove the dist directory                     |

## What was left behind

Everything dropped was dropped for room or for hardware, not for taste:

- **Custom missions.** They need a file system to load from and a parser to
  read them with. The parser alone is bigger than the whole collision system.
- **Network play.** There is no socket to open, and the two-player code
  carries a lag compensator, a command ring buffer and a second player's
  worth of state with it.
- **Missiles and starbursts**, which the PC version ships switched off, and
  observation balloons, which no level uses.
- **Medals and ribbons.** Sixteen more sprites and a status bar with nowhere
  to put them; the bar is 32 characters wide and already carrying the score,
  the fuel, the ammunition, the bombs, the lives and the map.
- **Wounded planes**, another PC option that defaults to off.
- **Multiple palettes and solid-ground mode.** One is meaningless on a
  monochrome bitmap and the other is now how the ground is always drawn.
- **The high score table**, which has no disk to live on. A single best score
  is kept for as long as the machine is on.

Birds, oxen, bomb craters, the computer pilot and its shooting model, the
scoring, and the difficulty scaling that runs from level to level are all
still here, as are all three ways to play: novice, expert, and against the
computer's planes. Novice mode leaves out the birds and the oxen, as the
original's does, on the grounds that you have enough to think about.

## How it works

### Fitting in 41K

The Spectrum has 41K of usable RAM. Code, sprites, terrain and objects take
34.3K of it and the back buffer takes the last 6K, which leaves 536 bytes for
the stack and nothing else whatsoever. Three decisions came out of that.

**Sprites are baked at build time.** The original holds each shape as ASCII
art and, at startup, generates four rotations and four mirrors of every one of
them into one byte per pixel. That is around forty kilobytes of work on a
machine with forty-one. Here
[tools/mksprites.py](tools/mksprites.py) does the rotating during the build,
emits only the frames the game actually indexes, and packs them to one bit per
pixel: 72 frames in 1928 bytes.

**The terrain ships compressed.** Three thousand ground heights have to be in
RAM because bombs crater them, but they do not have to be in the binary
twice, and a smooth profile compresses well. `zx0` takes them from 3000 bytes
to 912, and the game unpacks them when a level starts.

**Objects come from a fixed pool.** The original callocs whatever it needs and
mallocs more when it runs out. Here there are 64 slots and `allocobj` returns
nothing when they are gone - which every caller already handles, because the
DOS version could run out too.

### Drawing

Everything is drawn into a back buffer in the last six kilobytes of memory and
copied to the screen in one go. At ten frames a second a frame takes longer to
draw than a television field lasts, so drawing straight to the display file
would show every sprite being erased before it was redrawn.

The buffer is laid out **exactly like the display file**, third-interleaving
and all, so showing a frame is a straight copy rather than 192 separate row
calculations. The cost is that drawing into it has to walk the same awkward
addressing the screen does - but stepping down one scanline is a single `INC H`
seven times in eight, so that is cheaper than it sounds.

Only the **thirds that were drawn in** get copied, and the game tracks the
topmost row anything reached. Flying low, the top third of the screen is empty
sky and two thirds of the frame moves instead of three.

The minimap is the same idea a size down: it only changes when a building
falls, so it is drawn into a 144-byte bitmap then and blitted from there every
frame, rather than rescanning three thousand ground heights. Its scales are
powers of two - 32 world pixels across, 16 down - because 27 and 13 fit the
space more exactly but turn every column into a call to sdcc's divide.

### Sprites

Sprites are two bytes a row whatever their width, so a row lands in three
screen bytes once it has been shifted into place. The shift goes whichever way
is shorter: right by `x & 7`, or left by `8 - (x & 7)` with the answer read out
of the registers in a different order. No row is ever shifted more than four
times, where the obvious version shifts up to seven.

Bullets and smoke are single pixels and there are a great many of them at
once, so they skip the sprite path entirely.

### The ground

The ground is drawn solid, a byte column at a time. Within one byte the eight
surface heights usually differ by a pixel or two, so only those few rows are
worked out a bit at a time; the far longer run below them, where every pixel
is underground, is one store per row.

It is filled with a **checkerboard rather than solid white**. A third of the
screen in flat white glares on a television, and the dither reads as ground.
The surface line itself is drawn solid through the dither, so the horizon
stays crisp.

### The snapshot's stack

A `.sna` has nowhere to record the program counter, so it is pushed onto the
stack and the loader pops it back off. appmake chooses that stack itself, and
chooses it a few hundred bytes above the load address - which, for a program
loading as low as this one does, is inside its own code. Two bytes go to the
pushed PC, and the startup pushes IY and HL before it relocates the stack,
taking two more.

Four bytes of the arithmetic library, gone before the first instruction runs.
Nothing fails where it happened: the game loads, draws, flies, and resets the
moment it needs to multiply. The tape build is unaffected, because BASIC
leaves the stack high, so the two builds disagree and only the snapshot is
broken - which is a long way from where anyone would look.

`--sna-sp` is meant to control this and does not, so
[tools/snafix.py](tools/snafix.py) rewrites the header after the fact: the PC
goes somewhere harmless, the header points at it, and the bytes appmake
trampled are restored from the linked binary.

### Interrupts

The game runs with interrupts disabled from the first instruction to the last,
and it took two wrong answers to get there.

The 48K ROM's interrupt handler reaches the system variables through IY while
it scans the keyboard, so anything that lets it run has to hold IY at `$5C3A`
for the whole life of the program. z88dk's startup code disables interrupts
and never restores them, precisely because its compiler wants IY for a frame
pointer. This first ran with an `EI` hidden in the buffer-clearing routine,
which borrows the stack pointer and was switching interrupts back on when it
finished. The ROM then wrote its keyboard state to wherever the compiler had
last left IY - and only while a key was held, so the machine reset when you
pressed fire and nothing pointed at why.

The apparent fix was `sdcc_ix`, the library variant that exists for exactly
this case. It is not one: the linked binary still contains three dozen
`ld iy,nn` and, conclusively, seven `add iy,sp`, which is frame pointer setup.
All it changed was which memory got corrupted, so the reset became a freeze.

Nothing actually wanted the interrupt. The keyboard is read directly, and the
frame counter it maintained was only used to hold the game to ten frames a
second - which it never reaches, because clearing the buffer, drawing the
ground and the status bar and copying the frame come to some three hundred
thousand T states before a single object has moved. The cap was unreachable,
so it is gone, and with it the only reason to run an interrupt at all. If the
drawing is ever made fast enough to need a cap again, it comes back as an
`IM 2` handler of the game's own - a vector table and a counter - and not as
the ROM's.

### Colour

Planes and buildings are **cyan if they are yours and magenta if they are
not**, the pairing the CGA original used. Without it there is no way to tell
whose hangar you are about to bomb, which matters more than the cost.

The cost is colour clash, and it is accepted deliberately. Colour on this
machine is one ink per 8x8 cell, and sprites are not character aligned, so a
building tints the ground beneath it and a bullet crossing a wingtip turns
that colour for as long as it is there. The alternative - one ink for the
whole field - is what this did first, and it looked tidy and played worse.

So the play field's attributes are repainted with the background every frame
and each plane and building then stamps its own cells. That is 672 bytes a
frame, filled by pushing rather than storing for the same reason the back
buffer is, and it costs about four per cent of the frame. The status bar and
the title screen do not scroll, so they still colour by character row and are
written once.

### Arithmetic

Positions are whole pixels plus a byte of fraction, and velocities are 8.8
fixed point. The original carries a full 16.16 position and velocity, which is
more precision than ten frames a second needs and twice the arithmetic on a
processor with no multiply.

Collision detection works on the packed sprite bits directly: a row of two
sprites is one shift and one AND, where the original compares sixteen bytes.

### Sound

The PC version keeps a tone running all the time and bends it with the engine,
because its speaker has a timer behind it that holds a pitch on its own. The
Spectrum's does not - every edge is a processor instruction - so a continuous
engine note would mean a continuous loop and no game underneath it.

Sound here is event driven instead. Anything that happens during a tic asks
for an effect, the loudest request wins - the same priority idea the original
uses to choose between competing sounds - and it is played once, after the
frame is drawn, in a few thousand cycles.

### Performance

The DOS original runs at ten frames a second. This runs at **about 6.7**, on
the first level with the plane on its runway, measured in `z88dk-ticks`: a
frame is roughly 520,000 T-states. The game is entirely tic driven, so it
plays a little slower than the PC version rather than dropping anything out of
it. Real hardware will be slightly slower again, because `ticks` does not
model the contention on the lower 16K, and both the display file and the
bottom of the code live there.

Taking each stage out of a frame in turn:

|                                    | T-states |
| ---------------------------------- | -------: |
| Drawing the ground                 |  122,000 |
| Copying the buffer to the screen   |   72,000 |
| Collision detection                |   61,000 |
| The status bar                     |   56,000 |
| Sprites                            |   26,000 |

Those overlap a little - without the ground there is less of the screen to
copy - and the remainder, around a third of the frame, is the flight model and
the computer pilot.

The first version that ran managed 4.6 frames a second. Three changes account
for nearly all of the difference:

- **`putnum` did no divisions.** sdcc's 32-bit divide is the better part of
  four thousand cycles and the status bar wanted two of them per digit;
  subtracting powers of ten instead, from a 16-bit score, took 154,000
  T-states a frame down to about five.
- **The ground stopped asking "is this pixel underground?" eight times a
  row.** One pass over the eight heights in a byte column, recording where
  each surface ends, turns the question into an OR.
- **A character's eight scanlines are all inside one cell**, so drawing text
  steps down with a bare `INC H` instead of calling the general routine that
  handles crossing a cell boundary.

## More info

More information about the original Sopwith is available at:

- http://www.sopwith.org/
- https://fragglet.github.io/sdl-sopwith
- https://en.wikipedia.org/wiki/Sopwith_(video_game)

## Credits

- Original game by David L. Clark, (c) 1984, 1985, 1987 BMB Compuscience
- SDL port by [Simon Howard](https://github.com/fragglet/sdl-sopwith)
- Atari ST and ZX Spectrum ports by [Neil Rackett](https://x.com/neilrackett)

## Licence

Released under the [GNU General Public License v3.0](LICENSE).

The original game is distributed under the GNU GPL version 2 or later, which
permits this.
