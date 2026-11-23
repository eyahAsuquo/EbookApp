import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';
import 'package:ebook_app/controllers/dictionary_controller.dart';
import 'package:ebook_app/controllers/library_controller.dart';
import 'package:ebook_app/core/constants/app_colors.dart';
import 'package:ebook_app/models/recent_pdf.dart';
import 'package:ebook_app/views/dictionary/bookmarks_screen.dart';
import 'package:ebook_app/views/dictionary/dictionary_bottom_sheet.dart';
import 'package:ebook_app/views/dictionary/dictionary_search_screen.dart';

class PdfReaderScreen extends StatefulWidget {
  final RecentPdf pdf;

  const PdfReaderScreen({
    super.key,
    required this.pdf,
  });

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen>
    with SingleTickerProviderStateMixin {
  late final PdfViewerController _pdfController;
  int _currentPage = 1;
  int _totalPages = 1;
  bool _isReady = false;
  bool _isReadingMode = false;
  bool _showReadingModeMenus = false;
  bool _hasSelectedText = false;

  // Auto-scroll controller state
  late final Ticker _scrollTicker;
  bool _isAutoScrolling = false;
  double _scrollSpeedMultiplier = 1.0;
  Duration _lastTickElapsed = Duration.zero;

  static const double _basePixelsPerSecond = 60.0;
  static const List<double> _speedOptions = [0.5, 1.0, 1.5, 2.0, 3.0];

  // Double-tap detection for Reading Mode
  DateTime? _lastPointerDownTime;
  Offset? _lastPointerDownPosition;
  DateTime? _lastExitReadingModeTime;

  void _onPointerDown(PointerDownEvent event) {
    if (!_isReadingMode) return;
    if (_lastExitReadingModeTime != null &&
        DateTime.now().difference(_lastExitReadingModeTime!) <
            const Duration(milliseconds: 600)) {
      return;
    }

    final now = DateTime.now();
    if (_lastPointerDownTime != null && _lastPointerDownPosition != null) {
      final timeDiff = now.difference(_lastPointerDownTime!);
      final dist = (event.position - _lastPointerDownPosition!).distance;

      if (timeDiff <= const Duration(milliseconds: 400) && dist <= 35.0) {
        _lastPointerDownTime = null;
        _lastPointerDownPosition = null;
        _exitReadingModeOnDoubleTap();
        return;
      }
    }

    _lastPointerDownTime = now;
    _lastPointerDownPosition = event.position;
  }

  void _exitReadingModeOnDoubleTap() {
    if (!_isReadingMode) return;
    _lastExitReadingModeTime = DateTime.now();
    _lastPointerDownTime = null;
    _lastPointerDownPosition = null;
    if (_isAutoScrolling) {
      _stopAutoScroll();
    }
    _hasSelectedText = false;
    if (_isReady) {
      _pdfController.textSelectionDelegate.clearTextSelection();
    }
    _exitReadingMode();
  }

  @override
  void initState() {
    super.initState();
    _currentPage = widget.pdf.lastReadPage > 0 ? widget.pdf.lastReadPage : 1;
    _totalPages = widget.pdf.totalPages > 0 ? widget.pdf.totalPages : 1;
    _pdfController = PdfViewerController();
    _scrollTicker = createTicker(_onScrollTick);
  }

  @override
  void dispose() {
    _scrollTicker.dispose();
    if (_isReadingMode && (Platform.isAndroid || Platform.isIOS)) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  void _onScrollTick(Duration elapsed) {
    if (!_isAutoScrolling || !_isReady || !mounted) {
      _lastTickElapsed = elapsed;
      return;
    }

    if (_lastTickElapsed == Duration.zero) {
      _lastTickElapsed = elapsed;
      return;
    }

    final dt = (elapsed - _lastTickElapsed).inMicroseconds / 1000000.0;
    _lastTickElapsed = elapsed;

    if (dt <= 0 || dt > 0.1) return;

    final deltaY = _basePixelsPerSecond * _scrollSpeedMultiplier * dt;
    final currentMatrix = _pdfController.value.clone();
    currentMatrix.storage[13] -= deltaY;

    final clampedMatrix =
        _pdfController.makeMatrixInSafeRange(currentMatrix, forceClamp: true);

    // If translation y does not advance, bottom boundary has been reached
    if ((clampedMatrix.storage[13] - _pdfController.value.storage[13]).abs() <
        0.001) {
      _toggleAutoScroll(false);
    } else {
      _pdfController.value = clampedMatrix;
    }
  }

  void _startAutoScroll() {
    if (_isAutoScrolling || !mounted) return;
    _lastTickElapsed = Duration.zero;
    setState(() {
      _isAutoScrolling = true;
    });
    if (!_scrollTicker.isActive) {
      _scrollTicker.start();
    }
  }

  void _stopAutoScroll() {
    if (!_isAutoScrolling || !mounted) return;
    setState(() {
      _isAutoScrolling = false;
    });
    if (_scrollTicker.isActive) {
      _scrollTicker.stop();
    }
  }

  void _toggleAutoScroll([bool? enable]) {
    final target = enable ?? !_isAutoScrolling;
    if (target) {
      _startAutoScroll();
    } else {
      _stopAutoScroll();
    }
  }

  void _changeSpeed(double speed) {
    setState(() {
      _scrollSpeedMultiplier = speed;
    });
  }

  void _increaseSpeed() {
    final index = _speedOptions.indexOf(_scrollSpeedMultiplier);
    if (index >= 0 && index < _speedOptions.length - 1) {
      _changeSpeed(_speedOptions[index + 1]);
    } else if (index == -1) {
      final next = _speedOptions.firstWhere(
        (s) => s > _scrollSpeedMultiplier,
        orElse: () => _speedOptions.last,
      );
      _changeSpeed(next);
    }
  }

  void _decreaseSpeed() {
    final index = _speedOptions.indexOf(_scrollSpeedMultiplier);
    if (index > 0) {
      _changeSpeed(_speedOptions[index - 1]);
    } else if (index == -1) {
      final prev = _speedOptions.lastWhere(
        (s) => s < _scrollSpeedMultiplier,
        orElse: () => _speedOptions.first,
      );
      _changeSpeed(prev);
    }
  }

  void _onPageChanged(int? page) {
    if (page != null && page != _currentPage) {
      setState(() {
        _currentPage = page;
      });
      context.read<LibraryController>().updatePdfProgress(
            widget.pdf.id,
            page,
            _totalPages,
          );
    }
  }

  void _enterReadingMode() {
    setState(() {
      _isReadingMode = true;
      _showReadingModeMenus = false;
    });
    if (Platform.isAndroid || Platform.isIOS) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  void _exitReadingMode() {
    _lastExitReadingModeTime = DateTime.now();
    if (_isAutoScrolling) {
      _stopAutoScroll();
    }
    setState(() {
      _isReadingMode = false;
      _showReadingModeMenus = false;
    });
    if (Platform.isAndroid || Platform.isIOS) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  void _handleDefineWord(String rawText) async {
    final cleanWord = rawText.trim().replaceAll(RegExp(r'[^\w\s-]'), '');
    if (cleanWord.isEmpty) return;

    if (_isAutoScrolling) {
      _stopAutoScroll();
    }

    final dictController = context.read<DictionaryController>();
    final definition = await dictController.lookupWord(cleanWord);

    if (definition != null && mounted) {
      DictionaryBottomSheet.show(context, definition);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = File(widget.pdf.filePath);

    if (!file.existsSync()) {
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.pdf.fileName),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.broken_image_rounded, size: 64, color: AppColors.pepperRed),
                const SizedBox(height: 16),
                const Text(
                  'File Not Found',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'The PDF at "${widget.pdf.filePath}" may have been moved, renamed, or deleted.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Back to Library'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Listener(
      onPointerDown: _onPointerDown,
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        backgroundColor: _isReadingMode ? Colors.black : const Color(0xFFF3F3F5),
        appBar: _isReadingMode
            ? null
            : AppBar(
                title: Column(
                  children: [
                    Text(
                      widget.pdf.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Page $_currentPage of $_totalPages',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                actions: [
                  // Auto-Scroll Toggle and Speed Menu
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          _isAutoScrolling
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_fill_rounded,
                          color: _isAutoScrolling ? AppColors.pepperRed : null,
                        ),
                        tooltip: _isAutoScrolling ? 'Pause Auto-Scroll' : 'Auto Scroll',
                        onPressed: () => _toggleAutoScroll(),
                      ),
                      PopupMenuButton<double>(
                        tooltip: 'Scroll Speed',
                        initialValue: _scrollSpeedMultiplier,
                        onSelected: _changeSpeed,
                        padding: EdgeInsets.zero,
                        itemBuilder: (context) => _speedOptions.map((speed) {
                          return PopupMenuItem<double>(
                            value: speed,
                            child: Row(
                              children: [
                                Text(
                                  '${speed}x',
                                  style: TextStyle(
                                    fontWeight: speed == _scrollSpeedMultiplier
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: speed == _scrollSpeedMultiplier
                                        ? AppColors.pepperRed
                                        : AppColors.textPrimary,
                                  ),
                                ),
                                if (speed == _scrollSpeedMultiplier) ...[
                                  const Spacer(),
                                  const Icon(Icons.check_rounded, color: AppColors.pepperRed, size: 18),
                                ],
                              ],
                            ),
                          );
                        }).toList(),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(
                            '${_scrollSpeedMultiplier}x',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _isAutoScrolling ? AppColors.pepperRed : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.fullscreen_rounded),
                    tooltip: 'Reading Mode',
                    onPressed: _enterReadingMode,
                  ),
                  IconButton(
                    icon: const Icon(Icons.search_rounded),
                    tooltip: 'Search Dictionary',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const DictionarySearchScreen()),
                      );
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.bookmarks_rounded, color: AppColors.pepperRed),
                    tooltip: 'Saved Vocabulary',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const BookmarksScreen()),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ),
        body: Stack(
          children: [
            // PDF Viewer
            PdfViewer.file(
              widget.pdf.filePath,
              controller: _pdfController,
              initialPageNumber: widget.pdf.lastReadPage > 0 ? widget.pdf.lastReadPage : 1,
              params: PdfViewerParams(
                backgroundColor: _isReadingMode ? Colors.black : const Color(0xFFE8E8EC),
                layoutStrategy: _isReadingMode
                    ? const SequentialPagesLayout(
                        fitMode: PdfFitMode.fill,
                        margin: 0.0,
                        spacing: 0.0,
                      )
                    : const SequentialPagesLayout(
                        fitMode: PdfFitMode.fit,
                        margin: 8.0,
                        spacing: 8.0,
                      ),
                onViewerReady: (document, controller) {
                  setState(() {
                    _totalPages = document.pages.length;
                    _isReady = true;
                  });
                  context.read<LibraryController>().updatePdfProgress(
                        widget.pdf.id,
                        _currentPage,
                        document.pages.length,
                      );
                },
                onPageChanged: _onPageChanged,
                textSelectionParams: PdfTextSelectionParams(
                  onTextSelectionChange: (textSelection) async {
                    _hasSelectedText = textSelection.hasSelectedText;
                    if (textSelection.hasSelectedText) {
                      if (_isAutoScrolling) {
                        _stopAutoScroll();
                      }
                      final selected = await textSelection.getSelectedText();
                      final clean = selected.trim();
                      if (clean.isNotEmpty) {
                        _handleDefineWord(clean);
                      }
                    }
                  },
                ),
                onGeneralTap: (context, controller, details) {
                  if (_isReadingMode &&
                      details.type == PdfViewerGeneralTapType.doubleTap) {
                    _exitReadingModeOnDoubleTap();
                    return true;
                  }

                  final hasSelection = _hasSelectedText ||
                      (_isReady &&
                          _pdfController.textSelectionDelegate.hasSelectedText);

                  if (!_isReadingMode) {
                    if (_lastExitReadingModeTime != null &&
                        DateTime.now().difference(_lastExitReadingModeTime!) <
                            const Duration(milliseconds: 600)) {
                      return true;
                    }

                    if (hasSelection) {
                      _hasSelectedText = false;
                      _pdfController.textSelectionDelegate.clearTextSelection();
                      return true;
                    } else {
                      if (details.type == PdfViewerGeneralTapType.tap) {
                        _enterReadingMode();
                        return true;
                      }
                    }
                  } else {
                    if (hasSelection) {
                      if (details.type == PdfViewerGeneralTapType.tap) {
                        _hasSelectedText = false;
                        _pdfController.textSelectionDelegate.clearTextSelection();
                        return true;
                      }
                    } else {
                      if (details.type == PdfViewerGeneralTapType.tap) {
                        setState(() {
                          _showReadingModeMenus = !_showReadingModeMenus;
                        });
                        return true;
                      }
                    }
                  }
                  return false;
                },
                customizeContextMenuItems: (params, items) {
                  // Add Pepper Red "Define" action at top of text selection menu
                  items.insert(
                    0,
                    ContextMenuButtonItem(
                      label: 'Define',
                      onPressed: () async {
                        final selected = await params.textSelectionDelegate.getSelectedText();
                        params.dismissContextMenu();
                        if (selected.trim().isNotEmpty) {
                          _handleDefineWord(selected);
                        }
                      },
                    ),
                  );
                },
              ),
            ),

            // Normal Mode: Bottom floating helper tip & pagination
            if (!_isReadingMode)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 400),
                  opacity: _isReady ? 1.0 : 0.0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: AppColors.pepperRedSoft,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.touch_app_rounded,
                            size: 16,
                            color: AppColors.pepperRed,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Tap screen for Reading Mode',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded),
                          tooltip: 'Previous Page',
                          onPressed: _currentPage > 1
                              ? () => _pdfController.goToPage(pageNumber: _currentPage - 1)
                              : null,
                        ),
                        Text(
                          '$_currentPage / $_totalPages',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.pepperRed,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded),
                          tooltip: 'Next Page',
                          onPressed: _currentPage < _totalPages
                              ? () => _pdfController.goToPage(pageNumber: _currentPage + 1)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Reading Mode: Overlays shown when tapped once
            if (_isReadingMode && _showReadingModeMenus) ...[
              // Top Floating Header Overlay
              Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4)),
                    ],
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                        tooltip: 'Back',
                        onPressed: () {
                          _exitReadingMode();
                          Navigator.of(context).pop();
                        },
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.pdf.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Text(
                              'Reading Mode (Double-tap to exit)',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.search_rounded, color: Colors.white, size: 20),
                        tooltip: 'Search Dictionary',
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const DictionarySearchScreen()),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.bookmarks_rounded, color: AppColors.gold, size: 20),
                        tooltip: 'Saved Vocabulary',
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => const BookmarksScreen()),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white, size: 22),
                        tooltip: 'Exit Reading Mode',
                        onPressed: _exitReadingMode,
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom Floating Pagination Overlay
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 16,
                left: 24,
                right: 24,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4)),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                        tooltip: 'Previous Page',
                        onPressed: _currentPage > 1
                            ? () => _pdfController.goToPage(pageNumber: _currentPage - 1)
                            : null,
                      ),
                      Text(
                        'Page $_currentPage of $_totalPages',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                        tooltip: 'Next Page',
                        onPressed: _currentPage < _totalPages
                            ? () => _pdfController.goToPage(pageNumber: _currentPage + 1)
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            // Floating Auto-Scroll HUD Pill (Visible whenever auto-scrolling or when reading mode menus are visible)
            if (_isAutoScrolling || (_isReadingMode && _showReadingModeMenus))
              Positioned(
                bottom: _isReadingMode && _showReadingModeMenus
                    ? (MediaQuery.of(context).padding.bottom + 76)
                    : (MediaQuery.of(context).padding.bottom + 16),
                right: 16,
                child: Material(
                  elevation: 10,
                  borderRadius: BorderRadius.circular(24),
                  color: Colors.black.withValues(alpha: 0.88),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: _isAutoScrolling ? AppColors.pepperRed : Colors.white24,
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            _isAutoScrolling ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          tooltip: _isAutoScrolling ? 'Pause Auto-Scroll' : 'Start Auto-Scroll',
                          onPressed: () => _toggleAutoScroll(),
                        ),
                        IconButton(
                          icon: const Icon(Icons.remove_rounded, color: Colors.white70, size: 16),
                          tooltip: 'Slow Down',
                          onPressed: _decreaseSpeed,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.pepperRed,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${_scrollSpeedMultiplier}x',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_rounded, color: Colors.white70, size: 16),
                          tooltip: 'Speed Up',
                          onPressed: _increaseSpeed,
                        ),
                        if (_isAutoScrolling) ...[
                          const SizedBox(width: 2),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 16),
                            tooltip: 'Stop Auto-Scroll',
                            onPressed: () => _toggleAutoScroll(false),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
