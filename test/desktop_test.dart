import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ebook_app/controllers/dictionary_controller.dart';
import 'package:ebook_app/controllers/flashcard_controller.dart';
import 'package:ebook_app/controllers/library_controller.dart';
import 'package:ebook_app/controllers/onboarding_controller.dart';
import 'package:ebook_app/controllers/reader_controller.dart';
import 'package:ebook_app/core/theme/app_theme.dart';
import 'package:ebook_app/models/recent_pdf.dart';
import 'package:ebook_app/models/word_definition.dart';
import 'package:ebook_app/views/desktop/desktop_dictionary_panel.dart';
import 'package:ebook_app/views/desktop/desktop_pdf_reader_view.dart';
import 'package:ebook_app/views/desktop/desktop_shell_screen.dart';

void main() {
  group('Desktop Model Tests', () {
    test('RecentPdf serialization and formatting', () {
      final now = DateTime.now();
      final pdf = RecentPdf(
        id: '123',
        filePath: 'C:/docs/manual.pdf',
        fileName: 'manual.pdf',
        fileSize: 1024 * 1024 * 4,
        totalPages: 45,
        lastReadPage: 12,
        lastOpenedAt: now,
      );

      final map = pdf.toMap();
      final restored = RecentPdf.fromMap(map);

      expect(restored.id, '123');
      expect(restored.fileName, 'manual.pdf');
      expect(restored.formattedFileSize, '4.0 MB');
      expect(restored.lastReadPage, 12);
    });

    test('WordDefinition serialization', () {
      const def = WordDefinition(
        word: 'serendipity',
        phonetic: '/ˌser.ənˈdɪp.ə.ti/',
        partOfSpeech: 'noun',
        definition: 'Occurrence of events by chance in a happy way.',
        example: 'Finding the manuscript was serendipity.',
        synonyms: ['luck', 'chance'],
        isBookmarked: true,
      );

      final map = def.toMap();
      final restored = WordDefinition.fromMap(map, isBookmarked: true);

      expect(restored.word, 'serendipity');
      expect(restored.partOfSpeech, 'noun');
      expect(restored.isBookmarked, true);
    });
  });

  group('Desktop Shell Smoke Tests', () {
    testWidgets('DesktopShellScreen renders sidebar navigation rail', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => OnboardingController()),
            ChangeNotifierProvider(create: (_) => DictionaryController()),
            ChangeNotifierProvider(create: (_) => LibraryController()),
            ChangeNotifierProvider(create: (_) => FlashcardController()),
            ChangeNotifierProvider(create: (_) => ReaderController()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const DesktopShellScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Pepper Reader'), findsOneWidget);
      expect(find.text('Desktop Edition'), findsOneWidget);
      expect(find.text('Recent Documents'), findsOneWidget);
      expect(find.text('Saved Words'), findsOneWidget);
      expect(find.text('Flashcards Practice'), findsOneWidget);
      expect(find.text('Search Dictionary'), findsOneWidget);
    });

    testWidgets('DesktopDictionaryPanel displays empty placeholder when no active word',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => DictionaryController()),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DesktopDictionaryPanel(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Dictionary Inspector'), findsOneWidget);
      expect(find.text('Select Any Word'), findsOneWidget);
    });

    testWidgets('DesktopPdfReaderView renders auto-scroll controls and speed selector',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final tempDir = Directory.systemTemp.createTempSync('pdf_test');
      final tempFile = File('${tempDir.path}/sample.pdf')
        ..writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);
      addTearDown(() {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });

      final samplePdf = RecentPdf(
        id: 'test_pdf_id',
        filePath: tempFile.path,
        fileName: 'sample.pdf',
        fileSize: 1024,
        totalPages: 5,
        lastReadPage: 1,
        lastOpenedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => LibraryController()),
            ChangeNotifierProvider(create: (_) => DictionaryController()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: DesktopPdfReaderView(
                pdf: samplePdf,
                onBack: () {},
                isReadingMode: false,
                onReadingModeChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Auto Scroll'), findsOneWidget);
      expect(find.text('1.0x'), findsOneWidget);
    });
  });
}
