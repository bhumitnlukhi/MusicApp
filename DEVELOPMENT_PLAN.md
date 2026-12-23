# Melofy: Comprehensive Phase-Wise Development & Optimization Plan

## 1. Executive Summary & Architectural Goals

**Melofy** is an elegant, privacy-first, language-aware Android & cross-platform music player. This master plan outlines a phased execution strategy to transform Melofy into a high-reliability, feature-packed, and deeply personalized music application.

### Key Focus Areas:
1. **Core Reliability & Foundation**: Fix architectural bottlenecks, replace raw `SharedPreferences` with a resilient SQLite storage engine, implement stream fallback logic, and build a dedicated Settings ecosystem.
2. **Advanced Synced Lyrics Suite**: Multi-provider lyrics fetcher (LRCLIB + fallbacks), search-by-lyrics UI, karaoke word-by-word timing, manual offset controls, translation/romanization support, and offline lyric caching.
3. **Next-Gen On-Device Recommendation Engine**: High-capacity event logging in SQLite, seed-based candidate generator, 11-signal personalized ranker tuning, taste onboarding flow, dynamic local mix generation, and transparent control UI.
4. **Playback & Audio Engineering**: Equalizer (DSP), sleep timer, volume normalization, gapless/crossfade support, and true real-time audio spectrum visualization.
5. **Search & Discovery Polish**: Instant auto-suggestions, search history tags, multi-source catalog fallback, and seamless local device audio integration.
6. **Adaptive UI & Design System**: Dark/Light theme mode toggles, tablet/foldable dual-pane views, polished motion design, and full accessibility semantics.

---

## 2. Master Phased Development Roadmap

```mermaid
graph TD
    P1[Phase 1: Foundation, Reliability & Settings] --> P2[Phase 2: Deep Lyrics Experience]
    P2 --> P3[Phase 3: Next-Gen Recommendation Engine]
    P3 --> P4[Phase 4: Audio Engine & Playback Polish]
    P4 --> P5[Phase 5: Search, Discovery & Local Media]
    P5 --> P6[Phase 6: Multi-Device Adaptive UI & Testing]
```

---

## Phase 1: Foundation, Reliability & Settings Infrastructure

> **Status (2026-12-18): Complete** for the Phase 1 scope below.
> Deferred to later phases: replacing the unofficial music source with Jamendo/Audius (`COMPETITIVE_ANALYSIS` Tier 1 #1 → Phase 5), and SQLite migration (Phase 3).

### 1.1 Goals & Scope
Eliminate critical single-points-of-failure, fix metadata accuracy issues identified in `COMPETITIVE_ANALYSIS.md`, and build a centralized **Settings Screen**.

### 1.2 Feature Specifications
- ✅ **Dedicated Settings Screen**: Personalization toggles moved out of Privacy Policy into Settings (Playback, Personalization, Audio Quality, Cache, About & Legal).
- ✅ **Theme Mode Controller**: System / Dark / Light / Dynamic per tab (`ThemeModeController` + `ThemedScreen`).
- ✅ **Stream Bitrate Fallback**: Preferred bitrate persisted (`StreamQualityController`); player retries `_320` → `_160` → `_96` on load failure.
- ✅ **Foreground Service & Lifecycle**: `stopWithTask=false`; `PlayerController` does not force-stop while audio is playing on detach.
- ✅ **Repository Caching**: Bounded LRU (max 100 entries, 15-minute TTL) + `MusicRepository.clearCache()`.

### 1.3 UI & UX Redesign
- ✅ `lib/ui/screens/settings_screen.dart` — theme, bitrate, autoplay, personalization, languages, cache clear, reset, privacy link.
- ✅ Search + Discover headers open Settings (gear icon).
- ✅ Privacy Policy wording corrected; controls replaced with a link to Settings.

### 1.4 Technical & File Changes
| Action | File Path | Description | Status |
|---|---|---|---|
| **[NEW]** | `lib/ui/screens/settings_screen.dart` | Full settings interface. | ✅ |
| **[NEW]** | `lib/state/theme_mode_controller.dart` | Theme mode persistence. | ✅ |
| **[NEW]** | `lib/state/stream_quality_controller.dart` | Bitrate preference + URL rewrite helpers. | ✅ |
| **[MODIFY]** | `lib/data/cloud_media_repository.dart` | LRU cache + preferred bitrate decrypt. | ✅ |
| **[MODIFY]** | `lib/state/player_controller.dart` | Lifecycle + bitrate fallback on error. | ✅ |
| **[MODIFY]** | `lib/ui/screens/privacy_policy_screen.dart` | Accurate storage/network wording. | ✅ |
| **[MODIFY]** | `lib/ui/screens/search_screen.dart` | Settings gear. | ✅ |
| **[MODIFY]** | `android/app/src/main/AndroidManifest.xml` | `stopWithTask="false"`. | ✅ |
| **[MODIFY]** | `README.md` + privacy HTML | Fix package / SQLite / "zero data" claims. | ✅ |

---

## Phase 2: Deep Lyrics Experience (Advanced Synced Lyrics & Search)

> **Status (2026-12-18): Complete** for the Phase 2 scope below.
> Deferred: full ID3/FLAC tag extraction for local files (`EmbeddedLyricsReader` hook is wired; reader implementation → Phase 5).

### 2.1 Goals & Scope
Build a best-in-class lyrics system. Expand LRCLIB integration, implement full-text search by lyric snippets, add word-by-word karaoke-style animation, provide manual timing offset controls, support translations, and enable offline lyric caching.

### 2.2 Feature Specifications
1. ✅ **Search by Lyrics UI & Engine**:
   - `LyricsRepository.search(query)` exposed via "Lyrics" filter tab in `SearchScreen`.
   - Results show title/artist + 2-line snippet with neon accent highlight; tap resolves a playable stream and opens lyrics.
2. ✅ **Karaoke Word-by-Word & Enhanced Line Sync**:
   - Enhanced LRC (`<mm:ss.xx>word`) parsed in `LrcParser`.
   - Active line kinetic scale + accent glow; `Scrollable.ensureVisible` follow; tap-to-seek.
3. ✅ **Manual Timing Offset Adjuster**:
   - Floating chip + `LyricsOffsetDialog` with ±100 / ±500 ms; persisted per track in SQLite (`offset_ms`).
4. ✅ **Lyric Translation & Romanization**:
   - Secondary lines when synced + plain LRCLIB payloads align; toggle in floating controls.
5. ✅ **Multi-Provider & Offline Lyric Caching**:
   - SQLite cache → optional embedded reader → LRCLIB → lyrics.ovh fallback.
   - Prefetch next 2 queue tracks via `LyricsController` / `prefetchQueue`.

### 2.3 UI & UX Redesign
- ✅ `lib/ui/screens/lyrics_screen.dart` — kinetic focus, word karaoke, floating timing / translation / reload.
- ✅ `lib/ui/screens/search_screen.dart` — filter pills All / Songs / Artists / Albums / Lyrics.
- ✅ `lib/ui/widgets/lyrics_offset_dialog.dart` — precision offset sheet.

### 2.4 Technical & Architectural Implementation
```
User Lyric Query -> LyricsRepository.search() -> LRCLIB API
Track fetch     -> Memory future cache
                -> SQLite LyricsCache (synced / plain / offset)
                -> EmbeddedLyricsReader? (local tags, Phase 5)
                -> LRCLIB /get + /search
                -> lyrics.ovh plain fallback
                     │
              LrcParser → lines + words + translation
```

| Action | File Path | Description | Status |
|---|---|---|---|
| **[NEW]** | `lib/data/lyrics/lrc_parser.dart` | Pure LRC / enhanced-LRC / snippet parser. | ✅ |
| **[NEW]** | `lib/data/lyrics/lyrics_cache.dart` | SQLite offline lyrics + offset store. | ✅ |
| **[MODIFY]** | `lib/data/lyrics_repository.dart` | Multi-provider, prefetch, search hits, invalidate. | ✅ |
| **[NEW]** | `lib/state/lyrics_controller.dart` | Session offset / translation / prefetch. | ✅ |
| **[MODIFY]** | `lib/ui/screens/lyrics_screen.dart` | Kinetic karaoke lyrics UI. | ✅ |
| **[MODIFY]** | `lib/ui/screens/search_screen.dart` | Lyrics filter + hit tiles. | ✅ |
| **[NEW]** | `lib/ui/widgets/lyrics_offset_dialog.dart` | Timing adjustment sheet. | ✅ |
| **[NEW]** | `test/lyrics_parser_test.dart` | Parser / offset / snippet unit tests. | ✅ |

---

## Phase 3: Next-Gen On-Device Recommendation Engine

> **Status (2026-12-18): Complete** for the Phase 3 scope below.
> Shipped in production build **1.3.0+3** (3rd upload in the 1.x series). Soft event prune at 50k (not unbounded growth). Lyrics remain in `melofy_lyrics.db` (shared Drift merge deferred).

### 3.1 Goals & Scope
Upgrade Melofy's recommendation stack into an industry-leading on-device personalization engine. Migrate from `SharedPreferences` to a robust SQLite database, implement multi-candidate generation, build custom local dynamic mixes, create a Taste Onboarding Quiz, and introduce transparent user feedback controls.

### 3.2 Feature Specifications
1. ✅ **SQLite TasteStore (`sqflite`)**: `listening_events`, `taste_profile`, `track_co_occurrences`, `blocked_*` in `melofy_taste.db`; legacy prefs migration; soft prune at 50k; recent strip raised to 50.
2. ✅ **Taste Onboarding Quiz**: First-run after welcome; Settings retake; soft Home banner for existing users.
3. ✅ **Multi-Stage Candidate Generator**: Upstream stations + local co-occurrence candidates + generative Daily Mix / Language Focus / Deep Cuts + `sameRecording` diversification.
4. ✅ **Enhanced 11-Signal Ranker**: Context-aware `RankWeights.forContext`; less-like-this / hide-artist negatives.
5. ✅ **Explainability & Settings dashboard**: “Why this song?” sheet; top artists; unblock lists.

### 3.3 UI & UX Redesign
- ✅ `lib/ui/screens/taste_onboarding_screen.dart`
- ✅ Home dynamic mix rows + taste banner
- ✅ Track actions: Why this song / Less like this / Don’t play this artist

### 3.4 Technical Architecture & Signal Pipeline

```mermaid
flowchart TD
    SubGraph1[Candidate Generation] --> RadioStation[Upstream Radio / Reco APIs]
    SubGraph1 --> CoOccurrence[Local Co-occurrence Graph]
    SubGraph1 --> MixGenerators[Generative Local Mixes]
    
    RadioStation --> CandidatePool[Candidate Pool]
    CoOccurrence --> CandidatePool
    MixGenerators --> CandidatePool

    CandidatePool --> Ranker[11-Signal Dynamic Ranker]
    
    SubGraph2[Signals] --> Ranker
    TasteDB[(SQLite Taste & Event Log)] --> Ranker
    
    Ranker --> Penalties[Language & Repeat Penalties]
    Penalties --> Diversification[Artist Cap & Remix Deduplication]
    Diversification --> FinalQueue[Final Personalized Feed / Autoplay Queue]
```

| Action | File Path | Description | Status |
|---|---|---|---|
| **[NEW]** | `lib/data/db/app_database.dart` | SQLite TasteStore (`listening_events`, `taste_profile`, `co_occurrences`, blocks). | ✅ |
| **[NEW]** | `lib/ui/screens/taste_onboarding_screen.dart` | Interactive onboarding taste selector UI. | ✅ |
| **[MODIFY]** | `lib/recommendation/engine.dart` | Co-occurrence candidates + dynamic mixes. | ✅ |
| **[MODIFY]** | `lib/recommendation/ranker.dart` | Dynamic weights + less-like-this penalty. | ✅ |
| **[MODIFY]** | `lib/recommendation/controller.dart` | TasteStore persistence + explainability APIs. | ✅ |
| **[NEW]** | `lib/ui/widgets/explainability_bottom_sheet.dart` | Signal breakdown visualization card. | ✅ |
| **[NEW]** | `test/taste_store_test.dart` | Store / migrate / weight / penalty tests. | ✅ |

---

## Phase 4: Playback Engine & Audio Enhancements

### 4.1 Goals & Scope
Provide high-end audio playback features available in tier-1 music services: built-in Equalizer, Sleep Timer, Volume Normalization, Crossfade/Gapless transitions, Playback Speed controls, and a true real-time audio spectrum visualizer.

### 4.2 Feature Specifications
- **Audio Equalizer (DSP)**:
  - 5-band / 10-band equalizer presets (Flat, Bass Boost, Treble Boost, Vocal, Rock, Pop) + custom slider adjustments.
- **Sleep Timer**:
  - Options: 15m, 30m, 45m, 60m, End of Track, Custom duration.
  - Smooth volume fade-out over the final 30 seconds before pausing.
- **Crossfade & Gapless Playback**:
  - Configurable crossfade duration (0s to 12s) between queue transitions using `just_audio` audio pipelines.
- **Playback Speed & Volume Normalization**:
  - Speed adjustment (0.5x to 2.0x).
  - Loudness enhancement & volume normalization via audio processing.
- **True Real-time Audio Visualizer**:
  - Replace current decorative (seeded random) waveform scrubber with an interactive real-time audio FFT spectrum visualizer (or precise audio waveform overview).

### 4.3 UI & UX Redesign
- **Equalizer Sheet** (`lib/ui/widgets/equalizer_sheet.dart`):
  - Sleek vertical band sliders with neon accent indicators and preset chip carousel.
- **Sleep Timer Picker**:
  - Quick-select modal accessible directly from Now Playing options.
  - Floating countdown badge on mini-player when active.
- **Now Playing Visualizer Toggle**:
  - Toggle between Album Cover, Interactive Waveform, and Synced Lyrics.

### 4.4 Technical & File Changes
| Action | File Path | Description |
|---|---|---|
| **[NEW]** | `lib/ui/widgets/equalizer_sheet.dart` | UI for 5-band EQ sliders and preset selector chips. |
| **[NEW]** | `lib/ui/widgets/sleep_timer_dialog.dart` | Sleep timer selection and countdown manager. |
| **[MODIFY]** | `lib/state/player_controller.dart` | Wire `just_audio` equalizer effects, crossfade audio graph, sleep timer timer loops, and speed controls. |
| **[MODIFY]** | `lib/ui/widgets/waveform_seek_bar.dart` | Upgrade waveform generator with true audio frame data analysis or interactive seek graph. |
| **[MODIFY]** | `lib/ui/screens/now_playing_screen.dart` | Integrate visualizer modes, sleep timer button, and audio control shortcuts. |

---

## Phase 5: Search, Discovery & Content Expansion

### 5.1 Goals & Scope
Elevate search capabilities to match top streaming apps, provide instant auto-complete suggestions, maintain recent search history tags, integrate secondary legal music source fallbacks (Jamendo/Audius), and polish local device audio handling.

### 5.2 Feature Specifications
- **Instant Search Auto-Suggestions**:
  - Real-time debounced search suggestions as the user types (with top song & artist quick-preview).
- **Recent Search History**:
  - Interactive search history tags on focus, with one-tap removal and clear history option.
- **Secondary Catalog Fallback Source (Jamendo / Audius)**:
  - Plug-in fallback repository implementation (`FallbackMediaRepository`) under `MusicRepository` interface to guarantee continuous stream playback if primary upstream service is unreachable.
- **Enhanced Local Audio Player**:
  - Support Android MediaStore & iOS Document directory audio scanning.
  - Tag extractor for local FLAC/MP3 metadata (album art, Embedded LRC lyrics, genre).

### 5.3 UI & UX Redesign
- **Search Screen Redesign** (`lib/ui/screens/search_screen.dart`):
  - Search bar with instant clear button and micro-spinner indicator.
  - "Recent Searches" horizontal chip bar.
  - Auto-suggest popup dropdown before submitting query.
  - Filter chips: All, Songs, Artists, Albums, Playlists, Lyrics.
- **Local Audio Tab**:
  - Scanner progress indicator, folder browser view, and metadata edit option.

### 5.4 Technical & File Changes
| Action | File Path | Description |
|---|---|---|
| **[MODIFY]** | `lib/ui/screens/search_screen.dart` | Comprehensive search redesign with auto-suggestions, history chips, and filter tabs. |
| **[NEW]** | `lib/data/fallback_media_repository.dart` | Secondary legal streaming API provider for stream redundancy. |
| **[MODIFY]** | `lib/state/local_audio_controller.dart` | Add cross-platform local file parsing, embedded tag extraction, and folder hierarchy scanning. |
| **[MODIFY]** | `lib/ui/screens/library_screen.dart` | Add local media folder browser and iOS audio support handlers. |

---

## Phase 6: Multi-Device Responsive UI, Performance & Final Polish

### 6.1 Goals & Scope
Ensure flawless cross-device operation. Build adaptive responsive layouts for tablets, foldables, and desktop/web windows, optimize memory footprint and frame rates (60/120fps), and achieve comprehensive test coverage.

### 6.2 Feature Specifications
- **Adaptive Layout System**:
  - Dual-pane layout for screens >= 600dp width (Left: Navigation Rail & Queue/Library; Right: Content / Now Playing).
  - Landscape orientation Now Playing screen (Left: Album Art + Visualizer; Right: Synced Lyrics + Queue).
- **Performance Optimizations**:
  - Memory leak audit on image caches and player stream subscriptions.
  - Repaint boundary isolation for dynamic animated elements (visualizer, kinetic lyrics).
  - Pre-warmed custom shaders for smooth accent gradients.
- **Library Export & Import (Backup & Restore)**:
  - JSON-based backup/restore tool in Settings for offline library transfer across devices.

### 6.3 UI & UX Redesign
- **Tablet / Foldable Dual-Pane View**:
  - Continuous side-by-side view replacing full-screen modal stack on large viewports.
- **Navigation Rail**:
  - Automatically switches bottom navigation bar to vertical `NavigationRail` on wide screens.

### 6.4 Technical & File Changes
| Action | File Path | Description |
|---|---|---|
| **[MODIFY]** | `lib/ui/screens/home_shell.dart` | Add `LayoutBuilder` adaptive breakpoint switching (BottomBar vs NavRail). |
| **[MODIFY]** | `lib/ui/screens/now_playing_screen.dart` | Implement landscape responsive multi-column layout. |
| **[NEW]** | `lib/core/utils/backup_service.dart` | JSON export/import service for playlists, history, and taste settings. |
| **[MODIFY]** | `test/layout_overflow_test.dart` | Add tablet, foldable, and landscape layout test suites. |

---

## 3. Detailed Technical Verification & Quality Assurance Matrix

| Phase | Verification Method | Target Criteria / Metric |
|---|---|---|
| **Phase 1** | Unit & Integration Tests | 100% pass on stream fallback chain; 0 playback crashes on app swipe away; valid Settings state persistence. |
| **Phase 2** | UI & Sync Automation Tests | Lyric scroll latency < 16ms (60fps); LRC timestamp parsing accuracy 100%; offset adjustment persistence verified in DB. |
| **Phase 3** | Recommender Offline Benchmark | Recommendation generation latency < 250ms for 50 candidates; NDCG@10 > 0.75; SQLite event throughput > 500 ops/sec. |
| **Phase 4** | Audio Buffer & DSP Audit | Equalizer band modification verified without audio clipping; Sleep timer smooth volume attenuation verified; FFT visualizer 60fps frame rate. |
| **Phase 5** | Search Latency & Local Test | Search suggestion debounce 300ms; Local file scan 1000 tracks < 2 seconds; Fallback stream switches in < 1.5s on primary 404. |
| **Phase 6** | Multi-Viewport Layout Testing | Zero pixel overflow on phone (360dp), tablet (800dp), foldable (600dp), and landscape modes; zero unhandled memory leaks over 30min stress run. |

---

## 4. Immediate Next Steps & Execution Order

1. ✅ **Phase 1** — Foundation, Settings, stream fallback, theme mode (complete).
2. ✅ **Phase 2** — Deep lyrics experience (complete; embedded tag reader deferred to Phase 5).
3. ✅ **Phase 3** — SQLite taste/events, onboarding quiz, dynamic mixes, explainability UI (complete in **1.3.0+3**).
4. **1.4.0+4** — Search ranking / lyric resolve / living radio queue, plus EQ, sleep timer, speed, backup, and wide layout. Crossfade, live FFT, licensed catalog fallback, and typed autocomplete UI remain open. See [`RELEASE_NOTES.md`](RELEASE_NOTES.md).

### Version series

| Upload | Version | Phases |
|---|---|---|
| 1st | 1.1.0 | Pre–phase baseline |
| 2nd | 1.2.0 | Interim |
| 3rd | 1.3.0+3 | Phases 1–3 complete |
| **4th** | **1.4.0+4** | **Search/queue + audio/layout polish** |

### Related docs (keep in sync with this plan)

| Doc | Role after 1.4.0 |
|---|---|
| [`RELEASE_NOTES.md`](RELEASE_NOTES.md) | v1.4.0+4 changelog + upload history |
| [`README.md`](README.md) | Product overview, structure, packages, limitations |
| [`SEARCH_QUEUE_PLAN.md`](SEARCH_QUEUE_PLAN.md) | Search and queue design; remaining gaps listed in release notes |
| [`COMPETITIVE_ANALYSIS.md`](COMPETITIVE_ANALYSIS.md) | Competitor scorecard + issue tracker |
