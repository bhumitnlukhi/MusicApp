# Melofy — Website & Play Store Setup Guide (`bestminders.github.io/melofy/`)

**App:** Melofy (`version 1.3.0+3`)  
**Package ID:** `com.bestminders.melofy`  
**Website Base URL:** `https://bestminders.github.io/melofy/`  
**Privacy Policy URL:** `https://bestminders.github.io/melofy/privacy`  
**Contact Email:** `bestminders@gmail.com`

---

## 1. Current Privacy Page Audit (`docs/privacy-policy.html`)

Your existing `docs/privacy-policy.html` is **already up to date** with `version-1.3.0` and accurately matches `AndroidManifest.xml`:
- **Permissions disclosed:** `INTERNET`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK`, `POST_NOTIFICATIONS`, `ACCESS_COARSE_LOCATION` (optional "Use my region"), `READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE`.
- **Personalization & Lyrics:** Discloses language-based home/autoplay requests and `LRCLIB` synced lyrics.
- **Zero tracking / zero accounts / on-device storage:** Properly stated.
- **Contact:** `bestminders@gmail.com` only.

### What needs to change for `https://bestminders.github.io/melofy/privacy`
Currently in this repo, `docs/index.html` is a copy of `docs/privacy-policy.html`.  
When hosting the full site at `https://bestminders.github.io/melofy/`:
1. **Home page** goes at `index.html` (`https://bestminders.github.io/melofy/`).
2. **Privacy Policy** goes at `privacy/index.html` (and optionally `privacy.html`), so `https://bestminders.github.io/melofy/privacy` resolves cleanly without `.html`.
3. Copy `docs/app_logo.png` into `privacy/app_logo.png` (or update `<link rel="icon" href="../app_logo.png">` and `<img src="../app_logo.png">`).
4. Add SEO `<head>` tags to `privacy/index.html`:

```html
<title>Melofy Privacy Policy – Data & Permissions</title>
<meta name="description" content="Read how Melofy handles permissions, on-device storage, and local music files. Clear privacy information for Android users.">
<link rel="canonical" href="https://bestminders.github.io/melofy/privacy">
<meta property="og:type" content="website">
<meta property="og:title" content="Melofy Privacy Policy – Data & Permissions">
<meta property="og:description" content="Read how Melofy handles permissions, on-device storage, and local music files.">
<meta property="og:url" content="https://bestminders.github.io/melofy/privacy">
```

---

## 2. Verified Feature Claims (Use Only What Works in `v1.3.0`)

Based on codebase verification of `version-1.3.0`:
- **Supported & Ready:**
  - Offline local audio playback (`Device Audio` tab via Android `MediaStore`, including SD card storage)
  - Online music discovery, search, and streaming
  - Personalized home & autoplay recommendations (language/region based, optional coarse location)
  - Synced lyrics (`LRCLIB` + offline lyrics cache + offset adjustment)
  - Playlists (create, rename, delete, add/remove tracks) & Liked songs
  - Shuffle, repeat (off / all / one), and drag-to-reorder queue management
  - Background playback, notification controls & Android home screen widget
  - Light / Dark adaptive theme
- **Not Implemented (Removed from store/website claims below):**
  - ~~Equalizer and sound controls~~ (`EqualizerBars` is only a playing-indicator animation)
  - ~~Folder-wise browsing~~ (Device Audio shows a flat track list)

---

## 3. Play Console Fields (Verified & Policy-Safe)

### App Name (26 / 30 chars)
```text
Melofy: Music & Offline
```

### Short Description (71 / 80 chars)
```text
Play local music offline with playlists, synced lyrics & clean player.
```

### Full Description (Verified Copy)
```text
Melofy is a fast, lightweight music player for Android. Play your local music offline, organize songs into playlists, follow synced lyrics, and enjoy a clean, distraction-free interface.

Whether your audio files are stored on your phone or SD card, Melofy scans and plays them quickly with background playback and queue controls.

KEY FEATURES
• Offline music playback from your phone or SD card
• Create and manage custom playlists
• Synchronized lyrics with timing adjustment
• Shuffle, repeat, and drag-to-reorder queue management
• Instant search across your library and tracks
• Home screen widget and lock-screen media controls
• Clean adaptive light & dark interface

MADE FOR YOUR MUSIC
No account required. Your playlists, liked songs, and listening preferences stay on your device.

FREQUENTLY ASKED QUESTIONS

Does Melofy work offline?
Yes. Melofy plays MP3, M4A, WAV, and FLAC audio files stored on your device without an internet connection.

Can I play music from an SD card?
Yes. Melofy scans and plays supported audio files from your device and external storage.

Does Melofy support playlists?
Yes. You can create, rename, and organize playlists and liked songs directly on your device.

Is Melofy free to use?
Melofy is free to download and use.
```

### Category & Tags
- **Category:** `Music & Audio`
- **Tags:** `Music Player`, `Offline Music`, `MP3 Player`, `Audio Player`, `Playlist`

---

## 4. Website Files for `bestminders.github.io/melofy/`

Recommended folder layout in the `bestminders/melofy` GitHub repository:

```text
/
├── index.html          # Home landing page
├── features.html       # Features page
├── faq.html            # FAQ page (with FAQPage JSON-LD)
├── privacy/
│   └── index.html      # Existing privacy-policy.html (with updated /privacy canonical & ../app_logo.png)
├── app_logo.png        # App logo / favicon
├── robots.txt
└── sitemap.xml
```

### Home Page (`index.html`) `<head>` Tags
```html
<title>Melofy – Offline Music Player for Android | Play Local MP3 Files</title>
<meta name="description" content="Melofy is a fast, lightweight offline music player for Android. Play local MP3 files, create playlists, view synced lyrics and enjoy a clean player.">
<link rel="canonical" href="https://bestminders.github.io/melofy/">
<link rel="icon" type="image/png" href="app_logo.png">

<meta property="og:type" content="website">
<meta property="og:title" content="Melofy – Offline Music Player for Android">
<meta property="og:description" content="Play local MP3 files offline, create playlists, view synced lyrics and enjoy a clean player with Melofy.">
<meta property="og:url" content="https://bestminders.github.io/melofy/">
<meta property="og:site_name" content="Melofy">

<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="Melofy – Offline Music Player for Android">
<meta name="twitter:description" content="Play local MP3 files offline, create playlists and enjoy a clean music player.">

<meta name="robots" content="index, follow, max-image-preview:large">
<meta name="theme-color" content="#111111">

<script type="application/ld+json">
{
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  "name": "Melofy",
  "alternateName": "Melofy Music Player",
  "operatingSystem": "Android",
  "applicationCategory": "MusicApplication",
  "description": "Melofy is a fast, lightweight offline music player for Android. Play local MP3 files, create playlists and view synced lyrics.",
  "url": "https://bestminders.github.io/melofy/",
  "downloadUrl": "https://play.google.com/store/apps/details?id=com.bestminders.melofy",
  "offers": {
    "@type": "Offer",
    "price": "0",
    "priceCurrency": "INR"
  },
  "featureList": [
    "Offline music playback",
    "Playlist management",
    "Synchronized lyrics",
    "Queue management",
    "Shuffle and repeat"
  ]
}
</script>
```

### `faq.html` JSON-LD Schema
```html
<script type="application/ld+json">
{
  "@context": "https://schema.org",
  "@type": "FAQPage",
  "mainEntity": [
    {
      "@type": "Question",
      "name": "Does Melofy work offline?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. Melofy plays supported audio files stored on your device without an internet connection."
      }
    },
    {
      "@type": "Question",
      "name": "Can I play music from an SD card in Melofy?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. Melofy can scan and play supported audio files stored on your phone or SD card."
      }
    },
    {
      "@type": "Question",
      "name": "Does Melofy support playlists?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. You can create and manage playlists and liked songs directly on your device."
      }
    },
    {
      "@type": "Question",
      "name": "Is Melofy free to use?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Melofy is free to download and use."
      }
    }
  ]
}
</script>
```

### `robots.txt`
```text
User-agent: *
Allow: /

Sitemap: https://bestminders.github.io/melofy/sitemap.xml
```

### `sitemap.xml`
```xml
<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
  <url>
    <loc>https://bestminders.github.io/melofy/</loc>
    <lastmod>2026-12-22</lastmod>
    <priority>1.0</priority>
  </url>
  <url>
    <loc>https://bestminders.github.io/melofy/features.html</loc>
    <lastmod>2026-12-22</lastmod>
    <priority>0.8</priority>
  </url>
  <url>
    <loc>https://bestminders.github.io/melofy/faq.html</loc>
    <lastmod>2026-12-22</lastmod>
    <priority>0.8</priority>
  </url>
  <url>
    <loc>https://bestminders.github.io/melofy/privacy</loc>
    <lastmod>2026-12-22</lastmod>
    <priority>0.5</priority>
  </url>
</urlset>
```

---

## 5. Apply Checklist

1. Create GitHub organization/account `bestminders` and repo `melofy`.
2. Enable **GitHub Pages** (`Settings → Pages → Deploy from branch main / root`).
3. Upload `index.html`, `features.html`, `faq.html`, `privacy/index.html`, `app_logo.png`, `robots.txt`, and `sitemap.xml`.
4. Verify live URLs:
   - `https://bestminders.github.io/melofy/`
   - `https://bestminders.github.io/melofy/privacy`
   - `https://bestminders.github.io/melofy/sitemap.xml`
5. Paste `https://bestminders.github.io/melofy/privacy` into **Google Play Console → App Content → Privacy Policy**.
6. Update Play Console App Name, Short Description, Full Description, and Tags from Section 3.
7. Submit `sitemap.xml` in **Google Search Console**.
