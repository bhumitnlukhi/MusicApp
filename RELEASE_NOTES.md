# Melofy Release Notes

## Version series (uploads)

| Upload | Version | Build (`versionCode`) | Focus |
|---|---|---|---|
| 1st | **1.1.0** | 1 | First live series build |
| 2nd | **1.2.0** | 2 | Follow-up release |
| 3rd | **1.3.0** | **3** | Phases 1–3 complete (this release) |

Semver: bump **minor** for a feature wave; bump **patch** (e.g. 1.3.1) only for hotfixes. Always increase `versionCode` (`+N` in `pubspec.yaml`) for every store/sideload upload.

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

## Not in this release (later)

- **Phase 4:** EQ, sleep timer, crossfade/gapless, real visualizer → planned **1.4.0**
- **Phase 5:** Legal catalog fallback, search history/suggestions → planned **1.5.0**
- **Phase 6:** Tablet layouts, library export/import → planned **1.6.0**

---

## Verification & Quality Assurance
- Static analysis targeting **0 issues** (`flutter analyze`).
- Unit coverage for TasteStore CRUD + legacy migrate, dynamic RankWeights, less-like-this penalty, lyrics parser, stream quality.
- Existing recommendation, lyrics, and layout tests remain in the suite.
