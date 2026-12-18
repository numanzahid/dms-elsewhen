# Elsewhen for DankMaterialShell

A world clock for the DankBar. Click it to see the time in several cities at
once, with a daylight strip for each, the weather, and a globe you can spin.

> An unofficial port of [Elsewhen](https://github.com/omacom/omarchy/tree/quattro/shell/plugins/panels/elsewhen) from Omarchy, by Jason Fried. See [Credits](#credits).

![The city list](screenshots/list.png)
![The globe](screenshots/globe.png)

## The bar and the popout

The bar and the popout have separate settings (Settings > Plugins > Elsewhen,
or the gear button in the popout).

- **Bar:** the day and time (optional), the time in your first 0 to 6 cities,
  the weather icon of your own city (optional) next to the globe, which side
  the icons go on, and a 12/24 hour choice for the bar. Put the widget in the
  center section next to the clock you already use, or use it instead of that
  clock.
- **Popout:** a Detailed layout (a centered "World Clock" header, the date and
  zone under each city, an "Add a city" button, like Omarchy) or a Compact one,
  its own 12/24 hour choice, weather on or off, temperature units and the
  greeting language.

## Features

- Time, UTC offset and day for each city, with your own city on top
- A daylight strip per city with real sunrise and sunset times, and a moon
  phase marker at night
- Drag a strip to see what time it will be everywhere else. It snaps back to
  now a few seconds after you let go. Shift-click the moon to watch the phases
- Weather per city (Open-Meteo), in C or F
- A globe with day and night shading. Click the small globe in the header to
  open it, spin it by dragging, tap a city to see its time, and add it to your
  list from there
- People: put names under a city. `@githubhandle` shows the GitHub name and
  avatar (cached for a week)
- A greeting in the city's own language when you hover it, or in your system
  language or English (setting)
- Drag to reorder, keyboard navigation, 12/24 hour, offsets from you or from UTC
- Pick the city you are in, or let it follow the system timezone

Keys in the popout: Up/Down to move, Shift+Up/Down to reorder, Delete to
remove, `[` and `]` to shift the time by an hour, `g` for the globe, `p` to
edit people, `/` to search, Esc to go back.

## Install

From the DMS plugin list:

```
dms plugins install elsewhen
```

Or by hand:

```
git clone https://github.com/numanzahid/dms-elsewhen ~/.config/dms/plugins/elsewhen
```

Then enable it in Settings > Plugins and add the widget to the bar in
Settings > Bar > Widgets. Cities are added with the search field in the popout.

Needs DMS 2.0 or newer and `timedatectl` (systemd). Works on any compositor.
For `@githubhandle` avatars it also uses `bash`, `curl`, `jq`, `flock` and
`find`; without them people still show as letters.

## Network use

- City names you search for or add are sent to
  [open-meteo.com](https://open-meteo.com) for coordinates and weather
- `@githubhandle` entries fetch the public profile from `api.github.com` and
  the avatar from GitHub

Nothing else leaves your machine. Turn weather off in the settings to stop the
Open-Meteo requests for added cities.

## Not included

Changing the system timezone from the panel (Omarchy has it, it needs sudo),
shell IPC commands, and translations.

## Credits

Elsewhen is by Jason Fried and is part of Omarchy, MIT licensed
(Copyright (c) David Heinemeier Hansson). `Model.js`, the sun and solar
calculations, the greetings and the city and coastline data are taken from it.
[NOTICE](NOTICE) lists each file and what changed, and the original license is
in [LICENSE-omarchy](LICENSE-omarchy). The DMS interface (everything in
`ElsewhenWidget.qml`, `ElsewhenSettings.qml` and `ui/*.qml`) is new.

## License

MIT, see [LICENSE](LICENSE).
