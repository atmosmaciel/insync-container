# assets

Place `insync.png` here — the app icon referenced by the `x-casaos` block in
[`../docker-compose.yml`](../docker-compose.yml) and by the README badge.

Requirements:

- Square PNG, **256×256** recommended (CasaOS/ZimaOS render it in the app grid).
- Keep the filename `insync.png` so the `icon:` URL resolves:
  `https://raw.githubusercontent.com/atmosmaciel/insync-container/main/assets/insync.png`

Until a real icon is committed, ZimaOS falls back to a generic placeholder — the
app still installs and runs.
