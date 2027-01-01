# Melofy — Flutter Music App

A music streaming app built with Flutter, with one look taken from its logo: deep plum or soft light screens, one orange action color, and the logo ribbon as the song progress line. The player background follows the album art.

> ⚠️ **Learning project only.** Music is loaded through `CloudMediaRepository`, which calls an **unofficial third-party catalog HTTP API** with Dio (there is no `cloud_media` pub.dev package in this project). Those songs are copyrighted, and using these endpoints goes against the catalog's Terms of Service. Don't publish this app to the Play Store / App Store, and don't monetize it. See [Switching the music source](#switching-the-music-source) for legal alternatives.

---

## Features

- **Home**: jump back in, mix card, numbered trending list, recently played, personalized **Daily Mix / Language Focus / Deep Cuts**, popular artists, filter chips (For You, New Releases, Charts and more), language filter and mood stations. Shows an offline state and recovers by itself
- **Search**: query intent, **canonical ranking** (popular original recordings ahead of covers / lofi / remixes), **lyric resolver** (lyric line → catalog recording), **Top Result** card, other-versions expander, "Also called" list for different songs with one title, era searches such as "90s hindi songs", suggestions while typing, recent searches, Trending now seed radio, and Browse by genre
- **Library**: create, rename and delete playlists; liked songs; followed artists; saved albums; songs on this phone (Android); sort by date or name
- **Artist page**: photo header, follower count, Follow button, popular songs, albums, About tab
- **Album / playlist pages**: play, shuffle, save album, remove from playlist
- **Now Playing**: large artwork, ribbon progress line, ribbon animation, shuffle, repeat (all / one), like, equalizer (Android), sleep timer, playback speed
- **Synced lyrics**: karaoke word highlight, tap-to-seek, manual timing offset, optional translation line, SQLite offline cache (LRCLIB + lyrics.ovh fallback)
- **Queue & Living Session**: multi-lane queue (**Now Playing**, **Your Queue**, **Radio from {seed}**), autoplay switch, early-skip “Less like this” snack, drag to reorder, swipe or tap to remove with Undo, clear, shuffle, repeat. Search / lyric taps play the seed, then fill a similar-song radio tail
- **Mini player** on every screen
- **Background playback** with lock-screen / notification controls (Android and iOS; `stopWithTask=false` on Android)
- **Voice requests (Android)**: tap the microphone and say "play Kesariya", "next song" or "agla gaana". Recognition runs on the phone. See [Voice](#voice)
- **Themes**: follow phone, dark or light, for the whole app. Text up to 200 percent
- **Taste onboarding**: languages → artists → genres quiz (first run + Settings retake); soft Home banner for existing users
- Library data **on device** (SharedPreferences); listening taste / events / blocks in **SQLite** (`melofy_taste.db`)
- **For You** on-device ranking with “Why this song?”, “Less like this”, and “Don’t play this artist”. Autoplay appends similar songs when the queue is nearly finished
- **Audio**: 5-band equalizer with presets, sleep timer with 30-second fade, playback speed 0.5x–2.0x
- **Backup**: copy and paste a JSON backup of likes, playlists, saved albums, followed artists, recent songs, EQ, sound quality and search history. Restoring twice adds nothing twice
- **Wide layout**: side navigation rail on screens ≥ 600 dp; landscape Now Playing split view
- **Settings**: theme mode, streaming bitrate (with `_320`→`_160`→`_96` fallback), autoplay, personalization, music languages, taste dashboard, cache clear, About & Legal

**Version:** **v1.5.0+5** (5th upload). See [`RELEASE_NOTES.md`](RELEASE_NOTES.md), [`DEVELOPMENT_PLAN_v1.5.0.md`](DEVELOPMENT_PLAN_v1.5.0.md), and [`DEVELOPMENT_PLAN.md`](DEVELOPMENT_PLAN.md).

## Screens

Every screen follows the chosen theme (phone setting, dark or light). Onboarding and splash are always dark.

Splash, Onboarding, Taste quiz, Home, Search, Library, Liked songs, Playlist, Album, Mix, Artist, Now Playing, Lyrics, Queue, Settings, Music languages, Hidden artists, Backup, Restore, Privacy policy, Voice, What you can say.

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
├── voice/                           # Speech engine, intent parser, song matcher, controller
└── ui/
    ├── navigation.dart
    ├── screens/                     # Home, Search, Settings, Lyrics, Taste quiz, …
    ├── voice/                       # Microphone button, voice sheet, setup, help
    └── widgets/                     # glass, ribbon, TrackTile, sheets, …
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
- **Theming:** each screen is wrapped in `ThemedScreen`. Theme mode (Follow phone / Dark / Light) is controlled from Settings. Read colors with `context.palette`.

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

## Voice

Android only for now. The microphone button is next to the bottom bar, in the player and in Search.

- **On the phone:** speech is recognized locally with [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx). No recording is kept or sent. A spoken song name goes to the catalog as a search.
- **Model:** downloaded once at setup, about 71 MB, checked with a checksum and a self-test. Kroko ASR community model by Banafo. Its model card says CC BY-SA: check the licence before a release.
- **Flow:** `SherpaSpeechEngine` (text) → `parseIntent` (typed intent) → `CommandExecutor` (existing controllers). There is one player, and voice never deletes anything.
- **Languages:** English and Hinglish commands. Song names in Indian languages are matched by sound and can be misheard.
- There is no wake phrase and no background listening.

## Design system

| Token | Dark | Light |
|---|---|---|
| Background | `#140A1C` | `#FAF6FB` |
| Surface / raised | `#22132E` / `#2D1A3B` | `#FFFFFF` / `#F1EAF4` |
| Text / secondary | `#FBF1E8` / `#CBBBD6` | `#1E0F29` / `#65516F` |
| Action fill, with `#2A0F02` text | `#FF8F52` | `#FF8F52` |
| Orange as text or icon | `#FF8F52` | `#A83E00` |
| Ribbon | `#FC914F` `#FC3B76` `#C828EB` `#825AFF` `#5C8CFF` | same |

Font: Anek (SIL Open Font License), bundled in `assets/fonts`, with Devanagari, Gujarati and Gurmukhi. Smallest size 13. Shared widgets: [`glass.dart`](lib/ui/widgets/glass.dart), [`ribbon.dart`](lib/ui/widgets/ribbon.dart), [`common.dart`](lib/ui/widgets/common.dart). Use real blur (`GlassBar`) only for the bottom bar and mini player.

### Per-song colors
`AccentController` downsamples the album art, groups its colorful pixels by hue, and picks the hue that covers the most of the cover. Only the Now Playing background uses these colors. Buttons and text keep the brand orange.

---

## Customizing

- **Home / Search content:** edit [`lib/data/catalog.dart`](lib/data/catalog.dart). Each mix is a list of search queries whose results are interleaved and de-duplicated. Catalog search mostly matches song titles, so **artist names work best** as queries.
- **Colors and fonts:** [`lib/core/theme/app_theme.dart`](lib/core/theme/app_theme.dart)
- **Onboarding image:** replace `assets/images/onboarding_hero.webp` (portrait, about 1024 x 1536).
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
| `shared_preferences` | Library, settings flags, theme / bitrate prefs |
| `sqflite` | TasteStore (`melofy_taste.db`) and lyrics cache (`melofy_lyrics.db`) |
| `material_color_utilities` | Color extraction for the player background |
| `sherpa_onnx` | Speech recognition on the phone |
| `crypto` | Checksum of the downloaded speech model |
| `firebase_core`, `firebase_analytics`, `firebase_crashlytics` | Usage statistics and crash reports (Android; iOS has no Firebase config file yet) |
| `geolocator` | Optional coarse location → region → languages (opt-in only) |

Lyrics come from [LRCLIB](https://lrclib.net) (synced preferred), with a plain-text [lyrics.ovh](https://lyrics.ovh) fallback. No API key is needed.

---

## Known limitations

- **Unofficial API:** the third-party catalog can change or block its endpoints at any time, which would break search and playback.
- **Lyric search:** a line finds a song only when the catalog knows that line. LRCLIB does not search inside lyric text.
- **Autoplay:** the catalog has no tempo or energy data, so a queue can still drift in mood, for example after "Perfect".
- **Voice:** tested with computer voices, not with real speakers. Expect misheard names, more so in noise.
- **Editorial mixes** in `catalog.dart` are still search-query templates and can be off-topic; personalized Daily Mix / Language Focus / Deep Cuts use the recommender instead.
- **Lyrics** aren't available for every song, especially regional tracks. Some lyric lines still resolve to a remix or a near-title match when LRCLIB has no hit.
- **No accounts / sync:** library and taste stay on device. Uninstalling deletes them. JSON backup / restore is in Settings.
- **Audio:** the equalizer is an Android system effect and is hidden on iPhone. Crossfade duration can be set in code but is not applied as a real crossfade graph. The ribbon animation in the player does not read the sound. Volume normalization is not implemented.
- **Platform support:** Android has MethodChannels for local audio + a home-screen widget, background media service (`stopWithTask=false`), and MediaStore scanning. iOS runs the Flutter UI and background audio; songs on the phone, the widget, the equalizer and voice are Android-only.

## License

For personal learning use only. See the disclaimer at the top.
