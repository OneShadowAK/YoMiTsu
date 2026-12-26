# YoMiTsu (`v4.0.0`)

<p align="center">
  <img src="https://raw.githubusercontent.com/YoMitsuApp/YoMiTsu/main/assets/app_icon.png" width="128" alt="YoMiTsu Logo" />
</p>

Native Kotlin Android platform for **Comics, Novels, Anime, Donghua, and Dramas** built on top of the full `Kotatsu-Redo` architecture and unified `io.github.yomitsuapp:yomitsu-parsers` engine (GPL-3.0).

## Highlights (`v4.0.0`)
- **5-Panel Switcher (`Comics`, `Novels`, `Anime`, `Donghua`, `Dramas`):** Instant card-like domain switching across **Explore**, **Library**, and **History**, powered by `MediaDomain`.
- **1,200+ Comic Parsers + 17 Native YoMiTsu Novel/Streaming Sources:** `SonicMTL`, `ONE NOVEL`, `WTR-Lab`, `NovelHall`, `Novgo`, `NovelBuddy`, `AnimeXin`, `DonghuaStream`, `DonghuaWorld`, `LuciferDonghua`, `AniList Anime`, `HiAnime`, `DramaCool`, `KissKH`, `AsianC`, `MyAsianTV`, and `DramaHQ`.
- **Unified Detail Cards & Bottom Sheet:** Displays `Source`, `Author`/`Studio`, `Translation / Sub`, `Rating`, `State`, `Chapters`/`Episodes` with estimated `(Xh Ym)` duration, and live `Progress` bar.
- **Native Readers & Video Player:**
  - Tile-decoded comic reader (`SubsamplingScaleImageView`) with immersive `WindowInsetsControllerCompat` auto-hide HUD and chapter-only `0%–100%` progress.
  - Native virtualized `RecyclerView` novel reader with typography/themes and Read Aloud TTS.
  - Native `androidx.media3` (`ExoPlayer`) video player with server dropdown, soft-subtitle picker, and automatic Room watch-progress sync.
- **OAuth & Infinite Nested Discussion:** Chrome Custom Tabs PKCE OAuth (`Google` & `GitHub`, `yomitsu://auth/callback`) with `EncryptedSharedPreferences`, plus unlimited nested reply threads (`A → B → C → D`) with thread guide lines, `@ParentAuthor` pills, and collapsible sub-threads.
- **Legacy Flutter Archive:** Previous Flutter `v3.5.5+20` codebase is preserved on branch [`legacy-flutter-v3`](https://github.com/YoMitsuApp/YoMiTsu/tree/legacy-flutter-v3).

## Community & Creator
- Creator: [OneShadowAK](https://oneshadowak.github.io)
- Telegram: [YoMiTsu Community](https://t.me/+QL-ESawMITQ0M2I1)
- Parsers (Android & Standalone JVM `.jar`): [YoMitsuApp/yomitsu-parsers](https://github.com/YoMitsuApp/yomitsu-parsers)
- Discussion Schema: [YoMitsuApp/yomitsu-discussion](https://github.com/YoMitsuApp/yomitsu-discussion)

## Linux Desktop (Waydroid)
```bash
./scripts/launch_yomitsu_desktop.sh path/to/yomitsu-android-v4.0.0.apk
```
A `.desktop` entry is included at [packaging/linux/yomitsu.desktop](packaging/linux/yomitsu.desktop).

## Build
```bash
# Requires JDK 21 and sibling ../yomitsu-parsers (or mavenLocal publication)
./gradlew testDebugUnitTest assembleDebug assembleRelease
```

## License
Licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See [LICENSE](LICENSE).
