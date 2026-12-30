# Melofy — Final Developer Handoff

**App:** Melofy  
**Package:** `com.bestminders.melofy`  
**Website:** https://bestminders.github.io/melofy/  
**Date:** 22 December 2026  
**Status:** Ready to apply, subject to feature verification

> **Read this first:** The copy below claims offline playback, folder browsing, playlists, equalizer, SD card support and queue management. If any feature is not working in the current build, remove that line before publishing. Play Store policy and user trust depend on accurate claims.

---

## 1. Apply These Play Console Fields

### App name

Copy exactly:

```text
Melofy: Music Player & Offline
```

Character count: **30 / 30**

If offline playback is not supported, use:

```text
Melofy: Local Music Player
```

### Short description

Copy exactly:

```text
Play local music offline with playlists, equalizer and a fast, clean player.
```

Character count: **76 / 80**

If equalizer is not supported, use:

```text
Play your local music offline with playlists and a fast, clean music player.
```

### Full description

Copy exactly:

```text
Melofy is a fast, lightweight music player for Android. Play your local music offline, organize songs into playlists, and enjoy clear sound with a clean interface—no complicated setup.

Whether your music is stored in folders, albums, or an SD card, Melofy helps you find and play it quickly.

KEY FEATURES
• Offline music playback from your phone or SD card
• Folder-wise and album-wise browsing
• Create and manage playlists
• Equalizer and sound controls
• Shuffle, repeat, and queue management
• Search your local library instantly
• Lightweight design that saves battery
• Simple, clean interface

MADE FOR LOCAL MUSIC
Melofy is built for people who keep their own MP3 and audio files. No account required. No uploading your library. Just open the app and play.

FAST AND SIMPLE
The app opens quickly, scans your music library, and gets out of your way. Perfect for daily commutes, workouts, study sessions, and travel.

FREQUENTLY ASKED QUESTIONS

Does Melofy work offline?
Yes. Melofy plays music stored on your device without an internet connection.

Can I play music from an SD card?
Yes, you can browse and play supported audio files from your device storage.

Does Melofy support playlists?
Yes. You can create playlists and organize your favorite tracks.

Is Melofy free to use?
Melofy is free to download and use.

Download Melofy and enjoy your local music with a clean, fast player.
```

Character count: **1,397 / 4,000**

### Category

```text
Music & Audio
```

### Tags

Use only accurate tags:

```text
Music Player
Offline Music
MP3 Player
Audio Player
Playlist
```

---

## 2. Website Head Tags

Replace the current home page `<head>` metadata with this. Update the URL if the final domain changes.

```html
<title>Melofy – Offline Music Player for Android | Play Local MP3 Files</title>

<meta name="description" content="Melofy is a fast, lightweight offline music player for Android. Play local MP3 files, browse folders, create playlists and enjoy clear sound. Download free.">

<link rel="canonical" href="https://bestminders.github.io/melofy/">

<meta property="og:type" content="website">
<meta property="og:title" content="Melofy – Offline Music Player for Android">
<meta property="og:description" content="Play local MP3 files, browse folders, create playlists and enjoy clear sound with Melofy.">
<meta property="og:url" content="https://bestminders.github.io/melofy/">
<meta property="og:site_name" content="Melofy">

<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="Melofy – Offline Music Player for Android">
<meta name="twitter:description" content="Play local MP3 files, browse folders, create playlists and enjoy clear sound with Melofy.">

<meta name="robots" content="index, follow, max-image-preview:large">
<meta name="theme-color" content="#111111">
```

### Home page H1

Use exactly one H1:

```html
<h1>Melofy — Offline Music Player for Android</h1>
```

### Primary CTA button

```html
<a href="https://play.google.com/store/apps/details?id=com.bestminders.melofy">
  Download Melofy on Google Play
</a>
```

---

## 3. JSON-LD Schema

Paste this before `</head>` on the home page. This uses the `SoftwareApplication` vocabulary from Schema.org.

```html
<script type="application/ld+json">
{
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  "name": "Melofy",
  "alternateName": "Melofy Music Player",
  "operatingSystem": "Android",
  "applicationCategory": "MusicApplication",
  "description": "Melofy is a fast, lightweight offline music player for Android. Play local MP3 files, browse folders, create playlists and enjoy clear sound.",
  "url": "https://bestminders.github.io/melofy/",
  "downloadUrl": "https://play.google.com/store/apps/details?id=com.bestminders.melofy",
  "offers": {
    "@type": "Offer",
    "price": "0",
    "priceCurrency": "INR"
  },
  "featureList": [
    "Offline music playback",
    "Folder-wise browsing",
    "Playlist management",
    "Equalizer",
    "Shuffle and repeat"
  ]
}
</script>
```

### Rating schema rule

Do **not** add `aggregateRating` until the app has real, publicly visible ratings. Fake rating markup can trigger a Google manual action.

When real ratings exist, add this inside the `SoftwareApplication` block:

```json
"aggregateRating": {
  "@type": "AggregateRating",
  "ratingValue": "4.5",
  "ratingCount": "120"
}
```

Replace values with the actual Play Store rating and count.

---

## 4. FAQ Page Schema

Create `faq.html` and paste this before `</head>`.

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
        "text": "Yes. Melofy plays music stored on your device without an internet connection."
      }
    },
    {
      "@type": "Question",
      "name": "Can I play music from an SD card in Melofy?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. Melofy can browse and play supported audio files stored on your phone or SD card."
      }
    },
    {
      "@type": "Question",
      "name": "Does Melofy support playlists?",
      "acceptedAnswer": {
        "@type": "Answer",
        "text": "Yes. You can create playlists and organize your favorite tracks inside the app."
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

Only keep questions whose answers are true for the current app build.

---

## 5. Required Website Files

### `robots.txt`

Place at the website root:

```text
User-agent: *
Allow: /

Sitemap: https://bestminders.github.io/melofy/sitemap.xml
```

### `sitemap.xml`

Create at the website root. Update `lastmod` when pages change.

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
    <loc>https://bestminders.github.io/melofy/privacy.html</loc>
    <lastmod>2026-12-22</lastmod>
    <priority>0.5</priority>
  </url>
</urlset>
```

### Page title tags

| Page | Title tag |
|---|---|
| Home | `Melofy – Offline Music Player for Android \| Play Local MP3 Files` |
| Features | `Melofy Features – Playlists, Equalizer & Folder Browsing` |
| FAQ | `Melofy FAQ – Offline Playback, SD Card & Playlists` |
| Privacy | `Melofy Privacy Policy – Data & Permissions` |

### Page meta descriptions

| Page | Meta description |
|---|---|
| Home | `Melofy is a fast, lightweight offline music player for Android. Play local MP3 files, browse folders, create playlists and enjoy clear sound. Download free.` |
| Features | `Explore Melofy features: offline playback, folder browsing, playlists, equalizer, shuffle and repeat. A clean local music player for Android.` |
| FAQ | `Answers about Melofy: offline playback, SD card support, playlists, permissions and free download. Read the Melofy FAQ.` |
| Privacy | `Read how Melofy handles permissions and local music files. Clear privacy information for Android users.` |

---

## 6. Developer Apply Order

Follow this sequence. Do not publish metadata until step 3 is complete.

### Step 1 — Verify features

- [ ] Offline playback works
- [ ] Folder browsing works
- [ ] Playlists work
- [ ] Equalizer works
- [ ] SD card playback works
- [ ] Shuffle, repeat and queue work
- [ ] Remove any feature line that is not working

### Step 2 — Update Play Console

- [ ] App name → `Melofy: Music Player & Offline`
- [ ] Short description → exact copy from section 1
- [ ] Full description → exact copy from section 1
- [ ] Category → Music & Audio
- [ ] Tags → accurate tags only
- [ ] Save and review

### Step 3 — Verify before submit

- [ ] Title is 30 characters or fewer
- [ ] Short description is 80 characters or fewer
- [ ] Full description is under 4,000 characters
- [ ] No "Free", "Best", "#1" or "No Ads" in title/short description
- [ ] No fake feature claims
- [ ] No competitor names
- [ ] No "free music download" wording
- [ ] Privacy Policy URL works
- [ ] Data Safety form is complete

### Step 4 — Update website

- [ ] Add title, meta description and canonical tags
- [ ] Add Open Graph and Twitter tags
- [ ] Add one H1
- [ ] Add Play Store CTA above the fold
- [ ] Add `SoftwareApplication` JSON-LD
- [ ] Create FAQ page with `FAQPage` JSON-LD
- [ ] Create Features and Privacy pages
- [ ] Add `robots.txt`
- [ ] Add `sitemap.xml`
- [ ] Test mobile loading speed
- [ ] Validate schema with Google Rich Results Test
- [ ] Submit sitemap in Google Search Console
- [ ] Submit sitemap in Bing Webmaster Tools

### Step 5 — Creative assets

- [ ] Screenshot 1: `Play your local music offline`
- [ ] Screenshot 2: `Folder-wise browsing`
- [ ] Screenshot 3: `Equalizer & clear sound`
- [ ] Screenshot 4: `Playlists your way`
- [ ] Screenshot 5: `Fast, lightweight, no clutter`
- [ ] Feature graphic: `Your music. Offline. Simple.`
- [ ] Icon readable at small size
- [ ] All screenshots use real app UI

### Step 6 — Quality and experiments

- [ ] Android Vitals crash rate checked
- [ ] Android Vitals ANR rate checked
- [ ] In-app review prompt added after successful playback
- [ ] Store listing experiment created for icon or first screenshot
- [ ] Review reply process started

---

## 7. Final Copy Summary

```text
TITLE:
Melofy: Music Player & Offline

SHORT DESCRIPTION:
Play local music offline with playlists, equalizer and a fast, clean player.

WEBSITE TITLE:
Melofy – Offline Music Player for Android | Play Local MP3 Files

WEBSITE META DESCRIPTION:
Melofy is a fast, lightweight offline music player for Android. Play local MP3 files, browse folders, create playlists and enjoy clear sound. Download free.

PRIMARY CTA:
Download Melofy on Google Play
```

---

## 8. Do Not Apply

- Do not use "Free", "Best", "#1" or "No Ads" in the app title or short description.
- Do not add fake ratings to schema.
- Do not claim ad-free if the app shows ads.
- Do not claim music downloading.
- Do not use competitor names.
- Do not publish feature lines that the app does not support.

---

*End of developer handoff.*
