# Translator (`dronix.translator`)

![Preview](preview.png)

Translate the text you select in any app into Spanish, from the Omarchy bar.
Built for apps that cannot translate their own interface (Discord, Electron
clients, games) without leaving the keyboard.

## Requirements

- Omarchy 4.5 or newer.
- `wl-clipboard` (`wl-paste`, `wl-copy`).
- `curl`, `jq`, `perl` and `timeout` (coreutils).

All of them are present on a standard Omarchy install.

## Installation

Install from git and enable the widget in one step:

```bash
omarchy plugin add https://github.com/dronix69/dronix.translator.git --enable
```

Or install and place it on the bar manually:

```bash
omarchy plugin add https://github.com/dronix69/dronix.translator.git
omarchy plugin enable dronix.translator --section right
```

Changes under `~/.config/omarchy/plugins/dronix.translator/` reload
automatically. To update an installed copy:

```bash
omarchy plugin update dronix.translator
```

### Manual installation

```bash
git clone https://github.com/dronix69/dronix.translator.git \
  ~/.config/omarchy/plugins/dronix.translator
omarchy plugin enable dronix.translator --section right
```

## Removal

```bash
omarchy plugin remove dronix.translator --yes
```

This disables the widget, unloads it from `omarchy-shell`, and deletes
`~/.config/omarchy/plugins/dronix.translator/`. Because it was installed
from git, the folder is deleted without a backup — commit or fork your local
changes first. To keep the plugin but hide it temporarily:

```bash
omarchy plugin disable dronix.translator
```

## Features

- **Left click** the `󰗊` icon: reads the primary selection (or the clipboard
  when the app publishes none), translates it, and shows the result with
  **Copy** and **Retry**.
- **Right click**: translates the current selection and copies the result to
  the clipboard without opening the panel, then sends a notification.
- **`SUPER + ALT + T`**: toggles the same panel. `SUPER + SHIFT + T` is already
  taken by the activity overview.
- `Esc` closes the panel. When there is nothing to translate (no selection and
  an empty clipboard), a field appears to paste or type text; press `Enter` to
  translate.
- **Language dropdown** on the header picks the target language and remembers
  it in `shell.json`.
- **Selectable result**: copy a phrase from the translation, or press **Copy**
  for the whole thing.
- **Fallback backend**: uses Google's public translation endpoint first and
  MyMemory when it fails; the footer names the backend that answered.

## Settings

```bash
omarchy bar set dronix.translator targetLanguage es   # es (default), en, pt, fr, de, it, ja, zh-CN, ru
```

## Privacy

The selected text leaves the machine. The primary backend is Google's public
translation endpoint; when it fails, the plugin falls back to MyMemory. The
footer of the panel names the backend that answered (`google` / `mymemory`).
Text is capped at 5000 characters, sent over HTTPS with timeouts, and never
placed on a command line.

To avoid sending text anywhere, remove the plugin or point `translate.sh` at a
local engine; the panel only needs the same JSON shape on stdout.

## Files

- `Panel.qml` — bar icon, popup, key handling, state.
- `translate.sh` — translates stdin to `$1`, prints one JSON object.
- `i18n/en.json`, `i18n/es.json` — strings. Other Omarchy languages fall back
  to English one file at a time.
