# Contributing to YoMiTsu (ヨミツ)

Thank you for helping improve **YoMiTsu** (*Read • Watch • Track*)!

## Development Setup
- Flutter stable (`>= 3.32.0`, Dart `>= 3.14.0`)
- Linux build deps: `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libayatana-appindicator3-dev libnotify-dev libsqlite3-dev`
- Run checks before opening a PR:
  ```bash
  flutter pub get
  flutter analyze
  flutter test -r expanded
  ```

## Adding or Fixing Sources
1. Check whether an existing CMS engine (`madara`, `mangastream`, `mangabox`, `mangahub`, `rawkuma`, `baozimanhua`, `nhentai`, `hentaifox`, `ehentai`, `hentaistream`, `kisskh_api`, `qidian_ssr`) already matches the site.
2. Add or update the entry in `lib/data/services/catalogs/source_registry.dart` or `extra_sources_v2.dart` (include mirror URLs when applicable).
3. Mark adult/18+ sites with `isAdult: true` so the **Hide Adult (18+) Sources** toggle hides them cleanly.
4. Never commit keystores (`*.jks`, `*.keystore`), `key.properties`, `.env`, or SQLite DB files.

## Pull Request Conventions
Use Conventional Commits (`feat:`, `fix:`, `ci:`, `docs:`, `perf:`) so `scripts/generate_release_notes.py` categorizes releases automatically.
