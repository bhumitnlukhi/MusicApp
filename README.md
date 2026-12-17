# Melofy — Flutter Music App

A music streaming app built with Flutter, with a bold editorial design: ink-black and warm off-white screens, condensed headlines and a single neon accent. The accent **changes with every song**, using a color taken from the album art.

> ⚠️ **Learning project only.** Music comes from cloud_media's **unofficial** API (via the [`cloud_media`](https://pub.dev/packages/cloud_media) package). Those songs are copyrighted, and using these endpoints goes against cloud_media's Terms of Service. Don't publish this app to the Play Store / App Store, and don't monetize it. See [Switching the music source](#switching-the-music-source) for legal alternatives.

---

## Features

- **Discover**: hero mix, recently played, your mixes, popular artists, and filter chips (For You, Mood, New Releases, Charts)
- **Search**: live search across songs, artists and albums, plus Trending Now and Browse by Genre
- **Library**: create, rename and delete playlists; Liked Songs; followed artists; saved albums
- **Artist page**: photo header, follower count, Follow button, popular songs, albums, About tab
- **Album / playlist pages**: play, shuffle, save album, remove from playlist
- **Now Playing**: large artwork, waveform scrubber, shuffle, repeat (all / one), like
- **Synced lyrics**: the current line is highlighted and auto-scrolls; tap a line to jump to it
- **Queue**: drag to reorder, swipe to remove, clear, shuffle, repeat
- **Mini player** on every screen
- **Background playback** with lock-screen / notification controls (Android and iOS)
- **Per-song color theme**: the accent and background colors are taken from each song's album art and fade in smoothly
- Library data is **saved on the device** (liked songs, playlists, followed artists, saved albums, recently played)
- **For You** ranks songs from on-device listening signals. Autoplay can append similar songs when the queue is nearly finished. Personalization and recommendation history can be turned off or reset from the Privacy Policy screen.

## Screens

| Screen | Theme |
|---|---|
| Onboarding | Light |
| Discover (Home) | Dark |
| Search | Light |
| Your Library | Dark |
| Playlist / Album / Liked Songs | Light |
| Artist | Dark |
| Now Playing | Dark, tinted with the song's color |
| Lyrics | Light |
| Queue | Dark, tinted with the song's color |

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
├── main.dart                     # App entry: background audio init + providers
├── core/theme/
│   └── app_theme.dart            # Colors, fonts, light/dark themes, ThemedScreen
├── data/                         # No Flutter UI code in here
│   ├── models.dart               # Track, Artist, Album, Mix, UserPlaylist, Lyrics
│   ├── music_repository.dart     # Interface the UI talks to
│   ├── cloud_media_repository.dart  # cloud_media implementation (+ request cache)
│   ├── lyrics_repository.dart    # LRCLIB lyrics (synced + plain)
│   └── catalog.dart              # Curated mixes, genres, artists (edit freely)
├── state/                        # ChangeNotifiers (provider)
│   ├── player_controller.dart    # just_audio player + queue, shuffle, repeat
│   ├── library_controller.dart   # Likes, playlists, follows → shared_preferences
│   ├── accent_controller.dart    # Picks each song's colors from its album art
│   ├── home_controller.dart      # Home content rebuilt on every open
│   └── recommendation/          # On-device hybrid recommender
├── personalization/              # Languages, optional region, location source
└── ui/
    ├── navigation.dart           # All screen-to-screen navigation
    ├── screens/                  # One file per screen
    └── widgets/                  # Artwork, TrackTile, MiniPlayer, waveform, …
test/
├── widget_test.dart              # Mix building, JSON, formatters
├── personalization_test.dart     # Languages, regions, radio candidates, home
├── recommendation_test.dart      # Ranking, taste, metrics
├── layout_overflow_test.dart     # Every screen at small/large/landscape sizes
└── playlist_dialog_test.dart     # Create-playlist dialog regression test
```

### How it fits together
- **The UI never calls an API directly.** Screens ask `MusicRepository` for plain app models (`Track`, `AlbumSummary`, …), so the music source can be swapped without touching the UI.
- **State** is handled by three `ChangeNotifier`s shared with `provider`:
  - `PlayerController` owns a single `AudioPlayer`. Its `queue` always matches the player's play order, so the Queue screen can show and reorder it directly.
  - `LibraryController` stores the user's data as JSON in `shared_preferences`.
  - `AccentController` watches the current song and produces its colors.
- **Theming:** each screen is wrapped in `ThemedScreen(dark: true/false)`. Read colors with `context.palette` (`bg`, `fg`, `muted`, `surface`, `border`, `accent`, `accentDeep`).

---

## Recommendations

The recommender runs on the phone. It uses likes, follows, playlists, recently played songs, skips, completions, and searches. The catalog supplies title, artist, album, language, year, composer, duration, and play count. It does not supply BPM, energy, danceability, or audio embeddings, and the app does not invent those.

Because there is no shared listener graph, collaborative filtering is item-to-item co-listening on this device, not a multi-user model. Next-song prediction is a session transition table. A GRU or learning-to-rank model is not trained here: one device does not produce enough labelled transitions.

For You and autoplay fall back to language-specific catalog searches when history is empty or a catalog endpoint fails. Ranking 400 in-memory candidates is covered by a unit test with a 300 ms budget. That test measures the ranker only, not network search.

### Where candidates come from

The catalog has its own recommendation endpoints, and those are tried first. Text search only matches words in titles, so it is the last fallback.

| Need | Endpoint | What is sent |
| --- | --- | --- |
| Autoplay / queue / "Because you played" | `webradio.createEntityStation` + `webradio.getSong` (queue of the current song plus up to two earlier songs in the same language), `reco.getreco`, `webradio.createArtistStation` | Song ids, artist name |
| Home feed, charts, new releases, artists | `webapi.getLaunchData` | `L` cookie with the listener's languages, e.g. `gujarati,hindi` |
| Chart and editor playlists | `playlist.getDetails` | Playlist id |
| "Because you searched" | `search.getResults` + `reco.getreco` on the top hit | The listener's own search text |

The radio endpoints only answer when called with `ctx=android`. Search ignores the language cookie, so language-specific mixes put the language in the query ("gujarati romantic songs"), which the catalog treats as a filter.

The catalog has no location parameter. Location is turned into a language on the device instead (below), and only language names are sent.

### Languages and region

`PersonalizationController` resolves up to three languages from, in order of weight: languages the user picked, what they play and like, their region, and the device language list. Listeners in India also get Hindi. A listener in Gujarat gets Gujarati and Hindi; in Delhi, Hindi.

Region is opt-in ("Use my region" on the Music Languages screen, reachable from Home or Privacy). It asks for coarse location only, never at launch, and maps the position to a state with a built-in table of anchor cities (`regions.dart`). Coordinates are not stored or sent; only the state name and its languages are kept. Outside India no region is guessed.

The ranker adds two terms on top of taste: the catalog's own relevance order for station and "similar" results, and language fit. Songs in a language the listener does not use are scaled down, songs skipped early in the last 14 days are never suggested, and the seed's other recordings are dropped from radio.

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

- **Home / Search content:** edit [`lib/data/catalog.dart`](lib/data/catalog.dart). Each mix is a list of search queries whose results are interleaved and de-duplicated. cloud_media search mostly matches song titles, so **artist names work best** as queries.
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
| `cloud_media` | cloud_media search, songs, albums, artists (unofficial) |
| `just_audio` + `just_audio_background` | Playback, playlist queue, background audio + lock-screen controls |
| `provider` | State management |
| `cached_network_image` | Artwork loading + caching |
| `google_fonts` | Bebas Neue, Inter, JetBrains Mono |
| `dio` | HTTP for LRCLIB lyrics |
| `shared_preferences` | Saving the user's library on device |
| `material_color_utilities` | Color extraction for the per-song theme |

Lyrics come from [LRCLIB](https://lrclib.net), a free, open lyrics database. No API key is needed.

---

## Known limitations

- **Unofficial API:** cloud_media can change or block its endpoints at any time, which would break search and playback.
- **Mixes are search-based:** the package doesn't expose cloud_media playlists, so "Chill Mix", the genres and so on are built from searches, and results can sometimes be off-topic.
- **Lyrics** aren't available for every song, especially regional tracks.
- **Library is stored on the device only:** there are no accounts and no sync. Uninstalling the app deletes it.
- **Not tested on Android** (Android is configured, but the app has only been run on the iOS Simulator so far).

## License

For personal learning use only. See the disclaimer at the top.
