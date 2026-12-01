# 100 Family Kahaniyan

A clean, family-friendly Flutter reading app with **100 Hindi / Hinglish stories**
organised into **10 categories**. Every story is bundled inside the app, so the
whole library works completely **offline** — great for bedtime reading, travel,
and everyday practice.

## Features

- **100 stories across 10 categories**
  - Akbar & Birbal
  - Tenali Rama
  - Lok Kathayein
  - Naitik Kahaniyan
  - Prerna & Safalta
  - Buddhi & Samajhdari
  - Dosti & Parivar
  - Hasya Kahaniyan
  - Bacchon Ki Kahaniyan
  - Jeev Jantu Ki Kahani
- **Offline reading** — all stories ship with the app, no internet required.
- **Search** — quickly find any story by title, text, or category.
- **Favorites** — mark the stories you love and reach them in a single tap.
- **Font size controls** — adjust the reading size for comfortable reading.
- **Reading progress tracker** — the app remembers which stories you have read.

## Screens

- **Home** — browse all stories, filter by category, and search the library.
- **Reader** — a calm, distraction-free reading view with adjustable text size.

## Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
- Dart 3.x (bundled with Flutter)
- Android Studio / the Android SDK for building the Android app

### Run locally

```bash
flutter pub get
flutter run
```

### Build release APKs

Build a release APK for a single architecture, or split APKs per ABI to keep
each download small:

```bash
flutter build apk --release --split-per-abi
```

The generated packages are written to:

```
build/app/outputs/flutter-apk/
├── app-armeabi-v7a-release.apk
├── app-arm64-v8a-release.apk
└── app-x86_64-release.apk
```

### Analyze and test

```bash
flutter analyze
flutter test
```

## Project Structure

```
lib/
├── main.dart                     # App entry point and theme
├── data/
│   ├── story_item.dart           # Story model
│   ├── stories_batch_a.dart      # Stories (batch A)
│   ├── stories_batch_b.dart      # Stories (batch B)
│   └── stories_repository.dart   # Loading, search, categories, favorites
├── screens/
│   ├── home_screen.dart          # Library, categories and search
│   └── story_reader_screen.dart  # Distraction-free reader
└── storage/                      # Local reading preferences
```

## Tech Stack

- [Flutter](https://flutter.dev/) for the cross-platform UI
- [shared_preferences](https://pub.dev/packages/shared_preferences) for local
  favorites and reading progress

## Notes

All content is written to be wholesome and suitable for the whole family. The
text is read-only and bundled with the app, so no network connection is needed
at any point.
