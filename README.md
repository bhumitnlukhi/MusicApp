# Melofy — Flutter Music App

A music streaming app built with Flutter, with a bold editorial design: ink-black and warm off-white screens, condensed headlines and a single neon accent. The accent **changes with every song**, using a color taken from the album art.

> ⚠️ **Learning project only.** Music is loaded through `CloudMediaRepository`, which calls an **unofficial third-party catalog HTTP API** with Dio (there is no `cloud_media` pub.dev package in this project). Those songs are copyrighted, and using these endpoints goes against the catalog's Terms of Service. Don't publish this app to the Play Store / App Store, and don't monetize it. See [Switching the music source](#switching-the-music-source) for legal alternatives.

---

## Features

- **Discover**: hero mix, recently played, personalized **Daily Mix / Language Focus / Deep Cuts**, popular artists, and filter chips (For You, Mood, New Releases, Charts)
- **Search**: query intent, **canonical ranking** (popular original recordings ahead of covers / lofi / remixes), **lyric resolver** (lyric line → catalog recording), **Top Result** card, other-versions expander, recent searches, Trending Now seed radio, and Browse by Genre
- **Library**: create, rename and delete playlists; Liked Songs; followed artists; saved albums
- **Artist page**: photo header, follower count, Follow button, popular songs, albums, About tab
- **Album / playlist pages**: play, shuffle, save album, remove from playlist
- **Now Playing**: large artwork, waveform scrubber, spectrum view, shuffle, repeat (all / one), like, equalizer, sleep timer, playback speed
- **Synced lyrics**: karaoke word highlight, tap-to-seek, manual timing offset, optional translation line, SQLite offline cache (LRCLIB + lyrics.ovh fallback)
- **Queue & Living Session**: multi-lane queue (**Now Playing**, **Your Queue**, **Radio from {seed}**), autoplay switch, early-skip “Less like this” snack, swipe to remove, clear, shuffle, repeat. Search / lyric taps play the seed, then fill a similar-song radio tail
- **Mini player** on every screen
- **Background playback** with lock-screen / notification controls (Android and iOS; `stopWithTask=false` on Android)
- **Per-song color theme**: accent and background from album art
- **Taste onboarding**: languages → artists → genres quiz (first run + Settings retake); soft Home banner for existing users
- Library data **on device** (SharedPreferences); listening taste / events / blocks in **SQLite** (`melofy_taste.db`)
- **For You** on-device ranking with “Why this song?”, “Less like this”, and “Don’t play this artist”. Autoplay appends similar songs when the queue is nearly finished
- **Audio**: 5-band equalizer with presets, sleep timer with 30-second fade, playback speed 0.5x–2.0x
- **Backup**: JSON export / restore of likes, playlists, history, EQ, and search history
- **Wide layout**: side navigation rail on screens ≥ 600 dp; landscape Now Playing split view
- **Settings**: theme mode, streaming bitrate (with `_320`→`_160`→`_96` fallback), autoplay, personalization, music languages, taste dashboard, cache clear, About & Legal

**Version:** **v1.5.0+5** (5th upload). See [`RELEASE_NOTES.md`](RELEASE_NOTES.md), [`DEVELOPMENT_PLAN_v1.5.0.md`](DEVELOPMENT_PLAN_v1.5.0.md), and [`DEVELOPMENT_PLAN.md`](DEVELOPMENT_PLAN.md).

## Screens

| Screen | Theme |
|---|---|
| Onboarding / Taste quiz | Light |
| Discover (Home) | Dark |
| Search | Light |
| Your Library | Dark |
| Playlist / Album / Liked Songs | Light |
| Artist | Dark |
| Now Playing | Dark, tinted with the song's color |
| Lyrics | Light |
| Queue | Dark, tinted with the song's color |
| Settings | Follows theme mode |

---

## Getting started

### Requirements
- **Flutter 3.47.5** (stable, Dart 3.13.4). The version is pinned with [FVM](https://fvm.app) in [`.fvmrc`](.fvmrc).
- For iOS: Xcode with an iOS Simulator or a device
- For Android: Android Studio with an emulator or a device

### Flutter version (FVM)
This project uses **FVM (Flutter Version Management)**, so everyone builds with the same Flutter version no matter what's installed globally.

```bash
# 1. Install FVM (once per machine)
brew tap leoafarias/fvm && brew install fvm   # macOS
# or: dart pub global activate fvm

# 2. Inside the project: install the pinned Flutter version from .fvmrc
fvm install
```

Then put `fvm` in front of every Flutter command:

| Instead of | Use |
|---|---|
| `flutter pub get` | `fvm flutter pub get` |
| `flutter run` | `fvm flutter run` |
| `dart format lib` | `fvm dart format lib` |

**IDE setup:**
- **VS Code:** already set up. [`.vscode/settings.json`](.vscode/settings.json) points the Dart extension at `.fvm/flutter_sdk`. Reload the window after running `fvm install`.
- **Android Studio:** *Settings ▸ Languages & Frameworks ▸ Flutter ▸ Flutter SDK path* → `<project>/.fvm/flutter_sdk`

To upgrade Flutter later: `fvm use <version>` (e.g. `fvm use stable`). This updates `.fvmrc`; then commit it.

> `.fvm/` is a local cache/symlink and is git-ignored. Only `.fvmrc` needs to be shared.
>
> Not using FVM? Plain `flutter` 3.47.5+ works too; just drop the `fvm` prefix in the commands below.

### Run
```bash
fvm flutter pub get
fvm flutter run
```
The first build takes a few minutes. The app needs an internet connection, since songs, artwork and lyrics all stream from the network.

To see the onboarding screen again, uninstall the app (onboarding is shown only on first launch).

### Test
```bash
fvm flutter analyze
fvm flutter test
```

---

## Project structure

```
lib/
├── main.dart                        # App entry: background audio + providers
├── core/theme/
│   └── app_theme.dart               # Colors, fonts, ThemedScreen
├── data/
│   ├── models.dart
│   ├── music_repository.dart        # Interface the UI talks to
│   ├── cloud_media_repository.dart  # unofficial catalog HTTP (+ LRU cache)
│   ├── fallback_media_repository.dart # primary catalog + local fallback stub
│   ├── search_history_store.dart    # recent search queries
│   ├── lyrics_repository.dart       # Multi-provider lyrics + prefetch
│   ├── lyrics/                      # LrcParser, LyricsCache (SQLite)
│   ├── db/app_database.dart         # TasteStore (events, blocks, co-occurrence)
│   └── catalog.dart                 # Editorial mixes / genres (edit freely)
├── search/                          # QueryIntent, CanonicalRanker, LyricResolver
├── recommendation/                  # Engine, ranker, radio pool, queue session
├── state/                           # ChangeNotifiers (provider)
│   ├── player_controller.dart
│   ├── library_controller.dart      # Likes / playlists → shared_preferences
│   ├── lyrics_controller.dart
│   ├── equalizer_controller.dart
│   ├── sleep_timer_controller.dart
│   ├── theme_mode_controller.dart
│   ├── stream_quality_controller.dart
│   ├── accent_controller.dart
│   └── home_controller.dart
├── personalization/                 # Languages, optional region
└── ui/
    ├── navigation.dart
    ├── screens/                     # Home, Search, Settings, Lyrics, Taste quiz, …
    └── widgets/                     # TrackTile, explainability sheet, offset dialog, …
test/
├── widget_test.dart
├── personalization_test.dart
├── recommendation_test.dart
├── taste_store_test.dart
├── lyrics_parser_test.dart
├── stream_quality_test.dart
├── search_ranker_test.dart
├── search_assembler_test.dart
├── search_history_test.dart
├── lyric_resolver_test.dart
├── queue_session_test.dart
├── radio_pool_test.dart
├── equalizer_test.dart
├── sleep_timer_test.dart
├── backup_service_test.dart
├── fallback_media_repository_test.dart
├── layout_overflow_test.dart
└── playlist_dialog_test.dart
```

### How it fits together
- **The UI never calls an API directly.** Screens ask `MusicRepository` for plain app models (`Track`, `AlbumSummary`, …), so the music source can be swapped without touching the UI.
- **State** uses `ChangeNotifier`s with `provider`:
  - `PlayerController` owns a single `AudioPlayer` (queue lanes, shuffle, repeat, bitrate fallback, radio tail).
  - `LibraryController` stores likes / playlists as JSON in `shared_preferences`.
  - `RecommendationController` + `TasteStore` persist listening events and blocks in SQLite.
  - `AccentController` watches the current song and produces its colors.
- **Theming:** each screen is wrapped in `ThemedScreen`. Theme mode (System / Dark / Light / Dynamic) is controlled from Settings. Read colors with `context.palette`.

---

## Recommendations

The recommender runs on the phone. It uses likes, follows, playlists, recently played songs, skips, completions, searches, taste-quiz seeds, and local co-occurrence. Events live in **SQLite** (`melofy_taste.db`, soft cap 50k). The catalog supplies title, artist, album, language, year, composer, duration, and play count — not BPM, energy, or audio embeddings.

Because there is no shared listener graph, collaborative filtering is item-to-item co-listening on this device. Ranking uses eleven signals with **context-aware weights** (`RankWeights.forContext`). Home can show generative **Daily Mix**, **Language Focus**, and **Deep Cuts** rows. Track menus expose **Why this song?**, **Less like this**, and **Don’t play this artist**.

For You and autoplay fall back to language-specific catalog searches when history is empty or a catalog endpoint fails. Ranking 400 in-memory candidates is covered by a unit test with a 300 ms budget (ranker only, not network search).

### Where candidates come from

The catalog has its own recommendation endpoints, and those are tried first. Text search only matches words in titles, so it is the last fallback.

| Need | Endpoint | What is sent |
| --- | --- | --- |
| Autoplay / queue / "Because you played" | `webradio.createEntityStation` + `webradio.getSong` (seeded with the current song), `reco.getreco`, `webradio.createArtistStation` | Song ids, artist name |
| Home feed, charts, new releases, artists | `webapi.getLaunchData` | `L` cookie with the listener's languages, e.g. `gujarati,hindi` |
| Chart and editor playlists | `playlist.getDetails` | Playlist id |
| Search songs | `search.getResults` with `p=1`, then on-device `CanonicalRanker` | Query text |
| Search suggestions (API) | `autocomplete.get` | Query text; Search UI still loads full results after debounce |
| Lyric play | LRCLIB `/search` + catalog search via `LyricResolver` | Lyric line, then title + artist |

The radio endpoints only answer when called with `ctx=android`. Search ignores the language cookie, so language-specific mixes put the language in the query ("gujarati romantic songs"), which the catalog treats as a filter.

The catalog has no location parameter. Location is turned into a language on the device instead (below), and only language names are sent.

### Languages and region

`PersonalizationController` resolves up to three languages from, in order of weight: languages the user picked, what they play and like, their region, and the device language list. Listeners in India also get Hindi. A listener in Gujarat gets Gujarati and Hindi; in Delhi, Hindi.

Region is opt-in ("Use my region" on the Music Languages screen, reachable from Home or Settings). It asks for coarse location only, never at launch, and maps the position to a state with a built-in table of anchor cities (`regions.dart`). Coordinates are not stored or sent; only the state name and its languages are kept. Outside India no region is guessed.

The ranker adds catalog relevance and language fit on top of taste. Songs in a language the listener does not use are scaled down, songs skipped early in the last 14 days are never suggested, and the seed's other recordings are dropped from radio.

Home is rebuilt on every app open, after 30 minutes in the background, when languages change, and on pull-to-refresh. The last feed is saved so Home paints instantly offline.

## Design system

| Token | Value | Used for |
|---|---|---|
| Ink | `#0E0E0E` | Dark backgrounds, text on light screens |
| Paper | `#ECE9E2` | Light backgrounds, text on dark screens |
| Lime | `#D9F21E` | Default accent (until a song plays) |
| Display font | Bebas Neue | Big headlines ("DISCOVER") |
| UI font | Inter | Everything else |
| Mono font | JetBrains Mono | Lyrics |

Fonts load at runtime through `google_fonts`.

### Per-song colors
`AccentController` downsamples the album art, groups its colorful pixels by hue, and picks the hue that covers the most of the cover. Greys, blacks, whites and most skin tones are ignored. From that hue it makes two colors:
- **accent**: a bright, saturated tone (pills, waveform, hearts, play buttons, progress bars)
- **deep**: a very dark shade (Now Playing / Queue background, mini player)

Black-and-white covers get a color from a small neon palette instead, and the same song always gets the same color. On light screens, text and icons stay ink-colored for readability.

---

## Customizing

- **Home / Search content:** edit [`lib/data/catalog.dart`](lib/data/catalog.dart). Each mix is a list of search queries whose results are interleaved and de-duplicated. Catalog search mostly matches song titles, so **artist names work best** as queries.
- **Colors and fonts:** [`lib/core/theme/app_theme.dart`](lib/core/theme/app_theme.dart)
- **Onboarding image:** add `assets/images/onboarding_hero.png`. Until then, a headphones icon is shown.
- **App name:** currently "Melofy". Configured in `lib/main.dart` (`title`), `android/app/src/main/AndroidManifest.xml` (`android:label`) and `ios/Runner/Info.plist` (`CFBundleDisplayName`).

### Switching the music source
Implement `MusicRepository` for another provider and swap it in `main.dart`:
```dart
Provider<MusicRepository>(create: (_) => CloudMediaRepository()),
```
Legal options for a public release:
- [Jamendo API](https://developer.jamendo.com/): free, full-length Creative Commons tracks (free API key)
- [Audius API](https://docs.audius.org/): free, full streams allowed
- Deezer / iTunes Search API: free, but only 30-second previews

---

## Main packages

| Package | Why |
|---|---|
| `dio` | HTTP for the unofficial catalog API and LRCLIB / lyrics.ovh |
| `dart_des` | Decrypts catalog stream urls client-side |
| `just_audio` + `just_audio_background` | Playback, playlist queue, background audio + lock-screen controls |
| `provider` | State management |
| `cached_network_image` | Artwork loading + caching |
| `google_fonts` | Bebas Neue, Inter, JetBrains Mono |
| `shared_preferences` | Library, settings flags, theme / bitrate prefs |
| `sqflite` | TasteStore (`melofy_taste.db`) and lyrics cache (`melofy_lyrics.db`) |
| `material_color_utilities` | Color extraction for the per-song theme |
| `geolocator` | Optional coarse location → region → languages (opt-in only) |

Lyrics come from [LRCLIB](https://lrclib.net) (synced preferred), with a plain-text [lyrics.ovh](https://lyrics.ovh) fallback. No API key is needed.

---

## Known limitations

- **Unofficial API:** the third-party catalog can change or block its endpoints at any time, which would break search and playback. `FallbackMediaRepository` only returns placeholder tracks with non-playable example URLs; it is not a Jamendo / Audius legal catalog.
- **Search UX gaps:** typed autocomplete is implemented on the repository, but the Search field still waits for the 400 ms debounce and then loads full results. Lyric matches stay on the Lyrics pill; the All tab does not yet mix in lyric hits. Mood queries are classified, but the query text is not rewritten with the listener's languages.
- **Queue UX gaps:** search radio is split into Your Queue / Radio lanes. Drag-to-reorder from v1.3.0 is not on the current Queue screen. RadioPool exists and is tested, but live radio fill still goes through `RecommendationEngine.recommend`.
- **Editorial mixes** in `catalog.dart` are still search-query templates and can be off-topic; personalized Daily Mix / Language Focus / Deep Cuts use the recommender instead.
- **Lyrics** aren't available for every song, especially regional tracks. Some lyric lines still resolve to a remix or a near-title match when LRCLIB has no hit.
- **No accounts / sync:** library and taste stay on device. Uninstalling deletes them. JSON backup / restore is in Settings.
- **Audio:** equalizer is Android `just_audio` DSP. Crossfade duration can be set in code but is not applied as a real crossfade graph. The Now Playing spectrum is an animated visualization, not live FFT of the stream. Volume normalization is not implemented.
- **Platform support:** Android has MethodChannels for local audio + a home-screen widget, background media service (`stopWithTask=false`), and MediaStore scanning. iOS runs the Flutter UI and background audio; local-audio and widget channels are Android-only.

## License

For personal learning use only. See the disclaimer at the top.
