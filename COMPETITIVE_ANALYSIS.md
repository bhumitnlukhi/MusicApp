# Melofy vs Spotify vs Gaana vs YouTube Music

A feature-by-feature comparison covering recommendations, reliability, flexibility, UI/UX, catalog, privacy and legal risk.

**How to read this document**

- **Melofy** claims come from reading this repository (**v1.4.0+4**, 4th upload). File references are included so you can verify them. Search ranking, lyric resolve, living radio queue, EQ, and sleep timer landed in 1.4.0; see [`RELEASE_NOTES.md`](RELEASE_NOTES.md) for what is still open.
- **Spotify / Gaana / YouTube Music** claims come from general public knowledge of those products. They change often, so check the current app before you quote a competitor claim externally.
- Scores in section 12 are my own judgement, not measured benchmarks.
- **Roadmap progress:** 1.4.0 ships search/queue work plus EQ, sleep timer, backup, and wide layout. Licensed catalog fallback, typed autocomplete UI, real crossfade, and live FFT remain open.

---

## 1. TL;DR

| | Melofy | Spotify | Gaana | YouTube Music |
|---|---|---|---|---|
| **What it is** | A **client app** (a player and UI) on top of a third-party unofficial API | A **platform**: licensed catalog, global servers, accounts, ML | A **licensed Indian streaming service** | A **licensed Google service** on YouTube's catalog and graph |
| **Strongest at** | Design identity, privacy, on-device personalization, Indian-language awareness, local files, explainable taste controls | Recommendations, ecosystem, features, polish | Indian and regional catalog, local-language focus | Catalog breadth (covers, live, remixes, uploads), video |
| **Weakest at** | Legal standing, single-source reliability, feature depth vs platforms, scale | Free-tier limits, cost | Product depth, recommendation quality, global reach | UI complexity, regional recommendation consistency |
| **Can ship publicly?** | **No.** The README says so itself | Yes | Yes | Yes |

**Bottom line:** Melofy is a well-built **portfolio and learning project**. Its UI is more distinctive than any of the three. Its recommendation code is thoughtful for a single-device system (SQLite taste store, taste onboarding, dynamic mixes, “Why this song?”). It is **not** a competitor to these services on catalog, reliability, features or legality. The gap comes mostly from missing infrastructure (licensed content, a backend, accounts, a multi-user dataset), not from code quality.

---

## 2. What Melofy actually is (verified from code)

### 2.1 Architecture

```
UI (Flutter, provider)
  └─ MusicRepository (interface)                lib/data/music_repository.dart
       └─ CloudMediaRepository                  lib/data/cloud_media_repository.dart
            └─ HTTP to a third-party music API (Dio) + bounded LRU cache
  └─ LyricsRepository  →  SQLite LyricsCache → LRCLIB → lyrics.ovh
  └─ PlayerController  →  just_audio + just_audio_background (+ bitrate fallback)
  └─ LibraryController →  SharedPreferences (JSON) — likes, playlists, follows
  └─ RecommendationController / Engine / Ranker
       └─ TasteStore (SQLite melofy_taste.db) — events, blocks, co-occurrence, taste profile
  └─ Settings / ThemeMode / StreamQuality controllers
  └─ LocalAudioController → Android MediaStore via MethodChannel
```

### 2.2 The music source

- `CloudMediaRepository._decodeBaseUrl()` base64-decodes to **`https://www.jiosaavn.com/api.php`**.
- Stream URLs are decrypted in the app with a **hard-coded DES key** (`_decryptStreamUrl`). Preferred bitrate is user-selectable in Settings; on load failure the player retries `_320` → `_160` → `_96`.
- There is **no** `cloud_media` pub.dev package. The README correctly describes a direct Dio client.
- This is an **unofficial, undocumented, ToS-violating** use of a commercial service's internal API. The README admits this and says not to publish or monetize the app.

This one fact still drives most of the reliability, legal, scale and catalog differences below. A legal fallback source is planned for **Phase 5**.

### 2.3 What is genuinely implemented

- Home feed with language-localized content (`webapi.getLaunchData`), saved so it paints offline.
- Personalized **Daily Mix**, **Language Focus**, and **Deep Cuts** rows (Phase 3), plus editorial mixes from `catalog.dart`.
- Search for songs, artists and albums, with filter pills including **Lyrics**; client-side re-ranking by exact title, prefix, play count and relevance.
- Artist, album and playlist pages.
- Likes, playlists, followed artists, saved albums, recents (library in SharedPreferences; recent strip capped at **50**).
- Player with queue editing (drag, swipe, play next, add to queue), shuffle, repeat all/one, and background playback with lock-screen and notification controls (`stopWithTask=false`).
- An Android home-screen widget (`MusicWidgetProvider`).
- **Deep lyrics** (Phase 2): LRCLIB + lyrics.ovh, SQLite offline cache + per-track offset, enhanced-LRC word karaoke, translation toggle, search-by-lyrics UI.
- Local device audio (Android MediaStore).
- Per-song accent color extracted from album art.
- **Settings** (Phase 1): theme mode, bitrate, autoplay, personalization, languages, cache clear, taste dashboard.
- **Taste onboarding quiz** + Home banner + Settings retake (Phase 3).
- Full on-device recommendation stack with explainability and negative feedback (section 4).
- Layout-overflow tests plus unit coverage for taste store, lyrics parser, stream quality, and ranking.

---

## 3. Feature comparison

Legend: ✅ full, 🟡 partial or limited, ❌ missing, ⚠️ present but with a caveat.

### 3.1 Core playback

| Feature | Melofy | Spotify | Gaana | YT Music |
|---|---|---|---|---|
| Streaming playback | ⚠️ works while the unofficial API works | ✅ | ✅ | ✅ |
| Background and lock-screen controls | ✅ | ✅ | ✅ | ✅ |
| Queue (reorder, remove, play next) | ✅ | ✅ | ✅ | ✅ |
| Shuffle / repeat | ✅ | ✅ | ✅ | ✅ |
| Gapless playback | 🟡 left to the player engine, not configured (**Phase 4**) | ✅ | 🟡 | 🟡 |
| Crossfade | ❌ (**Phase 4**) | ✅ | ❌ | ✅ |
| Equalizer | ❌ (**Phase 4**) | ✅ | 🟡 | ✅ |
| Volume normalization | ❌ (**Phase 4**) | ✅ | ❌ | ✅ |
| Playback speed | ❌ (**Phase 4**) | 🟡 (podcasts) | ❌ | ❌ |
| Sleep timer | ❌ (**Phase 4**) | ✅ | ✅ | ✅ |
| Audio quality selection | ✅ Settings bitrate + `_320`→`_160`→`_96` fallback | ✅ | ✅ | ✅ |
| Lossless | ❌ | ✅ (Premium, rolling out by region) | ❌ | ❌ |
| Offline downloads of streamed songs | ❌ | ✅ (Premium) | ✅ (Plus) | ✅ (Premium) |
| Play local device files | ✅ (Android only; iOS polish → Phase 5) | ✅ (local files) | ✅ | ✅ (uploads) |
| Cast / Connect / multi-device handoff | ❌ | ✅ | 🟡 | ✅ |
| Android Auto / CarPlay | ❌ | ✅ | 🟡 | ✅ |
| Wear OS / watch / smart speaker | ❌ | ✅ | ❌ | ✅ |
| Video (music videos) | ❌ | 🟡 | ❌ | ✅ (major strength) |
| Home-screen widget | ✅ (Android) | ✅ | ✅ | ✅ |

### 3.2 Discovery and library

| Feature | Melofy | Spotify | Gaana | YT Music |
|---|---|---|---|---|
| Personalized home | ✅ (on-device ranking + catalog feed + dynamic mixes) | ✅ | ✅ | ✅ |
| Charts / trending / new releases | ✅ (language-aware) | ✅ | ✅ | ✅ |
| Search: songs, artists, albums | ✅ | ✅ | ✅ | ✅ |
| Search: playlists, podcasts, users | ❌ | ✅ | ✅ | ✅ |
| Search suggestions / autocomplete | ❌ (debounce → results; history/suggest → **Phase 5**) | ✅ | ✅ | ✅ |
| Typo tolerance | ❌ (depends on the upstream API) | ✅ | 🟡 | ✅ |
| Voice search / hum to search | ❌ | 🟡 | ✅ (some) | ✅ (hum) |
| Search by lyrics snippet | ✅ (Search → Lyrics filter → LRCLIB) | ❌ | ❌ | ✅ |
| Browse by genre / mood | ✅ (hand-built from search queries) | ✅ | ✅ | ✅ |
| Create, rename and delete playlists | ✅ | ✅ | ✅ | ✅ |
| Collaborative / shared playlists | ❌ | ✅ (Blend, collaborative) | ❌ | 🟡 |
| Follow artists | ✅ (local) | ✅ | ✅ | ✅ (subscribe) |
| Save albums | ✅ | ✅ | ✅ | ✅ |
| Sync across devices | ❌ | ✅ | ✅ | ✅ |
| Import / export library | ❌ (**Phase 6**) | 🟡 (third-party) | ❌ | 🟡 |
| Podcasts / audiobooks | ❌ | ✅ | ✅ | ✅ (podcasts) |
| Radio / artist stations | ✅ (via upstream station endpoints) | ✅ | ✅ | ✅ |
| Synced lyrics | ✅ (karaoke, offset, SQLite cache; regional gaps remain) | ✅ | ✅ | ✅ |
| Social: friends activity, sharing | ❌ (no share action in code) | ✅ | 🟡 | 🟡 |
| Year-in-review | ❌ | ✅ (Wrapped) | 🟡 | ✅ (Recap) |

### 3.3 Distinctive Melofy features

These are things that are unusual, or better, in Melofy:

| Feature | Why it is notable |
|---|---|
| **Per-song dynamic theme** (`AccentController`) | The accent and background shift to the dominant hue of each cover. Spotify uses a gradient background on Now Playing. Melofy's version drives the whole app's accent. |
| **Explicit "Music languages" control** (up to 3, with an opt-in region hint) | Closer to how Indian listeners think than a single account-level language setting. |
| **Transparent recommendation controls** | Personalization on/off, autoplay, reset history, “Why this song?”, “Less like this”, “Don’t play this artist”, blocked lists with unblock — all in Settings / track menus. |
| **Taste onboarding quiz** | Languages → artists → genres seeds the on-device profile before the first plays. |
| **Local files and streaming in one library** | Spotify supports local files but with a clunky desktop-to-mobile sync. |
| **Fully offline-capable personalization** | Taste/events live in SQLite on device; nothing is uploaded. |

---

## 4. Recommendations (deep dive)

### 4.1 How Melofy recommends

The pipeline lives in `lib/recommendation/` and works in **four stages**. Persistence is **`TasteStore`** (`lib/data/db/app_database.dart` → `melofy_taste.db`), with soft prune at **50k** events and a one-shot migration from legacy SharedPreferences keys.

**Stage 1: Candidate generation** (`engine.dart`)

| Need | Source |
|---|---|
| "Radio" / autoplay for a seed song | `webradio.createEntityStation` (up to 5 seed ids) plus `webradio.getSong` |
| "More like this" | `reco.getreco` |
| Artist radio | `webradio.createArtistStation` |
| Trending in the listener's languages | `webapi.getLaunchData` with an `L` cookie |
| Local co-occurrence neighbors | Item-to-item pairs from `track_co_occurrences` |
| Dynamic home mixes | Generative **Daily Mix**, **Language Focus**, **Deep Cuts** ranked through the same engine |
| Plain text search | **last** fallback only, used when fewer than 14 candidates were found |
| Local library sources | Liked songs and playlist neighbors |

**Stage 2: Feature scoring** (`ranker.dart`, `taste.dart`, `similarity.dart`, `collaborative.dart`)

Each candidate gets 11 scores. Default weights live in `RankWeights`; runtime weights come from **`RankWeights.forContext`** (session rises during continuous play; freshness/discovery on weekends; language weight on cold start).

| Signal | Default weight | What it measures |
|---|---|---|
| `longTerm` | 0.25 | Artist affinity over about 180 days, with a 60-day exponential decay |
| `relevance` | 0.22 | How highly the upstream catalog ranked it (station order) |
| `session` | 0.20 | Artist affinity in the current session or the last 7 days, with a 3-day decay |
| `content` | 0.15 | Metadata similarity to seeds (artist, album, title tokens, language, duration, composer) |
| `collaborative` | 0.12 | **Single-device** item-to-item co-listening |
| `search` | 0.10 | Overlap with recent search text |
| `language` | 0.10 | Fit with the listener's languages |
| `discovery` | 0.08 | Preference for less-played and not-yet-known artists |
| `sequential` | 0.08 | Add-one-smoothed Markov transition (A→B) from this user's history |
| `freshness` | 0.05 | Release year |
| `context` | 0.05 | Language and hour-of-day affinity |

Behavior signals:

- Positive: completed 1.4, replayed 2.2, saved 2.6, liked 3.0, artist followed 2.4.
- Negative: skip penalty from 0.1 to 1.0 depending on how early the skip was, “not interested” / less-like-this, hide-artist.
- Four early skips of one artist auto-block that artist.

**Stage 3: Penalties and filters**

- A language the listener doesn't use is multiplied by 0.3.
- The last 8 played songs are multiplied by 0.15.
- Songs skipped early in the last 14 days are excluded.
- Blocked tracks and artists are dropped.
- Less-like-this artists receive an extra ranking penalty.

**Stage 4: Diversification**

- A maximum of 2 songs per artist in a list.
- Duplicate recordings are removed (`sameRecording` strips "(remix)", "(live)" and similar).

**Autoplay** appends up to 8 radio songs when 2 or fewer remain in the queue.

The recommender also includes offline metrics (precision@k, recall@k, NDCG, skip rate, discovery rate), and the code comments are honest about what it does not do.

### 4.2 How the competitors recommend (high level)

| | Spotify | YouTube Music | Gaana |
|---|---|---|---|
| **Data** | Billions of listening events from hundreds of millions of users, plus playlist co-occurrence | YouTube watch and search history across Google (if enabled), plus music-specific signals | An Indian user base with a regional listening graph, much smaller |
| **Methods** | Collaborative filtering and embeddings, audio analysis (CNNs on audio), NLP on playlists and blogs, RL for home-page ranking, newer LLM-based DJ and prompt-to-playlist | Google's large-scale deep retrieval and ranking models, with strong "similar content" from video and metadata | Mix of editorial curation, mood and language tagging and collaborative signals |
| **Flagship surfaces** | Discover Weekly, Release Radar, Daily Mix, DJ, Smart Shuffle, Blend | Mixed for You, Discover Mix, New Release Mix, Supermix, Samples feed | Editorial playlists, mood tabs, radio |
| **Cold start** | Onboarding artist picks, plus global and regional popularity | Picks genres and artists on setup, plus YouTube history if available | Language and genre selection |

### 4.3 Honest assessment: recommendations

| Dimension | Melofy | Verdict |
|---|---|---|
| **Collaborative filtering across users** | ❌ Not possible. There is no shared listener graph. The code says so. | **Biggest gap.** This is the main source of "how did it know?" on Spotify and YT Music. |
| **Audio understanding** (tempo, energy, embeddings) | ❌ Uses metadata only. The README states this. | Spotify and YT Music both analyze audio. Melofy's "content" score is artist, title, album and language matching. |
| **Sequence models** | 🟡 Markov chain on one user's history | Too little data per device for a GRU or transformer. A reasonable choice. |
| **Language and region awareness** | ✅ Strong | **Melofy's best recommendation feature.** |
| **Cold start** | ✅ Taste quiz (languages, 5+ artists, genres) + language-aware catalog fallback | Much better than pre–Phase 3. Still no multi-user priors. |
| **Where the intelligence actually comes from** | Upstream station / reco endpoints supply candidates; on-device layer re-ranks and adds local co-occurrence + generative mixes | Quality is still capped by the upstream service. |
| **Feedback loop** | ✅ Skip, complete, like, replay, not interested, less-like-this, hide artist, reset | Strong for a local app. |
| **Explainability** | ✅ “Why this song?” sheet with human labels for top signals / sources | Better than most consumer apps on transparency. |
| **Privacy of personalization** | ✅ Fully on-device (SQLite) | **Better than all three.** |
| **Time to learn** | Soft cap **50k** events; recent strip **50** songs | Enough for years of single-user history without rewriting JSON on every play. |
| **Freshness** | Home rebuilds on app open, after 30 min in the background, and on pull-to-refresh | Comparable. |
| **Exploration vs exploitation** | 🟡 A small `discovery` term and an artist cap; Deep Cuts mix helps | Spotify runs explicit exploration and A/B tests at scale. |

**Verdict:** For a single-device system, this is strong engineering. Dynamic mixes, taste onboarding, and explainability close several pre–Phase 3 gaps. It will **not** match Spotify or YT Music on taste discovery without other users and audio models.

**Where it can honestly beat them:** regional-language relevance, privacy, and user control (including visible ranking reasons).

### 4.4 Remaining weak spots (post Phase 3)

1. **Editorial mixes in `catalog.dart`** can still be off-topic (search-query templates). Personalized Daily Mix / Language Focus / Deep Cuts sit alongside them; they do not replace every row.
2. **`collaborative` remains single-device** item-to-item, so it mostly reinforces what you already play.
3. **Library (likes / playlists)** is still SharedPreferences JSON — taste/events moved to SQLite; a shared Drift merge is deferred.
4. **No cross-user graph** and no audio embeddings — structural limits, not Phase 3 bugs.
5. **Upstream dependency** — if station / reco endpoints die, candidate quality collapses even with a perfect local ranker.

---

## 5. Reliability

This remains Melofy's largest structural gap (unofficial single source). Phase 1 closed several *client-side* reliability issues.

| Dimension | Melofy | Spotify / YT Music / Gaana |
|---|---|---|
| **Single point of failure** | ❌ One unofficial endpoint. No fallback source yet (**Phase 5**). | ✅ Owned, versioned infrastructure |
| **API stability** | ❌ Undocumented `__call` / `ctx` / encrypted URL shapes | ✅ Versioned APIs |
| **Retry / backoff** | 🟡 Failed cache entries are dropped; UI Retry exists; no Dio circuit breaker | ✅ |
| **Timeouts** | ✅ 10 s connect, 15 s receive; reco/refresh caps | ✅ |
| **Expired stream URLs** | ✅ `refreshTracks` re-issues URLs before playback | n/a |
| **Offline behavior** | 🟡 Home feed + lyrics SQLite cache + local files. No catalog downloads. | ✅ Paid downloads |
| **Buffering config** | ✅ Min 15 s / max 50 s buffer, 2 s to start | ✅ Adaptive |
| **Audio CDN / bitrate** | ✅ Preferred bitrate + `_320`→`_160`→`_96` fallback on load failure | ✅ Adaptive |
| **Playback error handling** | 🟡 Snackbar on failure; auto-skip still limited | ✅ |
| **Caching** | ✅ Bounded LRU (max 100, 15-minute TTL) + `clearCache()` | ✅ |
| **Process lifecycle** | ✅ `stopWithTask="false"`; player does not force-stop while audio is playing on detach | ✅ |
| **Cross-platform maturity** | ⚠️ Android-first (local audio + widget). iOS UI + background audio work; Device Audio is Android-only | ✅ Mature on both |
| **Testing** | ✅ Unit / widget / layout / taste-store / lyrics-parser coverage. No API contract tests. No crash reporting. | ✅ Extensive |
| **Telemetry / crash reporting** | ❌ None, by design | ✅ |
| **Data safety** | 🟡 Library in SharedPreferences; taste/lyrics in SQLite. Uninstall wipes all. No export yet (**Phase 6**). | ✅ Cloud-backed |

**Realistic expectation:** an unofficial endpoint can work for months or break overnight. Treat any demo as "works today."

---

## 6. Flexibility and extensibility

| Aspect | Melofy | Big three |
|---|---|---|
| **Swap the music source** | ✅ **Best design point.** UI talks only to `MusicRepository`. | ❌ Closed |
| **Theming** | ✅ Design tokens + System / Dark / Light / Dynamic per tab + per-song accent | 🟡 Mostly fixed |
| **User-configurable settings** | ✅ Dedicated Settings (theme, bitrate, autoplay, personalization, languages, cache, taste dashboard, About & Legal) | ✅ Full settings |
| **Language control** | ✅ Up to 3 explicit languages from 17 supported, plus opt-in region | 🟡 Mixed |
| **Platform reach** | 🟡 Flutter-ready; Android local features ahead of iOS | ✅ Phone, desktop, web, TV, car, watch |
| **Accounts / multi-device** | ❌ By design | ✅ |
| **Customizing content** | ✅ `catalog.dart` is editable | ❌ |
| **Developer ergonomics** | ✅ Clear layering, FVM, pure-function ranker, TasteStore with in-memory test mode | n/a |
| **Plugin / API surface** | ❌ | 🟡 Spotify Web API / SDKs |

---

## 7. UI and UX

### 7.1 Melofy's design

- **Identity:** ink-black and warm off-white, Bebas Neue headlines, Inter UI text, JetBrains Mono for lyrics, and one neon accent that changes per song.
- **Navigation:** 4 bottom tabs (Home, Search, Library, Liked) with a gliding selection pill. The mini player sits above the nav.
- **Motion:** staggered entrances, pressable tilt-and-scale, tab fade-and-rise, spring scroll bounce, mood glow.
- **Now Playing:** large art, decorative waveform scrubber (bars seeded from track id — real FFT → **Phase 4**), lyrics and queue entry points.
- **Accessibility:** text scale clamped at 1.25x. Semantics on nav items and some buttons.

### 7.2 Comparison

| Aspect | Melofy | Spotify | Gaana | YT Music |
|---|---|---|---|---|
| **Visual distinctiveness** | ✅✅ Strong editorial identity | ✅ Recognizable | 🟡 Busier free tier | 🟡 YouTube-derived |
| **Information density** | Low to medium, calm | High | High | High |
| **Navigation depth** | Simple (4 tabs) + Settings | Home, Search, Library plus Create | Several tabs | Home, Samples, Explore, Library |
| **Consistency of theme** | ⚠️ Alternating light/dark tabs by default; Settings theme modes available | ✅ Consistent dark | ✅ | ✅ |
| **Onboarding** | ✅ Splash → welcome → **taste quiz** (or soft Home banner for existing users) | ✅ Artist picker | ✅ Language and genre | ✅ Artist picker |
| **Now Playing richness** | ✅ Lyrics first-class (karaoke / offset / translation) | ✅ Canvas, credits, lyrics, DJ | ✅ | ✅ Audio/video, lyrics |
| **Empty and error states** | ✅ Retry views | ✅ | 🟡 | ✅ |
| **Search UX** | 🟡 Debounced results + All / Songs / Artists / Albums / **Lyrics** filters. No suggestions/history yet (**Phase 5**). | ✅ | ✅ | ✅ |
| **Ads / paywalls / upsells** | ✅ None | ❌ Free-tier ads | ❌ Ads | ❌ Ads or Premium |
| **Polish at scale** | 🟡 Phone layout tests; tablet dual-pane → **Phase 6** | ✅ | 🟡 | ✅ |
| **Performance care** | ✅ Repaint boundaries, cached tab layers | ✅ | 🟡 | ✅ |

**Verdict:** Melofy still has the **most original** UI of the four and is ad-free. Settings, taste onboarding, and lyrics filters closed several completeness gaps. Remaining gaps are suggestions, downloads, share, and tablet layouts.

---

## 8. Catalog and audio quality

| | Melofy | Spotify | Gaana | YT Music |
|---|---|---|---|---|
| **Catalog source** | Third-party commercial service, accessed without permission | Directly licensed | Directly licensed | Licensed + YouTube uploads |
| **Indian and regional depth** | ✅ Very strong | ✅ Good, improving | ✅ Strongest of the three on regional | ✅ Excellent |
| **Global and English depth** | 🟡 Good for mainstream, thinner for niche | ✅ Excellent | 🟡 | ✅ Excellent |
| **Rare content (remixes, bootlegs, live)** | ❌ | 🟡 | ❌ | ✅ |
| **Max quality** | User-preferred up to 320 kbps with lower-bitrate fallback | Up to 320 kbps + lossless (some plans) | Up to 320 kbps (paid) | 256 kbps AAC (Premium) |
| **Metadata richness** | 🟡 Title, artist, album, language, year, composer, play count | ✅ Credits, ISRC, audio features | 🟡 | ✅ |
| **Lyrics** | ✅ LRCLIB + ovh fallback + offline SQLite cache | ✅ Licensed | ✅ | ✅ |

---

## 9. Privacy

| | Melofy | Spotify | Gaana | YT Music |
|---|---|---|---|---|
| **Account required** | ❌ No | ✅ | ✅ (or guest) | ✅ (Google) |
| **Personal data collected** | None by Melofy itself (no analytics / ads SDKs) | Extensive | Extensive | Extensive |
| **Where taste data lives** | Device only (`melofy_taste.db`) | Servers | Servers | Servers |
| **Analytics / ad SDKs** | ❌ None | ✅ | ✅ | ✅ |
| **Location** | Opt-in, coarse → state name on-device | Varies | Varies | Varies |
| **What leaves the device** | Search text, song/artist ids, language cookie → catalog. Title + artist → LRCLIB / lyrics.ovh | Everything | Everything | Everything |

**Melofy is the most private of the four.** In-app Privacy Policy (v1.4.0) discloses catalog HTTPS traffic, LRCLIB/ovh lyrics fetches, SharedPreferences library storage, and SQLite lyrics/taste caches. Controls live in **Settings**, not inside the policy body.

---

## 10. Legal and business viability

| | Melofy | The others |
|---|---|---|
| **Content rights** | ❌ None. Streams a commercial service's catalog through its internal API. | ✅ Label and publisher licenses |
| **Store eligibility** | ❌ Likely rejected or removed. README forbids publishing. | ✅ |
| **Monetization** | ❌ Not possible with this source | ✅ |
| **Royalties to artists** | ❌ None | ✅ |
| **DMCA exposure** | ⚠️ “Does not host” is not a safe harbor for a client built around another service's access controls | n/a |

**Path to a legitimate product** (also [`DEVELOPMENT_PLAN.md`](DEVELOPMENT_PLAN.md) Phase 5):

- **Jamendo** (Creative Commons full tracks, free API key)
- **Audius** (artist-uploaded, full streams allowed)
- **Deezer or iTunes Search** (30-second previews only)
- A **licensed streaming SDK or partner deal**
- **Local files only** (already built) as a legitimate “music player” product

---

## 11. Issues tracker (relative to this repo)

| # | Finding | Status |
|---|---|---|
| 1 | README claimed a `cloud_media` package | ✅ Fixed — README describes Dio client |
| 2 | Privacy said SQLite for library while code used only prefs | ✅ Fixed — library = SharedPreferences; lyrics/taste = SQLite |
| 3 | “Zero Data Collection” overstated third-party traffic | ✅ Fixed — precise catalog / LRCLIB wording |
| 4 | README “Not tested on Android” | ✅ Fixed — Android channels / widget / lifecycle documented |
| 5 | Search bell icon stub (“No new notifications”) | 🟡 Still a stub — remove or implement |
| 6 | Dead `if (lyrics.isSynced) {}` block | 🟡 Verify / clean if still present |
| 7 | Lyrics search API with no UI | ✅ Fixed — Search → Lyrics filter (Phase 2) |
| 8 | Kotlin path `mobilions` vs package `bestminders` | 🟡 Cosmetic; still confusing |
| 9 | Playback stopped on swipe-away | ✅ Fixed — `stopWithTask=false` + lifecycle (Phase 1) |
| 10 | Device Audio shown on iOS without handlers | 🟡 Hide on iOS or implement (Phase 5) |
| 11 | Unbounded repository future cache | ✅ Fixed — LRU 100 / 15 min TTL (Phase 1) |
| 12 | `_320` rewrite with no fallback | ✅ Fixed — bitrate chain (Phase 1) |
| 13 | No Settings screen | ✅ Fixed — Settings + Privacy link (Phase 1) |
| 14 | Decorative waveform labeled as “waveform scrubber” | 🟡 Acceptable design; real FFT → Phase 4 |
| 15 | Unofficial / unlicensed catalog | ❌ Open — **Phase 5** legal fallback (store blocker) |

---

## 12. Scorecard (subjective, 1 to 10)

| Category | Melofy | Spotify | Gaana | YT Music | Notes |
|---|---|---|---|---|---|
| Catalog breadth | 4 | 9 | 6 | 10 | Still one unofficial upstream |
| Regional-language relevance | 8 | 7 | 9 | 8 | Explicit language profile |
| Recommendation quality | 6 | 10 | 6 | 9 | Up from ~5 after Phase 3 (quiz, mixes, SQLite, explainability); still single-device |
| Recommendation privacy and control | 10 | 4 | 4 | 3 | Why / less-like / blocks / reset |
| Feature depth | 5 | 10 | 7 | 9 | Settings + lyrics suite landed; EQ/sleep/downloads still missing |
| Reliability | 4 | 9 | 7 | 9 | Client fixes landed; single unofficial source remains |
| Flexibility (for developers) | 8 | 3 | 2 | 2 | Repository abstraction |
| Flexibility (for users) | 7 | 8 | 6 | 8 | Full Settings + theme/bitrate/taste controls |
| UI originality and polish | 9 | 8 | 5 | 6 | |
| UI completeness | 6 | 10 | 7 | 9 | Filters + onboarding; no tablet layouts yet |
| Offline | 4 | 9 | 8 | 9 | Lyrics SQLite + local files; no stream downloads |
| Legal viability | 1 | 10 | 10 | 10 | Unchanged until Phase 5 |

---

## 13. Roadmap (mapped to [`DEVELOPMENT_PLAN.md`](DEVELOPMENT_PLAN.md))

### Done — Phase 1 (Foundation & Settings)
1. ~~Correct README / privacy text~~
2. ~~Dedicated Settings screen~~
3. ~~Bitrate fallback + bounded cache + swipe-away playback keep-alive~~

### Done — Phase 2 (Deep lyrics)
4. ~~Search by lyrics, karaoke LRC, offset, translation, multi-provider + SQLite lyrics cache~~

### Done — Phase 3 (Next-gen recommender)
5. ~~SQLite TasteStore (50k soft cap), legacy migrate~~
6. ~~Taste onboarding quiz~~
7. ~~Dynamic Daily Mix / Language Focus / Deep Cuts~~
8. ~~Context-aware RankWeights + less-like-this / hide-artist + “Why this song?”~~

### Next — Phase 4 (Audio engine)
9. Sleep timer, equalizer, crossfade/gapless, playback speed, real visualizer.

### Next — Phase 5 (Search, discovery & legal catalog)
10. Search suggestions + recent history.
11. **Legal catalog fallback** (Jamendo / Audius) under `MusicRepository`.
12. Embedded local tags / iOS local audio polish.
13. Auto-skip / retry polish; optional opt-in crash reporting.

### Next — Phase 6 (Adaptive UI & backup)
14. Tablet / foldable dual-pane + nav rail.
15. Library export/import (JSON).
16. Theme consistency polish (“always dark” if desired).

### Still structural (needs backend / licenses)
17. Cross-user collaborative filtering.
18. On-device audio embeddings (optional TFLite).
19. Offline downloads of streamed catalog (needs a legal source).

---

## 14. Final verdict

| Question | Answer |
|---|---|
| Is Melofy better than Spotify, Gaana or YouTube Music? | **No**, not as a service. No licensed catalog, no backend, no cross-user data. |
| Is it comparable on UI? | **Yes, and arguably more distinctive.** |
| Is it comparable on recommendations? | **Partly — stronger after Phase 3.** Solid single-device re-ranker with quiz, mixes, and explainability. Still cannot match global collaborative / audio models. |
| Is it reliable? | **Better on-device (Phase 1), still fragile upstream.** One unofficial endpoint. |
| Is it flexible? | **Yes for developers**; **much better for users** after Settings (Phase 1). No sync yet. |
| What is it best described as? | A privacy-first, language-aware, design-led music player with a serious on-device recommender (v1.4.0). |
| What would make it a real product? | A **legal content source** (Phase 5), then downloads, backup/export, and Phase 4 audio polish. |
| Private / portfolio release of Phases 1–3? | **Yes**, as a learning build with the README warning. **Not** for public stores. |
