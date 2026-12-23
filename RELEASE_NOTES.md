# Melofy Release Notes

## Version series (uploads)

| Upload | Version | Build (`versionCode`) | Focus |
|---|---|---|---|
| 1st | **1.1.0** | 1 | First live series build |
| 2nd | **1.2.0** | 2 | Follow-up release |
| 3rd | **1.3.0** | 3 | Phases 1–3 complete |
| 4th | **1.4.0** | **4** | Search ranking, lyric resolve, living radio queue, audio controls |

Semver: bump **minor** for a feature wave; bump **patch** (e.g. 1.4.1) only for hotfixes. Always increase `versionCode` (`+N` in `pubspec.yaml`) for every store/sideload upload.

---

# Melofy v1.4.0 Release Notes

**Release Date:** December 2026  
**Version:** 1.4.0  
**Build Number:** 4  
**Status:** Fourth release in the 1.x series — search/queue work plus audio and layout polish  

---

## What's New in v1.4.0

### Search
- Song search uses catalog page **`p=1`**, then on-device **canonical ranking** so popular original recordings sit ahead of karaoke, lofi, remix, and slowed copies unless the query asked for that edition.
- Same-work versions collapse under one row, with an **Other versions** expander.
- **Top Result** card for the best song, artist, or album.
- Lyric taps go through **`LyricResolver`**: re-rank LRCLIB hits, search the catalog, score by title / artist / duration / play count. Playback no longer falls back to the first catalog hit without scoring.
- Tapping a song or lyric match still plays **only that seed**. Up Next is radio, not the search result list.
- Trending Now taps start seed radio instead of dumping the whole trending list.
- Recent search chips stay on the idle Search screen.

### Queue and radio
- Search / lyric playback opens a **living session**: Now Playing, Your Queue, and Radio from the seed.
- Play next / Add to queue stay in **Your Queue**. Radio refill replaces only the radio tail.
- Album, playlist, and Liked playback keep the rest of the list. Autoplay appends radio only when that list is nearly finished.
- Radio fill skips same-work copies, listening history, mood clashes, and edition tracks when the seed is an original.
- Early skip shows a **Less like this** snack.
- After two completed radio songs, the session may follow the current song. Live fill still requests radio for that current seed.
- Queue swipe and radio refill follow track ids, so shuffle does not wipe Play-next songs or the rest of an album list.

### Playback and audio
- **5-band equalizer** with Flat / Bass / Treble / Vocal / Rock / Pop / custom gains (Android DSP).
- **Sleep timer**: 15 / 30 / 45 / 60 minutes, end of track, or custom; volume fades over the last 30 seconds.
- **Playback speed** 0.5x–2.0x.
- Now Playing can switch between artwork and an animated spectrum view.
- Mini player shows a sleep-timer badge while a timer is active.

### Layout, library, and settings
- Side **navigation rail** on widths ≥ 600 dp.
- Landscape Now Playing split: artwork on the left, controls on the right.
- **JSON backup / restore** for likes, playlists, recents, EQ, bitrate, and search history.
- Settings About chip shows **v1.4.0+4**.

### Docs
- README, release notes, search/queue plan, and development plan synced to **1.4.0+4**.

---

## Verification notes for this release

Checked against the current tree before versioning:

- `flutter analyze`: no issues.
- `flutter test`: 111 passed, 1 skipped. Live catalog probes in `test/search_queue_phase0_test.dart` run only with `--dart-define=MELOFY_LIVE_PROBE=true`.
- Search ranking, lyric resolve, queue session, radio pool, EQ, sleep timer, backup, and layout tests are in the suite.
- Fixed before the version bump: autoplay no longer wipes an album / playlist queue; session lanes stay in sync after skip / remove / advance; radio refill and Queue swipe follow track ids after shuffle.

Still open (not claimed as done in this release):

- Search autocomplete dropdown while typing.
- Lyric matches on the All tab.
- Mood-query rewrite with the listener's languages.
- Wiring `RadioPool` into the live fill path, co-seed station fetches from the original tapped song, discovery Familiar / Balanced / Discover setting, and 40% seed prefetch.
- Queue drag-to-reorder.
- Real crossfade, live FFT visualizer, volume normalization.
- Licensed Jamendo / Audius fallback (current fallback tracks are placeholders).
- iOS local-audio scanning.

---

# Melofy v1.3.0 Release Notes

**Release Date:** December 2026  
**Version:** 1.3.0  
**Build Number:** 3  
**Status:** Third release in the 1.x series — Phases 1–3 complete  

---

## What's New in v1.3.0

### Phase 1 — Foundation, reliability & Settings
- Dedicated **Settings** screen (theme, bitrate, autoplay, personalization, languages, cache, About & Legal).
- Theme mode: System / Dark / Light / Dynamic per tab.
- Streaming bitrate preference with `_320` → `_160` → `_96` fallback on load failure.
- Android media service keeps playing when the task is swiped away (`stopWithTask=false`).
- Bounded repository LRU cache (100 entries, 15-minute TTL).
- Privacy Policy wording aligned with real network/storage behavior.

### Phase 2 — Deep lyrics
- Search → **Lyrics** filter (search by lyric snippet via LRCLIB).
- Enhanced-LRC word karaoke, tap-to-seek, manual timing offset (±100 / ±500 ms).
- Optional translation / secondary line toggle.
- Offline SQLite lyrics cache (`melofy_lyrics.db`) + lyrics.ovh plain fallback + queue prefetch.

### Phase 3 — Next-gen on-device recommendations
- **SQLite TasteStore** (`melofy_taste.db`): events, blocks, taste profile, co-occurrence; soft prune at 50k; legacy prefs migration.
- **Taste onboarding quiz** (languages → artists → genres); Settings retake; soft Home banner.
- Dynamic **Daily Mix**, **Language Focus**, and **Deep Cuts** home rows.
- Context-aware `RankWeights.forContext`; “Why this song?”, “Less like this”, “Don’t play this artist”.
- Settings taste dashboard (top artists, unblock lists, reset history).
- Recently played strip raised to 50.

### Docs
- README, competitive analysis, and development plan synced to Phases 1–3 / v1.3.0.

---

## Verification & Quality Assurance
- Static analysis targeting **0 issues** (`flutter analyze`).
- Unit coverage for TasteStore CRUD + legacy migrate, dynamic RankWeights, less-like-this penalty, lyrics parser, stream quality.
- Existing recommendation, lyrics, and layout tests remain in the suite.
