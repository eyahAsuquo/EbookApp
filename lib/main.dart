import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ebook_app/controllers/dictionary_controller.dart';
import 'package:ebook_app/controllers/flashcard_controller.dart';
import 'package:ebook_app/controllers/library_controller.dart';
import 'package:ebook_app/controllers/onboarding_controller.dart';
import 'package:ebook_app/controllers/reader_controller.dart';
import 'package:ebook_app/core/theme/app_theme.dart';
import 'package:ebook_app/services/database_service.dart';
import 'package:ebook_app/services/file_association_service.dart';
import 'package:ebook_app/views/desktop/desktop_shell_screen.dart';
import 'package:ebook_app/views/library/library_screen.dart';
import 'package:ebook_app/views/onboarding/onboarding_screen.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Desktop SQLite FFI support
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Pre-seed offline 102,000+ words dictionary in background
  DatabaseService.instance.initializeAndSeedDictionary().catchError((_) {});

  // Parse command line arguments on desktop (e.g., opened via file association)
  String? initialPdfPath;
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    for (final arg in args) {
      final clean = arg.replaceAll('"', '').trim();
      if (clean.toLowerCase().endsWith('.pdf') && File(clean).existsSync()) {
        initialPdfPath = File(clean).absolute.path;
        break;
      }
    }
  }

  // Automatically register file association if on Windows release executable
  if (!kIsWeb && Platform.isWindows && !kDebugMode) {
    FileAssociationService.instance.registerPdfAssociation().catchError((_) => false);
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => OnboardingController()..checkOnboardingStatus(),
        ),
        ChangeNotifierProvider(
          create: (_) => DictionaryController(),
        ),
        ChangeNotifierProvider(
          create: (_) => LibraryController(),
        ),
        ChangeNotifierProvider(
          create: (_) => FlashcardController(),
        ),
        ChangeNotifierProvider(
          create: (_) => ReaderController(),
        ),
      ],
      child: PepperReaderApp(initialPdfPath: initialPdfPath),
    ),
  );
}

class PepperReaderApp extends StatelessWidget {
  final String? initialPdfPath;

  const PepperReaderApp({super.key, this.initialPdfPath});

  bool get isDesktopPlatform =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pepper Reader',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: isDesktopPlatform
          ? DesktopShellScreen(initialFilePath: initialPdfPath)
          : Consumer<OnboardingController>(
              builder: (context, onboardingController, child) {
                if (onboardingController.hasSeenOnboarding) {
                  return const LibraryScreen();
                }
                return const OnboardingScreen();
              },
            ),
    );
  }
}
