# Planetarium

A VR planetarium for learning the night sky, built with [LÖVR](https://lovr.org) 0.19 for Meta Quest.
It also runs on a desktop with a keyboard and mouse.

- 8,922 stars, the Sun, Moon and planets in their real positions for any date, time and preset city
- All 88 constellations, with their figures and names
- 139 nebulae, star clusters and galaxies, including nearly all of Messier's list
- Point at anything to see what it is, or at empty sky to see which constellation you are looking at
- Adjustable light pollution. Constellations, planets and markers stay visible however bright it is
- The Milky Way under a dark sky, and stars that dim and redden near the horizon
- Always night, or daylight and twilight that follow the Sun
- Drawings of the constellations, trees around you, and night sounds
- A quiz that has you find or name constellations, stars, planets and nebulae

## Run

On a Mac, with LÖVR 0.19.1 in Applications:

```sh
/Applications/lovr.app/Contents/MacOS/lovr --watch .
```

`--watch` restarts the app whenever a file changes.

On a Quest with developer mode on, LÖVR 0.19.1 installed and `adb` connected:

```sh
./deploy.sh
```

If `adb` is not on your `PATH`, give its location: `ADB=~/Downloads/platform-tools/adb ./deploy.sh`

## Controls

The panel in front of you sets the date, time, place and everything about the sky: point the right
controller at a button and pull the trigger, or click it with the mouse. Hold a `+` or `-` to go faster.
Settings are saved, except the date and which way the sky is turned.

There are also shortcuts:

| Action | Keyboard | Quest |
|---|---|---|
| Look around | drag with the mouse | turn your head |
| Identify something | move the mouse over it | point the right controller at it |
| Constellations: all, only where you point, or none | `c` | X |
| Nebula, cluster and galaxy markers | `m` | left trigger |
| Names | `t` | click left stick |
| Back or forward an hour | `[` `]` | right stick left/right (continuous) |
| Back or forward a day | `;` `'` | flick right stick down/up |
| Slower or faster time, up to 10 days per second | `,` `.` | click right stick (faster only) |
| Pause | `space` | A |
| Return to now | `n` | B |
| Fewer or more stars | `-` `=` | left stick down/up |
| Turn the sky, to line it up with real north | `z` `x` | left stick left/right |
| Next city | `l` | left grip |
| See through the ground | `g` | Y |
| Hide the panel, or show it in front of you | `h` | click right grip |
| Move the panel | | hold right grip; right stick up/down for further or closer |

The quiz is on the panel. "Find it" gives you a name to point at, and "Name it" shows you something with
four names to choose from. Answer with the trigger or a click. Whatever you miss comes up more often until
you close the app.

At 10 days per second the stars hold still, so you can watch the planets move among them.

Marker colours: green for nebulae, blue for star clusters, pink for galaxies.

## Accuracy

`luajit tests/run.lua` compares positions with NASA JPL's DE421 ephemeris at random places and times
between 1973 and 2026. The Sun, Moon and planets agree to about a third of an arcminute, which is
1/90 of the Moon's width. Atmospheric refraction is included. Star positions leave out aberration, which
shifts them by up to the same amount.

Clock times use each city's current daylight saving rules back to the year they were adopted (2007 in the
US), and standard time before that. Custom coordinates use the time zone their longitude suggests.

## Layout

- `src/astro/`: astronomy in plain Lua, independent of LÖVR
- `src/sky/`: rendering
- `src/catalog.lua`, `src/identify.lua`, `src/light.lua`, `src/menu.lua`, `src/quiz.lua`: what is where in the
  sky, what can be seen, what is on the panel and the quiz, also independent of LÖVR
- `tools/`: Python scripts that generate `data/`, `tests/reference.lua` and the tables in `src/astro/`

## Credits

Constellation drawings by Johan Meuris, from Stellarium (Free Art License). Stars from the HYG database, constellation figures from Stellarium, and nebulae, clusters and galaxies
from OpenNGC (all CC BY-SA 4.0). Milky Way from NASA/Goddard Space Flight Center Scientific Visualization
Studio, with Gaia DR2 data from ESA/Gaia/DPAC. See `data/README.md` for the terms. Planet and Moon calculations from
[Astronomy Engine](https://github.com/cosinekitty/astronomy) by Don Cross (MIT, licence in
`src/astro/series.lua`).
