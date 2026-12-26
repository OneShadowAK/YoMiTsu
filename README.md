# YoMiTsu (`v5.0.0` — Midnight Neko)

<p align="center">
  <img src="https://raw.githubusercontent.com/YoMitsuApp/YoMiTsu/main/assets/app_icon.png" width="144" alt="YoMiTsu Midnight Neko Logo" />
</p>

<p align="center">
  <strong>Track • Read • Watch • Enjoy</strong><br />
  Unified pure-Kotlin native Android platform for <b>Comics, Novels, Anime, Donghua & Dramas</b> (GPL-3.0).
</p>

---

## Highlights (`v5.0.0` — "Midnight Neko")

- **37 Selectable Black-Cat App Icons (`Settings → Appearance → App Icon`):** Organized across *Original*, *Reader*, *Streamer & Gaming*, *Mobile & Tablet*, *Cozy & Japanese*, and *Minimal & Neon* with favorites, recently used, live preview, Material You monochrome silhouette, and locked persistence via `<activity-alias>`.
- **Customizable Startup Animation Studio (`Settings → Appearance → Startup Animation`):** 12 pure-Kotlin hardware-accelerated Canvas launch animations (`Digital Neko`, `Midnight Reader`, `Pocket Neko`, `Tablet Companion`, `Cinematic Neko`, `Moonlight Dream`, `Neon Neko`, `Sakura Night`, `Portal Neko`, `Story Universe`, `Cozy Kotatsu`, `Purple Paw`) with icon pairing, persistence modes (`Fixed`, `Paired`, `Random`, `Favorites`, `Daily`, `Seasonal`, `Minimal`, `Off`), playback speed (`0.5x–2.0x`), particles, glow, chime, reduce-motion & battery-saver controls.
- **Floating Capsule Navigation & Style Switcher:** Elevated dark-purple rounded dock (`#161324` + `#8B5CF6` glow border) with switchable styles (`Floating Capsule`, `Sticky Bottom Bar`, `Auto-Hide on Scroll`, `Translucent Frosted`) and a centered **Portal Switcher** button.
- **Main YoMiTsu Hub & 6 Isolated Portals:**
  - Landing **Hub** featuring 4 primary cards: **Global History**, **Global Statistics**, **Global Discussion**, and **Global Settings**.
  - Parallax **6-Portal Switcher** across **Comic** (`General` / `18+` segmented filter pills), **Novel** (`NOVEL` strictly isolated), **Anime**, **Donghua**, **Drama**, and **Tracking** (`AniList`, `MyAnimeList`, `Kitsu`, `Shikimori`).
- **Cloned Per-Panel Settings (`PanelSettingsDelegate`):** Separate isolated `SharedPreferences` (`prefs_comic`, `prefs_novel`, `prefs_anime`, `prefs_donghua`, `prefs_drama`, `prefs_tracking`) tailored to each portal's readers, players & trackers.
- **Midnight Neko Identity & Discussion:** 8 black-cat avatar presets + custom photo picker, custom dark-purple empty-state artwork, glowing filter pills, illustrated in-app Changelog (`v5.0.0`, `v4.0.0`, `v3.5.5`), and Global Discussion wired to [`YoMitsuApp/yomitsu-discussion`](https://github.com/YoMitsuApp/yomitsu-discussion) with Google/GitHub OAuth and Discord badge bridge.
- **100% Pure Kotlin Preservation:** Retains the complete `Kotatsu-Redo` tile-decoded comic reader, Room database, CBZ offline downloads, background workers, multi-tracker sync, native `RecyclerView` novel reader + TTS, and `Media3` (`ExoPlayer`) video player.

## Community & Ecosystem
- **Creator:** [OneShadowAK](https://oneshadowak.github.io)
- **Telegram Group:** [YoMiTsu Community](https://t.me/+QL-ESawMITQ0M2I1)
- **Discussion & Discord Bridge:** [YoMitsuApp/yomitsu-discussion](https://github.com/YoMitsuApp/yomitsu-discussion)
- **Content Sources (Comic • Novel • Video):** [YoMitsuApp/yomitsu-parsers](https://github.com/YoMitsuApp/yomitsu-parsers) (auto-synced every 6 hours)
- **Legacy Flutter Archive:** [`legacy-flutter-v3`](https://github.com/YoMitsuApp/YoMiTsu/tree/legacy-flutter-v3)

## Build
```bash
# Requires JDK 17/21 and sibling ../yomitsu-parsers (or mavenLocal publication)
./gradlew assembleDebug --no-daemon --no-parallel --max-workers=1 -Dorg.gradle.jvmargs="-Xmx3584m -XX:MaxMetaspaceSize=768m"
./gradlew assembleRelease --no-daemon --no-parallel --max-workers=1 -Dorg.gradle.jvmargs="-Xmx3584m -XX:MaxMetaspaceSize=768m"
```

## License
Licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See [LICENSE](LICENSE).
