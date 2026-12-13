# Pepper Reader

An **offline e-book and PDF reader** built with Flutter, featuring an embedded **102,217-word offline English dictionary**, tap-any-word definitions while reading, reading-progress tracking, vocabulary bookmarks, and 3D flashcards for revision.

One codebase runs on **Android, iOS, Windows, macOS, and Linux**, with layouts adapted for mobile and desktop.

Built by [Asuquo Eyah](https://github.com/eyahAsuquo).

<!-- TODO: Add screenshots here.
     Suggested shots: library, reader with dictionary popup, bookmarks, flashcards, desktop dual-pane.
     Example: ![Library](docs/screenshots/library.png) -->

## Features

- **100% offline dictionary** — embedded SQLite database with 102,217 words: phonetics, parts of speech, definitions, example sentences, and synonyms. No internet needed.
- **PDF reader** — open any PDF from device storage, rendered with `pdfrx`.
- **Tap-to-define** — select any word in a document and see its dictionary entry immediately, in an adaptive bottom sheet (mobile) or sliding inspector panel (desktop).
- **Distraction-free reading mode** — full-screen reading with toolbars hidden until tapped.
- **Reading progress** — recently opened documents, last-read page, and progress percentage are tracked automatically.
- **Vocabulary bookmarks** — star words from the reader or search to build a personal study list.
- **3D flip flashcards** — revise saved vocabulary with animated card flips.
- **Desktop dual-pane layout** — sidebar navigation rail, Ctrl+O to open files, dictionary inspector beside the page.
- **Default PDF viewer integration** — Windows file-association scripts and Android "open with / open by default" guidance so PDFs open directly in Pepper Reader.

## Tech stack

- **Framework:** Flutter / Dart (mobile + desktop from one codebase)
- **Architecture:** MVC with clean-architecture layering — models, services, `ChangeNotifier` controllers, platform-adapted views
- **Local database:** SQLite via `sqflite` (mobile) and `sqflite_common_ffi` (desktop) for the dictionary, bookmarks, and reading history
- **PDF rendering:** `pdfrx`
- **Native integration:** Android PDF open intents, Windows registry file association

## Project structure

```
lib/
├── main.dart        # Multiplatform entry point
├── core/            # Brand colors and theme
├── models/          # Book, Chapter, ReaderSettings, RecentPdf, WordDefinition, ...
├── services/        # DatabaseService, BookService, IntentService, FileAssociationService
├── controllers/     # Dictionary, Flashcard, Library, Onboarding, Reader controllers
└── views/           # Shared widgets, dictionary, onboarding, library, reader, desktop shell

assets/
├── books/           # Bundled literature
├── data/            # 102,217-word SQLite dictionary database
└── images/          # Brand assets

test/                # Widget tests + desktop shell/inspector tests
```

## Getting started

Prerequisites: Flutter SDK 3.10+ / Dart 3.0+, Android Studio for Android builds, Visual Studio C++ Build Tools for Windows desktop builds.

```bash
flutter pub get

# Android
flutter run -d android

# Windows desktop
flutter run -d windows
```

Run tests and analysis:

```bash
flutter test
flutter analyze
```

Build release binaries:

```bash
flutter build apk --release        # Android
flutter build windows --release    # Windows
```

## Status

Working multiplatform app; Android and Windows are the primary targets. Not yet published to an app store.
<!-- TODO: add a demo APK download link or store link here once published. -->

## What I learned building this

- Shipping one Flutter codebase across mobile and desktop with adaptive layouts
- Embedding and querying a large offline SQLite dataset efficiently
- Integrating with the host OS (Android intents, Windows file associations)
- Keeping state predictable with `ChangeNotifier` controllers per feature

## Author

**Asuquo Eyah** — Flutter developer
GitHub: [@eyahAsuquo](https://github.com/eyahAsuquo)
<!-- TODO: add email / LinkedIn / portfolio link -->
