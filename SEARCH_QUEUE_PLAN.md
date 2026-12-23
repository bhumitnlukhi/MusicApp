# Melofy — Search & Queue Master Plan

**Status:** Shipped in **v1.4.0+4** with remaining gaps listed in [`RELEASE_NOTES.md`](RELEASE_NOTES.md).  
**App version at analysis:** 1.3.0+3 · **Release:** 1.4.0+4  
**Date:** 23 December 2026  
**Scope:** Search quality, lyric-to-song resolution, and living recommendation queues.

This plan is the next workstream after the earlier development phases. Search and queue are the core listening loop: a listener types a title, an artist, or a lyric line, taps one song, and expects the rest of the session to feel like radio — similar, fresh, and personal — not a dump of the search page.

The catalog already returns songs. The gap is **selection, ranking, resolution, and queue stewardship** on the device.

---

## 1. Goal

After this work, Melofy should:

1. **Find the song the listener meant**, including when they only remember a lyric line.
2. **Play the original, popular, current recording** of that work — not a karaoke, lofi, cover, or slowed edit unless they asked for it.
3. **Build Up Next from similar songs**, never from the search result list.
4. **Keep rewriting the radio tail while the searched song is still playing**, using skips, completions, likes, and language — the way YouTube Music and Spotify keep a session alive.
5. **Stay inside catalog and lyrics API limits**: few requests, cached, with a strict fallback order when an endpoint is empty.

Personal Melofy advantages to keep and sharpen: language profile, on-device taste, explainability (“Why this song?”), and lyric-first search for Indian listeners.

---

## 2. What the app does today

### 2.1 Search

| Surface | Current behavior | File |
|---|---|---|
| Idle Search | Recent chips, Trending Now, Browse by Genre | `lib/ui/screens/search_screen.dart` |
| Typing | 400 ms debounce, then full results | same |
| Filters | All / Songs / Artists / Albums / Lyrics | same |
| Song search | `search.getResults` with `sort=popularity`, then a local title sort | `lib/data/cloud_media_repository.dart` |
| Artist / album | Separate catalog searches | same |
| Lyrics tab | LRCLIB `/search?q=` only; catalog is not asked | `lib/data/lyrics_repository.dart` |
| Suggestions | Not implemented. `autocomplete.get` is unused | — |
| History | Last 15 query strings | `lib/data/search_history_store.dart` |

Song tap from Search already calls `playFromSearch`: play **only the tapped song**, then fill Up Next from radio. Lyrics tap does the same after a catalog lookup.

Trending Now is different: tapping a trending row still plays the **whole trending list** as the queue.

### 2.2 Queue after a search tap

```
tap song
  → playTracks([seed])
  → radio(seed):
        stationTracks([seed])     webradio.createEntityStation + webradio.getSong
        similarTracks(seed)       reco.getreco
        artistStation(artist)     webradio.createArtistStation + webradio.getSong
        if pool < 14: text search fallback
  → Ranker (radio weights)
  → UpNext.pick (drop same work, weave artist / related / other)
  → addToQueue up to 12 songs
```

Autoplay later appends more radio when **2 or fewer** songs remain. If the queue ends, autoplay starts a new radio from the last song.

Queue UI: Now Playing, Next in Queue, drag, swipe-remove, Clear, Shuffle, Repeat. There is no split between songs the listener added and songs radio added.

### 2.3 What already works and should stay

- Search results are no longer used as Up Next.
- Same-work covers, lofi copies, and “Title - Artist” variants are dropped from radio.
- Listening history is kept out of Next.
- Mood guard: a bhajan does not follow a romantic or ordinary film song.
- Radio is seeded with the **current song only**, not the last six plays.
- Language fit, skip memory, blocks, “Less like this”, and “Why this song?” already exist.
- On-device ranker with context weights; radio leans on catalog relevance.

Those rules are the right foundation. The remaining failures are mostly **wrong seed**, **weak candidate pools**, and **a queue that is built once and then left alone**.

---

## 3. Issues that still show up in listening

### 3.1 Search ranking is title-only

`_sortAndRankTracks` prefers exact title, then prefix, then play count, then substring. It does not look at:

- artist match (“arijit kesariya”)
- language of the listener
- original vs remix / lofi / karaoke / cover / slowed
- year, when the query is “latest …”
- album presence (official soundtrack vs stray upload)

A popularity sort from the catalog plus a title sort can still put a loud remix above the film original.

Search also sends `p: 0`. Public notes on this catalog describe song search pages as **1-indexed**. Page 0 can return a weaker or emptier first page. That needs a live check in Phase 0 and a one-line fix if confirmed.

The language cookie is ignored by search. Mood queries need the language **in the query text** (“gujarati romantic songs”). Title queries should not have a language glued on, or “Kesariya” becomes a different search.

### 3.2 Lyric search finds words, then often plays the wrong recording

Current lyric play path:

1. Listener must open the **Lyrics** pill. The All tab never shows lyric matches.
2. LRCLIB returns up to 20 hits in LRCLIB order. No re-rank by language, duration, or how well the snippet matches.
3. On tap, catalog search is `"${hit.title} ${hit.artist}"` with `limit: 8`.
4. The first track whose title contains the hit title **and** whose artist contains the first artist name wins.
5. If nothing matches, **`tracks.first`** is played.

That last fallback is the main lyric bug. Catalog search for a lyric-derived title often returns karaoke, cover, lofi, or a different film version first. The listener asked for a line they remember; they should hear the **popular original**.

LRCLIB also has no play count. Popularity and “original” live only in the catalog. Resolution must be a **two-index join**: lyrics index → canonical catalog recording.

Regional and Hindi film songs are uneven in LRCLIB. A miss should fall through to catalog search of the same text, then a lyric-aware empty state — not a silent wrong song.

### 3.3 Radio candidates are thinner than the code assumes

| Endpoint | Role today | Practical limit |
|---|---|---|
| `webradio.createEntityStation` + `webradio.getSong` | Primary similar pool | Needs `ctx=android`. Two round trips. Station is tied to the seed ids used at create time. |
| `reco.getreco` | “More like this” | Often empty or null after catalog backend changes in 2026. Must be optional, never required. |
| `webradio.createArtistStation` | Same-singer fill | Can flood one discography if Up Next caps fail. |
| `search.getResults` | Last fallback | Keyword match, not taste. Pulls covers of the seed if the query is the title. |
| `autocomplete.get` | Unused | Cheap typed suggestions: songs, artists, albums, topQuery. |
| `song.getDetails` | Stream refresh | Fine for ids we already trust. |
| LRCLIB `/search` | Lyric find | No popularity, mixed languages, covers, karaoke. |
| Catalog `lyrics.get` | Unused | Same unofficial catalog; useful as a **second lyric source** after LRCLIB, with the same ToS caveat as the rest of the catalog. |

When station + similar + artist return junk or too few songs, the engine falls back to search. That is how a “searched queue” feeling comes back: Next starts looking like more copies of the query.

### 3.4 The queue is built once, then only topped up at the end

- Radio fill starts **after** playback starts, which is good, but the first fill is a single snapshot.
- Autoplay waits until 2 songs remain. By then the listener may already have skipped three radio songs that missed.
- Skip, complete, like, and “less like this” update taste, but they do **not** rewrite the remaining radio tail.
- User **Play next** / **Add to queue** share one list with radio. A later radio refill can bury a song the listener placed, or Clear can wipe both.
- Queue does not say *why* a song is next, or that it came from radio vs the listener.
- `_continueIfQueueEnded` calls `playTracks(fresh)`, which **replaces** the queue. That is correct only when nothing is left; it must never run while user-queued songs remain.

### 3.5 Request cost

A single search tap can trigger: 3 search calls (All tab) + station create + station songs + reco + artist station create + artist songs, and up to 10 fallback searches. Typing has no cheap autocomplete, so every pause is a full search. Lyric play adds LRCLIB + another catalog search.

The unofficial catalog can throttle or change shape. The plan treats **request budget** as a first-class constraint.

---

## 4. What to take from YouTube Music and Spotify

These are product patterns, adapted to Melofy’s APIs. Melofy will not copy their catalogs or models.

### 4.1 YouTube Music

| Pattern | Why it matters here |
|---|---|
| Tap from search plays **that song only** | Already adopted. Keep it. |
| Autoplay builds radio **after** the seed, as its own tail | Queue UI should show a radio section, not one flat list. |
| Play next / Add to queue sit **before** radio | Listener intent wins over the algorithm. |
| Radio increases **artist diversity** | Up Next already weaves; keep caps, add a discovery slot. |
| Skips reshape what comes next | Living queue: rewrite the unplayed radio tail. |
| Autoplay can lean Familiar / Balanced / Discover | Fits Melofy’s personalization settings. |
| Search suggestions while typing | `autocomplete.get` is the catalog’s version of this. |

YouTube Music also learned that starting a full radio *instead of* the searched song annoyed people. Melofy already plays the seed first. Keep that.

### 4.2 Spotify

| Pattern | Why it matters here |
|---|---|
| Lyric search from **3+ words**, with a **Lyrics match** tag on the main results | Do not hide lyrics behind a pill only. |
| Song Radio ~50 tracks, Autoplay continues after a list ends | Melofy can grow a 12-song window, then refill. |
| Hide / not interested on radio songs | Already in track menus; wire them to rewrite Up Next immediately. |
| Smart Shuffle injects a few recommendations into a user list | Later: playlist play can mix 1 radio song per 3 user songs. Out of the first search/queue ship, noted for Phase 5. |
| Top result is obvious | Search needs a Top Result card: song, artist, or album. |

### 4.3 Melofy-only ideas

- **Lyric Canonicalizer:** lyric line → work → original popular recording in the listener’s language.
- **Original badge** on search rows when the ranker is confident this is the canonical cut.
- **Language-true radio:** seed language stays primary; other profile languages may enter only as light spice.
- **Session anchor:** the searched song stays the mood anchor for the first radio window; after two completed radio songs, the *current* song becomes co-seed so the session can drift without jumping genre.
- **Why this is next** on queue rows, reusing the existing explainability sheet.
- **Request-thrifty radio:** reuse a station id and ask for the next page instead of creating a new station on every refill.

---

## 5. Target experience

### 5.1 Search

1. Focus Search → recents + trending + a “Continue radio” chip if a session is paused.
2. Type 1–2 characters → local recents and last results only (no network).
3. Type 3+ characters → `autocomplete.get` suggestions (song / artist / album / query).
4. Pause or submit → full results.
5. **All** tab shows: Top Result, Songs, Artists, Albums, and **Lyrics matches** when the query looks like a lyric (3+ words, or no strong title hit).
6. Each song row can show **Original** when it is the canonical recording.
7. Tap song → play seed, open Now Playing optionally, fill radio in the background.
8. Tap lyric hit → resolve to canonical catalog track, play that track, same radio path, then open lyrics.

### 5.2 Queue after search

```
NOW PLAYING          Kesariya · Arijit Singh          [from Search]

YOUR QUEUE           (only if the listener added songs)
  Play next / added

RADIO FROM KESARIYA  autoplay [on]
  similar songs, diversified, history excluded
  each row: Why this is next
```

While Kesariya is still playing:

- Radio is fetched immediately.
- At ~40% of the seed, if the listener has not skipped, keep the tail.
- If the listener skips the first radio song in under 30s, drop that artist neighborhood from the unplayed tail and refill.
- If they like or finish a radio song, bias the next refill toward that neighborhood, still capped per artist.
- User-queued songs never move because radio refreshed.

### 5.3 Lyric example

Query: `tum hi ho bandhu`

Expected:

- Lyrics matches include the Arijit Singh / film original, with the matching line highlighted.
- Resolver searches catalog for that work, scores candidates, picks the high-play-count original with duration close to the lyric hit.
- Karaoke / lofi / “female version” / “slowed reverb” stay below, or appear only under “Other versions”.
- Up Next is similar romantic Hindi songs, not 12 versions of Tum Hi Ho, and not the rest of the lyric search list.

---

## 6. Algorithms

All of these run **on device**. The catalog supplies candidates. Melofy decides order.

### 6.1 Query Understanding (`QueryIntent`)

Classify the trimmed query before ranking.

| Intent | Signals | Search plan |
|---|---|---|
| `empty` | blank | Idle browse |
| `artist` | matches a known / autocomplete artist; 1–3 tokens; no lyric shape | Artist results first; top songs of that artist |
| `title` | short; title-like; autocomplete song hit | Song search; artist optional |
| `titleArtist` | two clusters (“kesariya arijit”) | Song search; boost artist match |
| `lyric` | ≥ 3 words, or 2+ words and weak title hits; common lyric particles (`hai`, `ho`, `na`, `dil`) | LRCLIB + catalog; show Lyrics match |
| `mood` | romantic, sad, party, lofi, bhajan, workout, latest, new | Language + mood query rewrite |
| `latest` | latest / new / 2024 / 2025 / 2026 | Freshness weight up; still prefer official recordings |

Lyric detection on the **All** tab is the Spotify rule: three or more words, or a failed title search with two or more words.

Mood rewrite (search ignores the `L` cookie):

```
"sad songs" + languages [gujarati, hindi]
  → search "sad gujarati songs"
  → search "sad hindi songs"
  → merge, language-rank, de-dupe works
```

Do **not** rewrite a title query with a language word.

### 6.2 Canonical Recording Ranker (`CanonicalRanker`)

Used for song search results **and** for lyric resolution.

For each catalog track, score 0..1:

```
score =
    0.28 * titleMatch
  + 0.18 * artistMatch
  + 0.16 * popularity          // log(1 + playCount), normalized in the result set
  + 0.12 * originality         // 1.0 original; 0.15 if edition word and query did not ask for it
  + 0.10 * languageFit
  + 0.08 * durationFit         // full song ~ 2–8 min; punish 30–60s clips
  + 0.05 * albumPresence       // has album id / year
  + 0.03 * freshness           // only strong when intent is latest
```

**Originality penalties** (unless the query contains the same word):

`remix, lofi, slowed, reverb, karaoke, instrumental, cover, 8d, female version, male version, unplugged, reprise, tribute`

**Title match:** exact > prefix > token Jaccard on `workTokens` (already in `similarity.dart`) > substring.

**Work collapse:** group results by `sameWork`. Show the canonical recording as the row. Other versions go in a secondary “Other versions” expander, not as separate top hits. This is how search stops looking like a cover dump.

**Tie break:** higher play count, then newer year, then catalog order.

### 6.3 Lyric Canonicalizer (`LyricResolver`)

Input: lyric query, optional `LyricSearchHit`.  
Output: one playable `Track`, plus runner-up versions.

```
1. Normalize query (lowercase, strip punctuation, collapse spaces).
2. Fetch lyric hits:
     a. LRCLIB /search?q=
     b. if < 3 usable hits: catalog lyrics search if Phase 2 enables it
     c. if still empty: treat query as catalog text search (fallback)
3. Rank lyric hits:
     snippet overlap with query
     + synced bonus
     + language guess from script (Devanagari / Gujarati / Latin)
     + duration present
     − karaoke / instrumental / “originally performed by”
4. For the top 3 lyric hits, in parallel (budget: 3 catalog searches):
     queries = [
       "{title} {primaryArtist}",
       "{title}",
       "{title} original"
     ]
5. Union catalog tracks. Score with CanonicalRanker, plus:
     + duration within 8 seconds of lyric hit duration
     + artist token overlap with lyric artist
     + title workKey match
6. Pick the best track with originality >= 0.6.
   If none, pick the best playable track and mark confidence low.
7. Never fall back to tracks.first without scoring.
8. If confidence is low, still play the best scored track, and keep
   “Other versions” available on the result row.
```

**Latest + original together:** among recordings of the same work, prefer the official soundtrack / highest play count. If two official cuts exist (2013 original and a 2024 remaster) and play counts are close, prefer the one whose year is newer **only when** the query asked for latest. Otherwise prefer the widely played original. Popularity is the default; “latest” is an intent, not a global rule.

**Script / language:** a Gujarati lyric line should not resolve to a Hindi cover if a Gujarati catalog match exists. Use listener languages as a soft prior, lyric script as a hard hint.

### 6.4 Search Result Merger (`SearchAssembler`)

For the All tab, one screen of results from a small request set:

```
parallel:
  autocomplete or search songs (n=20)
  search artists (n=6)
  search albums (n=6)
  if lyric intent: LyricResolver.preview (hits only, no play yet)

then:
  CanonicalRanker on songs
  collapse sameWork
  Top Result = best of {top song, top artist, top album} by intent
  Lyrics matches = top 3 resolved previews (title/artist + snippet)
```

Debounce: 180 ms for autocomplete, 400 ms for full search. Cancel in-flight work when the query changes (`generation` token, same idea as `PlayerController`).

Cache: keep the existing 15-minute LRU; key by `intent + query + languages + limit`.

### 6.5 Candidate Generation for radio (`RadioPool`)

Seed = the song that is playing (search seed at the start of the session).

**Call order (stop when the pool has ≥ 24 unique works):**

1. **Station** for `[seed.id]` + seed language. Primary.  
2. **Station next page** if the first page was strong (`webradio.getSong` with the same `stationid`).  
3. **Artist station** for the seed’s primary artist, same language, limit 8.  
4. **`reco.getreco`** only if the first two steps returned < 12 songs. Treat empty as normal.  
5. **Sibling / mood search** only if the pool is still < 14:  
   - seed artist  
   - `siblingQueries(seed)`  
   - `"{language} {kind} songs"` when kind is known  
   Never search the raw seed title alone — that returns covers.  
6. **Local co-occurrence** neighbors of the seed, if those tracks are already in `knownTracks`.

Drop before ranking:

- seed id, same work, near-duplicate title  
- recent history and same-work of history  
- blocked tracks / artists  
- early skips in the last 14 days  
- `songKindsConflict` with the seed  
- language outside seed language + listener languages, unless the pool would otherwise be empty  

**Multi-seed station (later refill):** `createEntityStation` accepts up to 5 ids. After the session has moved, seed with `[current.id, anchor.id]` so radio follows now without forgetting the searched mood.

### 6.6 Radio Ranker (keep, then tighten)

Keep the existing  radio weights: relevance high, language high, discovery low. Add:

| Signal | Use in radio |
|---|---|
| Originality | Penalize remix/lofi of *other* songs too, unless the seed itself is lofi |
| Freshness | Mild; stronger on weekends (already) |
| Session skip | If the listener skipped artist A in this radio, multiply A by 0.25 for the rest of the session |
| Completion | If they finished the last radio song, small boost to same artist / same kind |
| Anchor similarity | `ContentSimilarity.between(candidate, searchAnchor)` so the session does not wander in the first window |

Then `UpNext.pick` stays the weaver: seed artist cap 3, other artists cap 2, related titles before unrelated, history out.

Add one **discovery slot** in every 8: a high-relevance song whose artist is not in long-term taste. Familiar / Balanced / Discover in Settings changes how many such slots appear (1 / 2 / 3 per 8).

### 6.7 Living Queue (`QueueSession`)

This is the main new algorithm. The queue is a session object, not a one-shot list.

**Lanes**

| Lane | Who writes | Radio may edit? |
|---|---|---|
| `nowPlaying` | player | no |
| `userQueue` | Play next, Add to queue, drag | no |
| `radioTail` | RadioPool + UpNext | yes, unplayed items only |

Play order = `nowPlaying + userQueue + radioTail`.

**When to build / rebuild radio**

| Moment | Action |
|---|---|
| Search / lyric tap | Play seed. Start `RadioPool` immediately. Fill `radioTail` to 12. |
| Seed reaches 40% and no skip | Optional prefetch of the next station page into a reserve pool. Do not reshuffle songs already shown. |
| Listener skips a radio song &lt; 30s | Record skip. Remove remaining radio songs of that artist beyond the cap. Fill back to 12 from reserve, then network. |
| Listener finishes a radio song | Keep tail. If tail ≤ 4, refill. |
| Like / save on current | Soft boost; do not instantly rewrite the next 3 songs (avoid jank). Apply on next refill. |
| Less like this / Not interested / Hide artist | Remove matching songs from `radioTail` now. Refill. |
| Listener adds Play next | Insert into `userQueue`. Radio stays behind. |
| Autoplay off | Do not fill `radioTail`. User queue still works. |
| Repeat one / repeat all | No radio refill. |
| Queue empty and autoplay on | New session from the last song; that song becomes the new anchor. |

**Anchor vs drift**

```
anchor     = song tapped from search / lyrics
current    = song playing now
radioSeed  = current, plus anchor while completedRadioCount < 2
```

The first window must feel like “more like the song I searched.” After the listener accepts two radio songs, the session may follow the current song.

**Station reuse**

Keep `stationId` on the session. Refill with `webradio.getSong` (`next=1`) before creating a new station. Create a new station only when the seed set changes (drift) or the station returns empty.

**Do not replace the player queue wholesale** during a refill. Append and remove only radio-lane items, the same way `addToQueue` / `removeAt` already talk to `just_audio`.

### 6.8 Request Budget

| User action | Max catalog / lyrics calls | Notes |
|---|---|---|
| Type (autocomplete) | 1 | `autocomplete.get` |
| Submit / pause search | 3 catalog + 1 LRCLIB if lyric intent | Artists/albums skipped on Songs-only pill |
| Lyric tap resolve | 3 catalog searches | Top 3 lyric hits, cached |
| Start radio | 2–4 | station create + getSong; artist station if needed; reco only if thin |
| Radio refill | 1–2 | reuse station; new station only on drift |
| Prefetch at 40% | 1 | next station page |

Hard rules:

- In-flight de-dupe (already in `_cached`).
- 7 s timeout on recommendation calls (already in the engine).
- If the catalog fails, keep playing the seed; show “Radio unavailable” on the queue, retry once.
- Never fire fallback text search in parallel with a healthy station.

### 6.9 Evaluation (on device, no analytics upload)

Extend the existing `evaluate()` report with search/queue cases the developer can run locally:

| Metric | Target |
|---|---|
| Lyric resolve hit | Top resolved track is the intended original on a fixed 30-query fixture list |
| Cover rate in Top 5 search | &lt; 10% remix/lofi/karaoke unless the query asked |
| Same-work rate in first 12 radio songs | 0 |
| History replay in radio | 0 |
| Kind conflict in radio | 0 |
| User-queue preserved after radio refill | 100% |
| Time from tap to seed audio | unchanged (radio must not block play) |
| Time from tap to first radio song in queue | &lt; 2.5 s on a normal network |
| Catalog calls per search-play session | ≤ 8 until the first refill |

Fixture queries should include Hindi, Gujarati, and English; title-only; artist+title; lyric lines; “latest hindi songs”; and a query whose catalog page is mostly covers.

---

## 7. Queue and search UX (personal, not generic)

Keep Melofy’s editorial look. Add only what helps the listening loop.

**Search**

- Top Result card with artwork, type label (Song / Artist / Album), and Play.
- Lyrics match rows on All, with the existing snippet highlight.
- Original pill on canonical song rows.
- Other versions expander.
- Autocomplete list under the field: recent, then catalog suggestions.
- Empty lyric state: “No lyric match. Try the song title, or a longer line from the chorus.”

**Queue**

- Section headers: Now Playing · Your Queue · Radio from {seed title}.
- Autoplay switch on the radio header (same flag as Settings).
- Radio rows: small “Radio” mark; tap opens Why this song?
- Skip on a radio row can offer “Less like this” as a snack action.
- If radio is still loading: seed plays, queue shows a short “Building radio…” row, not a blank list.

**Now Playing**

- After a search play, subtitle under the title: “Radio from this song” when the tail is radio.

No new account, no upload of queries. Search text still goes to the catalog and LRCLIB, as today.

---

## 8. Architecture

Stay inside the current layers. UI still talks only to repositories and controllers.

```
SearchScreen
  QueryIntent
  SearchAssembler → MusicRepository + LyricsRepository
  CanonicalRanker
  LyricResolver
  playFromSearch(seed)

RecommendationController
  QueueSession (lanes, anchor, stationId, skip memory)
  RadioPool → RecommendationEngine.recommend(radio: true)
  UpNext.pick
  Living refill hooks from PlayerController events

PlayerController
  queue remains the play-order mirror
  new helpers: replaceRadioTail, insertUserQueue
```

New files (suggested):

| File | Role |
|---|---|
| `lib/search/query_intent.dart` | Intent classification |
| `lib/search/canonical_ranker.dart` | Original / popular / latest scoring |
| `lib/search/lyric_resolver.dart` | Lyric hit → catalog track |
| `lib/search/search_assembler.dart` | All-tab merge, de-dupe, top result |
| `lib/recommendation/queue_session.dart` | Lanes, anchor, living refill |
| `lib/recommendation/radio_pool.dart` | Ordered candidate fetch + budget |

`MusicRepository` additions:

- `searchSuggest(String query)` → songs, artists, albums, top queries  
- `searchTracks` gains optional `page` (default 1 after the page-index check)  
- `stationTracks` should return the station id to the engine, or a small `RadioStation` object, so refills can reuse it  

Do not leak raw catalog JSON into UI.

---

## 9. Phase-wise plan

Work in this order. Each phase should be listenable on a device before the next starts. Search seed quality comes first: a wrong lyric resolution poisons every radio that follows.

### Phase 0 — Measure and lock the contract

**Goal:** Know what the live catalog actually returns before changing rankers.

- Log (debug only) search page index `p=0` vs `p=1`, autocomplete shape, `reco.getreco` empty rate, station song counts.
- Build a local fixture of 30 queries (titles, lyrics, moods, cover-heavy works).
- Record today’s Top 1 / lyric resolve / first 8 Up Next for those queries.
- Confirm `search.getResults` field names still include `play_count`, `language`, `year`, `duration`.

**Done when:** a short baseline note exists (can live at the bottom of this file) and the page-index question is answered.

**Files:** debug-only probes; no UI change required.

---

### Phase 1 — Canonical search ranking

**Goal:** Song search surfaces the original popular recording.

- Add `CanonicalRanker` and same-work collapse.
- Penalize edition words unless the query asked.
- Boost artist match and listener language.
- Honor `latest` intent with freshness, without burying the original on ordinary queries.
- Fix search page index if Phase 0 confirms it.
- Songs pill and All tab both use the new ranker.
- Unit tests with fake tracks: original vs lofi vs karaoke; artist+title query; language preference.

**Done when:** cover-heavy queries show one canonical row first; fixture Top 1 improves against the Phase 0 baseline.

**Files:** `cloud_media_repository.dart` (keep network mapping; move ranking out of the repository if it grows), `search_screen.dart`, new `lib/search/*`, tests.

---

### Phase 2 — Lyric Canonicalizer

**Goal:** A lyric search plays the proper popular original.

- Detect lyric intent on the All tab (3+ words).
- Re-rank LRCLIB hits; do not trust LRCLIB order.
- Resolve through scored catalog search; **remove `tracks.first` fallback**.
- Duration + artist + workKey + play count + originality.
- Other versions on the lyric row.
- If LRCLIB misses, catalog text search of the same line, then CanonicalRanker.
- Optional: catalog `lyrics.get` / lyric search only as a second source, behind the repository, if Phase 0 shows it is usable.
- Keep opening the lyrics screen after play.

**Done when:** fixture lyric lines resolve to the intended original, including at least one Hindi film song and one regional song if the catalog has them.

**Files:** `lyrics_repository.dart`, `search_screen.dart`, `lyric_resolver.dart`, `lyrics_parser_test.dart` plus new resolver tests.

---

### Phase 3 — Radio pool quality

**Goal:** Up Next is similar music, even when `reco.getreco` is empty.

- RadioPool call order and early stop.
- Treat empty reco as normal.
- Never fallback-search the seed title.
- Reuse station id; add next-page fetch.
- Originality filter on radio candidates.
- Discovery slot + Familiar / Balanced / Discover setting (default Balanced).
- Prefetch radio as soon as the seed starts; do not wait for Now Playing animation.

**Done when:** with reco stubbed empty, a Kesariya seed still fills 8+ unique similar songs; a Hanuman Chalisa seed still fills related bhajans, not covers.

**Files:** `engine.dart`, `controller.dart`, `music_repository.dart`, `cloud_media_repository.dart`, `up_next.dart`, recommendation tests.

---

### Phase 4 — Living queue while the seed plays

**Goal:** The queue updates during listening, without touching songs the listener placed.

- `QueueSession` lanes.
- Player helpers to replace only the radio tail.
- Refill rules in §6.7 (40% prefetch, skip rewrite, explicit feedback rewrite, tail ≤ 4).
- Anchor + drift after two completed radio songs.
- Queue UI sections, autoplay switch, Why this is next.
- Clear: clear user queue and radio, or radio only — pick one behavior and label it. Recommended: Clear removes both upcoming lanes; a second control “Stop radio” clears only the tail.
- Autoplay off: seed plays, no tail.

**Done when:** skip the first radio song early → that artist does not dominate the rewritten tail; a Play-next song stays immediately after the seed across a refill.

**Files:** `player_controller.dart`, `queue_screen.dart`, `controller.dart`, `queue_session.dart`, queue tests.

---

### Phase 5 — Search UX speed and intent

**Goal:** Search feels instant and understands the query.

- `autocomplete.get` suggestions.
- QueryIntent rewrites for mood + language.
- Top Result card.
- Typing does not fire full 3-way search on every pause if autocomplete is enough; submit still loads full results.
- Search history stores intent + resolved track id when a play happens, so a recent chip can replay the same song.
- Trending Now tap: play that song as seed + radio, matching song-search behavior. “Play all” can stay as a separate action.

**Done when:** 3-character type shows suggestions without a full search; mood queries stay in the listener’s languages; trending tap no longer dumps the whole trending list unless Play all is used.

**Files:** `search_screen.dart`, `search_history_store.dart`, repository suggest API.

---

### Phase 6 — Session polish and measurement

**Goal:** The loop stays good after the first ship.

- Local fixture runner for the metrics in §6.9.
- Radio unavailable / retry UI.
- Snack: “Less like this” after an early radio skip.
- Optional later: Smart-Shuffle-style injection when playing a user playlist (1 radio song per 3 playlist songs). Separate from search radio.
- README + this plan updated with what shipped.

**Done when:** fixture metrics meet the targets in §6.9, or misses are listed with causes (catalog gap vs ranker bug).

---

## 10. Suggested implementation order inside each phase

Always:

1. Pure functions + unit tests (intent, ranker, resolver, Up Next, queue lanes).  
2. Repository / engine wiring.  
3. Controller session rules.  
4. UI last.

Radio must never delay the first audio of the seed. Play first, fill second — already true; keep it.

---

## 11. File map

| Area | Touch |
|---|---|
| Search UI | `lib/ui/screens/search_screen.dart` |
| Queue UI | `lib/ui/screens/queue_screen.dart` |
| Track menus | `lib/ui/widgets/track_tile.dart` (feedback should notify QueueSession) |
| Catalog | `lib/data/cloud_media_repository.dart`, `music_repository.dart`, `models.dart` |
| Lyrics | `lib/data/lyrics_repository.dart` |
| Rank / radio | `lib/recommendation/engine.dart`, `ranker.dart`, `up_next.dart`, `controller.dart`, `similarity.dart` |
| Player | `lib/state/player_controller.dart` |
| Settings | Familiar / Balanced / Discover; autoplay already exists |
| Tests | `test/recommendation_test.dart`, new `test/search_ranker_test.dart`, `test/lyric_resolver_test.dart`, `test/queue_session_test.dart` |

Fallback repository: `searchSuggest` and station reuse need pass-through; search ranking belongs **above** fallback so Jamendo-style sources can reuse CanonicalRanker later.

---

## 12. Risks and constraints

| Risk | Handling |
|---|---|
| Unofficial catalog changes or blocks | Budget, cache, station-first, empty-reco path, seed still plays |
| LRCLIB gaps on regional songs | Catalog text fallback + honest empty state |
| Wrong original because play counts are missing | Fall back to album presence, year, and non-edition title |
| Living refill fights `just_audio` index | Only edit the radio tail; keep `_generation` / accepted index rules |
| Over-fitting mood from title words | Kind detection stays conservative; unknown kind can follow anything except bhajan rules already in code |
| Too many catalog calls while typing | Autocomplete only; full search on pause/submit |
| Legal / ToS | Same as the rest of the app: learning project, unofficial catalog, do not publish or monetize. This plan does not change that. |

---

## 13. Out of scope for this workstream

- Replacing the catalog with a licensed source (still the long-term product path).
- Cross-user collaborative filtering.
- Audio embeddings / BPM.
- Voice search, hum-to-search.
- Offline download of streamed songs.
- Phase 4 audio DSP (EQ, sleep, visualizer) except where queue refill must not break playback.

---

## 14. Success picture

A listener types a half-remembered line. Melofy shows the lyric match, plays the popular original, and while that song is still in the first chorus the queue already holds similar songs — same language, same kind, mixed artists, nothing they just heard, nothing that is another copy of the seed. If they skip a miss, the rest of the tail quietly changes. If they had placed a song with Play next, that song still plays next.

That is the bar for this work.

---

## 15. Phase 0 baseline (Recorded 23 Dec 2026)

| Query | Type | Today Top 1 | Today lyric resolve | Today Up Next notes |
|---|---|---|---|---|
| Kesariya | title | Kesariya - Pritam, Arijit Singh | N/A | 4 songs (O Maahi) |
| Tum Hi Ho | title | Tum Hi Ho - Mithoon, Arijit Singh | N/A | 4 songs (Apna Bana Le) |
| Pasoori | title | Pasoori - Angel *(Cover hit)* | N/A | 4 songs (Soch Na Sake) |
| Shape of You | title | Shape of You - Ed Sheeran | N/A | 4 songs (Cheap Thrills) |
| Chaleya | title | Chaleya - Anirudh, Arijit Singh | N/A | 4 songs (Mast Magan) |
| Apna Bana Le | title | Apna Bana Le - Sachin-Jigar, Arijit Singh | N/A | 4 songs (Tum Hi Ho) |
| Tere Vaaste | title | Tere Vaaste - Songsiso *(Stray upload)* | N/A | Empty station |
| Deva Deva | title | Deva Deva - Pritam, Arijit Singh | N/A | 4 songs (Lutt Putt Gaya) |
| Heeriye | title | Heeriye - Arijit Singh, Jasleen Royal | N/A | 4 songs (Sun Le Zara) |
| Satranga | title | Satranga - Arijit Singh | N/A | 4 songs (Hua Main) |
| tum hi ho bandhu | lyric | Tum Hi Ho Bandhu - Pritam, Neeraj Shridhar | Tum Hi Ho Bandhu - Pritam | 4 songs (Lat Lag Gayee) |
| dil ko karaar aaya | lyric | Dil Ko Karaar Aaya - JalRaj *(Cover)* | Dil Ko Karaar Aaya (From "Sukoon") | 4 songs (Na Tum Jano Na Hum) |
| tere bin ab na lenge ek bhi dam | lyric | Tujhe Kitna Chahne Lage - Arijit Singh | No LRCLIB hit | 4 songs (Tera Ban Jaunga) |
| rang sarfeera sarfeera ho gaya | lyric | Ho Gaya Hai Tujhko To Pyar Sajna | No LRCLIB hit | 4 songs (Aankhein Khuli) |
| tu hai toh mujhe phir aur kya chahiye | lyric | Phir Aur Kya Chahiye - Arijit Singh | No LRCLIB hit | 4 songs (Kudmayi) |
| raatan lambiyan lambiyan re | lyric | Raataan Lambiyan (Remix) *(Remix hit)* | No LRCLIB hit | 4 songs (Shayad Remix) |
| jeena jeena re uda gulaal | lyric | Jeena Hai To Hans Ke Jiyo | No LRCLIB hit | 4 songs (Zindagi Ka Naam Dosti) |
| tere vaaste falak se main chaand launga | lyric | Tere Vaaste (From "Zara Hatke Zara Bachke") | No LRCLIB hit | 4 songs (Sajni) |
| lehra do lehra do | lyric | Lehra Do Film Version - Arijit Singh | Lehra Do - Pritam, Arijit Singh | 4 songs (Lehra Do Extended) |
| main nikla gaddi leke | lyric | Main Nikla Gaddi Leke - Udit Narayan | Main Nikla Gaddi Leke - Udit Narayan | 4 songs (Sandese Aate Hai) |
| sad hindi songs | mood | Sadi Gali *(Fast dance track)* | N/A | 4 songs (London Thumakda) |
| romantic gujarati songs | mood | Sita Ne Ram - Gaman Santhal | N/A | 4 songs (Hapado) |
| party songs | mood | Party All Night - Yo Yo Honey Singh | N/A | 4 songs (High Heels Te Nachche) |
| lofi hindi | mood | Bajrang Baan-Lofi - Rasraj Ji Maharaj | N/A | 4 songs (Hanuman Chalisa) |
| bhajan krishna | mood | Lagan Tumse Laga Baithe | N/A | 4 songs (Om Namah Shivay) |
| Kal Ho Naa Ho | cover_heavy | Kal Ho Naa Ho - Sonu Nigam | N/A | 4 songs (Main Hoon Na) |
| Lag Ja Gale | cover_heavy | Lag Ja Gale - Sanam *(Cover hit)* | N/A | 4 songs (Tujhse Naraz Nahi Zindagi) |
| Pehla Nasha | cover_heavy | Pehla Nasha - Udit Narayan | N/A | 4 songs (Jaadu Teri Nazar) |
| Kun Faya Kun | cover_heavy | Kun Faya Kun - A.R. Rahman | N/A | 4 songs (Bhar Do Jholi Meri) |
| Kabira | cover_heavy | Kabira - Pritam, Tochi Raina | N/A | 4 songs (Ishq Wala Love) |

### Page index check (`p=0` vs `p=1`)
* **Finding**: `p=1` returns canonical main film recordings (e.g. `KGfDrbWe` for *Kesariya* with 215M+ play count), whereas `p=0` returns alternative/stray/remix uploads first (e.g. `rjkrTnma`).
* **Action**: Update search endpoints to use `p=1` as the default 1-indexed first page.

### `reco.getreco` empty rate & Station pool reliability
* **Finding**: `reco.getreco` empty rate was 0% across mainstream seeds (returns 16 items per seed).
* **Finding**: Station creation (`webradio.createEntityStation`) returns 20 tracks for canonical seeds, but returns **0 tracks** for stray cover cuts (e.g. `Pasoori (Originally Performed by Shae Gill & Ali Sethi)`).

### `autocomplete.get` endpoint verification
* **Finding**: `autocomplete.get` endpoint returns structured response: `[albums, songs, playlists, artists, topquery, shows, episodes]`. Ready for Phase 5 integration.

