# Changelog

## 1.0.0

- Bar widget `dronix.translator` that translates the current selection from the Omarchy bar.
- Left click opens the panel with the translation, **Copy** and **Retry**.
- Right click translates the selection, copies the result and sends a notification.
- `SUPER + ALT + T` toggles the panel; `Esc` closes it.
- Language dropdown with `targetLanguage` persisted in `shell.json` (`es` by default; `en`, `pt`, `fr`, `de`, `it`, `ja`, `zh-CN`, `ru`).
- Input falls back to the clipboard, then to a text field when there is no selection.
- Google Translate backend with MyMemory fallback; the footer names the backend that answered.
- Input capped at 5000 characters, sent over HTTPS with timeouts, never on a command line.
- Interface strings in `i18n/en.json` and `i18n/es.json`; other Omarchy languages fall back to English.
