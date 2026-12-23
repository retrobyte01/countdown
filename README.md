# Countdown

An Omarchy shell bar widget for tracking one or more countdowns to deadlines, trips, and milestones — with live days, hours, minutes, seconds, and DST-safe calendar **nights remaining** inside a theme-native popup card.

![Countdown preview](preview.png)

## Features

- **Multiple countdowns** — Track up to 25 countdowns from one bar widget. Click **`+`** in the popup header to add a new countdown, click any row in the list to feature it in the hero view and pin it to the bar, and edit or delete entries cleanly.
- **Live countdown & nights remaining** — Displays live `DAYS`, `HRS`, `MIN`, and `SEC` tiles alongside a DST-safe calendar-night readout (`7 nights remaining`, `Same day (0 nights)`, or `N nights ago`).
- **Quick presets & live preview** — One-click `+1d`, `+7d`, `+30d`, and `New Year` chips fill the date and time fields immediately with a live preview line and inline validation.
- **Theme-native & accessible** — Follows your Omarchy theme colors, corner radius, fonts, motion settings (`Style.duration` / `Style.easeOut`), RTL mirroring, and live language catalog (`i18n/en.json`).
- **Lightweight** — Uses a minute-boundary aligned single-shot timer when the popup is closed (zero idle timers when empty). The 1-second timer runs only while the popup is open.
- **Safe local storage** — Persists state locally in `~/.local/state/omarchy/countdown/state.json` (or `$XDG_STATE_HOME/omarchy/countdown/state.json`) with strict size/count/field validation, atomic writes, and non-destructive error handling. All text renders as `Text.PlainText`, and dynamic tooltip strings are sanitized before passing to Omarchy's bar tooltip.

## Requirements & External Dependencies

- Omarchy shell (Quickshell) with Nerd Font icon glyphs (`md-calendar_star`, `md-calendar_check`, `md-alarm`, `md-weather_night`).
- **No external runtime dependencies, no network requests, and no elevated permissions.**
- Optional: Node.js for running the unit tests (`tests/test_model.mjs`).

## Installation

Add the plugin using Omarchy's plugin manager and place it on the left side of the top bar:

```bash
omarchy plugin add https://github.com/retrobyte01/countdown.git --enable
omarchy bar put dih.countdown --section left
```

### Updating

```bash
omarchy plugin update dih.countdown
```

### Removal

Disable and remove the plugin, and optionally delete saved countdown data:

```bash
omarchy plugin disable dih.countdown
omarchy plugin remove dih.countdown
rm -rf "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/countdown"
```

## Usage

- **Left-click** the bar widget to open/close the countdown popup.
- **Right-click** the bar widget to jump straight into adding a new countdown (or editing the currently featured one).
- Inside the popup:
  - Click **`+`** in the header to add a countdown.
  - Click **`Edit`** to modify the featured countdown's label, date, or time.
  - Click **`Delete`** / **`Clear`** to remove the featured countdown.
  - Click any row in **All countdowns** to pin it to the hero card and bar readout.
  - Press **`Escape`** to cancel editing or close the popup; **`Tab`** / **`Shift+Tab`** moves between fields; **`Enter`** advances or saves.

## Development & Tests

```bash
node tests/test_model.mjs
omarchy plugin validate .
omarchy agent look plugin .
```

## License

[MIT](LICENSE)
