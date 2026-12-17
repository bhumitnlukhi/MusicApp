# Melofy v1.1.0 Release Notes

**Release Date:** November 2026  
**Version:** 1.1.0  
**Build Number:** 2  

---

## 🌟 What's New in v1.1.0

### 1. Upgraded Search & Popularity Ranking
- **Optimized Search Request Parameters:** Integrated `sort: 'popularity'` and `category: 'best'` request parameters across search endpoints (`searchTracks`, `searchArtists`, `searchAlbums`).
- **Smart Client-Side Relevance & Popularity Scoring (`_sortAndRankTracks`):** Search results are now intelligently sorted and ranked by exact title match, prefix match, play count popularity, and subtitle/artist relevance. This guarantees that searching for song titles, artists, or lyrics phrases surfaces the best and most popular results instantly.

### 2. Lyrics Search Integration
- **LRCLIB Lyrics Search API:** Added direct lyrics database search (`/search?q=...`) in `LyricsRepository`. Users can now search for songs and retrieve synchronized/plain lyrics using lyrics snippets or keywords.

### 3. Advanced Personalization & Optimization
- **Refined Recommendation & Ranking:** Improved recommendation ranker metrics for playlist discovery, localized language matching, and play history weighting.
- **Enhanced Caching & Performance:** Optimized repository response caching, query deduplication, and memory usage.

---

## 🛠️ Verification & Quality Assurance
- Passed all static analysis (`flutter analyze`) with **0 issues**.
- Verified app lifecycle stability, smooth animations, and audio streaming integration.
