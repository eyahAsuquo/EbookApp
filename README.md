# Pepper Reader

Pepper Reader is an offline E-Book and PDF Reader built with Flutter, featuring an embedded 102,217-word offline Webster's English dictionary, seamless in-document word definition lookups, persistent reading progress tracking, vocabulary bookmarks, and interactive 3D flashcards.

The project is structured as a unified multiplatform Flutter codebase supporting Mobile (Android, iOS) and Desktop (Windows, macOS, Linux) from a single shared root configuration.

---

## Key Features

- **100% Offline English Dictionary:** Embedded SQLite database with 102,217 indexed words, phonetics, parts of speech, definitions, example sentences, and synonyms.
- **Local PDF Document Reader:** Open any PDF file from device storage with page rendering via `pdfrx`.
- **Instant In-Document Word Lookup:** Tap or select any word in a PDF to inspect its offline dictionary definition immediately.
- **Adaptive Definition Presentation:**
  - Short definitions wrap content at the bottom of the screen.
  - Long definitions scroll smoothly within an 85% constrained viewport, preventing layout overflow.
- **Dedicated Desktop Dual-Pane Layout:** Sidebar navigation rail, Ctrl+O shortcut, and a sliding dictionary inspector panel on text selection in Reading Mode.
- **Distraction-Free Reading Mode:** Full-screen reading mode matching device width, hiding toolbars until tapped. Single tap deselects highlighted text or toggles menus; double tap returns to normal mode.
- **Reading Progress Tracker:** Automatically tracks recently opened documents, last-read page numbers, total pages, and progress percentage.
- **Saved Vocabulary and Bookmarks:** Star words directly from the reader or search bar for offline study.
- **3D Flip Flashcards:** Revision mode using smooth 3D card flip animations to test vocabulary retention.
- **Default PDF Viewer Integration:**
  - Windows: Automatic file association registration and batch scripts (`register_default_pdf_app.bat`) to open all system PDFs directly in Pepper Reader.
  - Android: Guided Open-with and App Open By Default settings integration.

---

## Architecture: Clean Architecture and KISS

The project follows the Model-View-Controller (MVC) pattern and Clean Architecture with the KISS (Keep It Simple, Stupid) principle:

- **Core (`lib/core/`):** Shared branding colors (`AppColors`) and unified theme configuration (`AppTheme`).
- **Models (`lib/models/`):** Immutable data entities (`Book`, `Chapter`, `OnboardingSlide`, `ReaderSettings`, `RecentPdf`, `WordDefinition`) with serialization (`toMap`, `fromMap`, `copyWith`).
- **Services (`lib/services/`):** Singleton infrastructure providers:
  - `DatabaseService`: SQLite engine managing offline dictionary lookups, bookmarks, and reading history across mobile (`sqflite`) and desktop (`sqflite_common_ffi`).
  - `BookService`: Asset reader for bundled literature.
  - `IntentService`: Android native PDF open intents and system default app settings channels.
  - `FileAssociationService`: Windows registry configuration for system-wide PDF handling.
- **Controllers (`lib/controllers/`):** Business logic and state management using `ChangeNotifier`:
  - `DictionaryController`: Word search and bookmarking.
  - `FlashcardController`: Study deck management and 3D card flips.
  - `LibraryController`: Recent PDF management and file picker invocations.
  - `OnboardingController`: First-launch flow state.
  - `ReaderController`: Reading settings, font size, and progress persistence.
- **Views (`lib/views/`):** Presentation layer with shared and platform-adapted UI:
  - `views/common_widgets/`: Reusable widgets shared across Mobile and Desktop (`PepperButton`, `SyncProgressBar`, `WordBadge`, `RecentPdfCard`, `BookCard`, `OnboardingCard`).
  - `views/dictionary/`: Shared dictionary screens (`DictionaryBottomSheet`, `DictionarySearchScreen`, `BookmarksScreen`, `VocabularyStudyScreen`).
  - `views/onboarding/`: First-run introduction slides (`OnboardingScreen`).
  - `views/library/` & `views/reader/`: Mobile library screen and PDF reader view.
  - `views/desktop/`: Desktop shell (`DesktopShellScreen`), dashboard (`DesktopLibraryView`), reader view with right inspector (`DesktopPdfReaderView`), and inspector panel (`DesktopDictionaryPanel`).

---

## Repository Structure

```text
EbookApp/
├── .gitignore                      # Unified version control ignores
├── .metadata                       # Flutter multiplatform metadata
├── analysis_options.yaml           # Lint and analysis rules
├── pubspec.yaml                    # Single unified dependencies and assets manifest
├── pubspec.lock                    # Dependency lockfile
├── README.md                       # Documentation
├── generate_app_icons.py           # Multi-resolution icon generation tool
├── register_default_pdf_app.bat    # Windows PDF file association script
├── unregister_default_pdf_app.bat  # Windows association removal script
├── android/                        # Android platform project with PDF intent filters
├── ios/                            # iOS platform project
├── windows/                        # Windows native runner with Pepper Red title bar
├── linux/                          # Linux runner
├── macos/                          # macOS runner
├── web/                            # Web platform support
├── assets/                         # Shared project assets
│   ├── books/                      # Bundled literature
│   ├── data/                       # 102,217-word SQLite dictionary database
│   └── images/                     # Pepper Reader brand logo
├── lib/                            # Clean Architecture application codebase
│   ├── main.dart                   # Unified multiplatform entry point
│   ├── core/                       # Constants and theme
│   ├── models/                     # Data models
│   ├── services/                   # Database and native platform services
│   ├── controllers/                # State management and business logic
│   └── views/                      # Shared widgets, mobile, and desktop views
└── test/                           # Unified test suite
    ├── widget_test.dart            # Model and mobile/shared widget tests
    └── desktop_test.dart           # Desktop shell and inspector tests
```

---

## Getting Started

### Prerequisites

- Flutter SDK 3.10.0 or higher
- Dart SDK 3.0.0 or higher
- Android Studio / Android SDK (for Android builds)
- Visual Studio C++ Build Tools (for Windows desktop builds)

### Installation

```bash
flutter pub get
```

### Running the Application

To run on Windows Desktop:
```bash
flutter run -d windows
```

To run on Android:
```bash
flutter run -d android
```

### Running Tests

Execute the full unit and widget test suite:
```bash
flutter test
```

### Code Quality and Analysis

```bash
flutter analyze
```

### Building Release Binaries

To build the Windows release executable:
```bash
flutter build windows --release
```
The output binary will be located at `build/windows/x64/runner/Release/PepperReader.exe`.

To build the Android APK:
```bash
flutter build apk --release
```

---

## Theme and Branding

- Primary Brand Color: Pepper Red (`#C41E3A`)
- Accent Soft: `#FDF2F4`
- Surface: `#FFFFFF`
- Background: `#FAFAFA`
- Outline: Pepper Red accents and borders

---

## Author

Developed by eyahAsuquo (eyahasuquo@gmail.com).
GitHub: https://github.com/eyahAsuquo
