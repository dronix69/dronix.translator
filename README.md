# Translator (`dronix.translator`)

Translate the text you select in any app into Spanish, from the Omarchy bar.
Built for apps that cannot translate their own interface (Discord, Electron
clients, games) without leaving the keyboard.

## Use

- **Left click** the `󰗊` icon: reads the primary selection (or the clipboard
  when the app publishes none), translates it, and shows the result with
  **Copy** and **Retry**.
- **Right click**: translates the current selection and copies the result to
  the clipboard without opening the panel, then sends a notification.
- **`SUPER + ALT + T`**: toggles the same panel. `SUPER + SHIFT + T` is already
  taken by the activity overview.
- `Esc` closes the panel. When there is nothing to translate (no selection and
  an empty clipboard), a field appears to paste or type text; press `Enter` to
  translate. The dropdown on the header picks the target language and remembers
  it in `shell.json`.
- The result is selectable text: copy a phrase, or press **Copy** for the
  whole translation.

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

## Requirements

`wl-clipboard` (`wl-paste`), `curl`, `jq`, `perl` and `timeout`, all present on
a standard Omarchy install.
