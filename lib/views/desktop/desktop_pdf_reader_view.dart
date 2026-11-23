import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';
import 'package:ebook_app/controllers/dictionary_controller.dart';
import 'package:ebook_app/controllers/library_controller.dart';
import 'package:ebook_app/core/constants/app_colors.dart';
import 'package:ebook_app/models/recent_pdf.dart';
import 'package:ebook_app/views/desktop/desktop_dictionary_panel.dart';

class DesktopPdfReaderView extends StatefulWidget {
  final RecentPdf pdf;
  final VoidCallback onBack;
  final bool isReadingMode;
  final ValueChanged<bool> onReadingModeChanged;
  final ValueChanged<RecentPdf>? onOpenPdf;

  const DesktopPdfReaderView({
    super.key,
    required this.pdf,
    required this.onBack,
    required this.isReadingMode,
    required this.onReadingModeChanged,
    this.onOpenPdf,
  });

  @override
  State<DesktopPdfReaderView> createState() => _DesktopPdfReaderViewState();
}

class _DesktopPdfReaderViewState extends State<DesktopPdfReaderView>
    with SingleTickerProviderStateMixin {
  late final PdfViewerController _pdfController;
  int _currentPage = 1;
  int _totalPages = 1;
  bool _isReady = false;
  bool _isPanelOpen = true;
  bool _showReadingModeMenus = false;
  bool _isReadingModeInspectorOpen = false;
  bool _hasSelectedText = false;
  final FocusNode _keyboardFocusNode = FocusNode();

  // Auto-scroll controller state
  late final Ticker _scrollTicker;
  bool _isAutoScrolling = false;
  double _scrollSpeedMultiplier = 1.0;
  Duration _lastTickElapsed = Duration.zero;

  static const double _basePixelsPerSecond = 60.0;
  static const List<double> _speedOptions = [0.5, 1.0, 1.5, 2.0, 3.0];

  // Global double-tap detection for Reading Mode
  DateTime? _lastPointerDownTime;
  Offset? _lastPointerDownPosition;
  DateTime? _lastExitReadingModeTime;

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.isReadingMode) return;
    if (_lastExitReadingModeTime != null &&
        DateTime.now().difference(_lastExitReadingModeTime!) <
            const Duration(milliseconds: 600)) {
      return;
    }
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryMouseButton) {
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
    if (!widget.isReadingMode) return;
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
    setState(() {
      _isReadingModeInspectorOpen = false;
      _showReadingModeMenus = false;
    });
    widget.onReadingModeChanged(false);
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
    _keyboardFocusNode.dispose();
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

  void _defineWord(String rawText) async {
    final cleanWord = rawText.trim().replaceAll(RegExp(r'[^\w\s-]'), '');
    if (cleanWord.isEmpty) return;

    if (!widget.isReadingMode) {
      if (!_isPanelOpen) {
        setState(() {
          _isPanelOpen = true;
        });
      }
    } else {
      if (!_isReadingModeInspectorOpen) {
        setState(() {
          _isReadingModeInspectorOpen = true;
        });
      }
    }

    await context.read<DictionaryController>().lookupWord(cleanWord);
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      final isCtrlOrCmd = HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;
      if (isCtrlOrCmd && event.logicalKey == LogicalKeyboardKey.keyO) {
        context.read<LibraryController>().pickAndOpenPdf().then((picked) {
          if (picked != null && mounted) {
            widget.onOpenPdf?.call(picked);
          }
        });
        return;
      }

      // Spacebar toggles auto-scroll
      if (event.logicalKey == LogicalKeyboardKey.space) {
        _toggleAutoScroll();
        return;
      }

      // Speed adjustment shortcuts: - / [ to slow down, + / ] to speed up
      if (event.logicalKey == LogicalKeyboardKey.bracketLeft ||
          event.logicalKey == LogicalKeyboardKey.minus ||
          event.logicalKey == LogicalKeyboardKey.numpadSubtract) {
        _decreaseSpeed();
        return;
      } else if (event.logicalKey == LogicalKeyboardKey.bracketRight ||
          event.logicalKey == LogicalKeyboardKey.equal ||
          event.logicalKey == LogicalKeyboardKey.numpadAdd) {
        _increaseSpeed();
        return;
      }

      if (event.logicalKey == LogicalKeyboardKey.arrowRight ||
          event.logicalKey == LogicalKeyboardKey.pageDown) {
        if (_isAutoScrolling) {
          _stopAutoScroll();
        }
        if (_currentPage < _totalPages) {
          _pdfController.goToPage(pageNumber: _currentPage + 1);
        }
      } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
          event.logicalKey == LogicalKeyboardKey.pageUp) {
        if (_isAutoScrolling) {
          _stopAutoScroll();
        }
        if (_currentPage > 1) {
          _pdfController.goToPage(pageNumber: _currentPage - 1);
        }
      } else if (event.logicalKey == LogicalKeyboardKey.escape ||
          event.logicalKey == LogicalKeyboardKey.f11) {
        if (_isAutoScrolling) {
          _stopAutoScroll();
          return;
        }
        if (widget.isReadingMode) {
          if (_hasSelectedText || _isReadingModeInspectorOpen) {
            _hasSelectedText = false;
            _pdfController.textSelectionDelegate.clearTextSelection();
            setState(() {
              _isReadingModeInspectorOpen = false;
            });
          } else {
            widget.onReadingModeChanged(false);
          }
        } else if (_isPanelOpen) {
          setState(() {
            _isPanelOpen = false;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = File(widget.pdf.filePath);

    if (!file.existsSync()) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.broken_image_rounded, size: 64, color: AppColors.pepperRed),
            const SizedBox(height: 16),
            const Text(
              'PDF File Not Found',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text('The file at "${widget.pdf.filePath}" does not exist.'),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: widget.onBack,
              child: const Text('Back to Library'),
            ),
          ],
        ),
      );
    }

    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointerDown,
        child: Stack(
        children: [
          Column(
            children: [
              // Normal Mode Desktop Toolbar Header
              if (!widget.isReadingMode)
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(
                        color: AppColors.pepperRed.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 1000;
                      return Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back_rounded, size: 20),
                            tooltip: 'Back to Library',
                            onPressed: widget.onBack,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.pdf.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),

                          // Page Navigation Controls
                          IconButton(
                            icon: const Icon(Icons.chevron_left_rounded),
                            tooltip: 'Previous Page (Left Arrow)',
                            onPressed: _currentPage > 1
                                ? () => _pdfController.goToPage(pageNumber: _currentPage - 1)
                                : null,
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.divider),
                            ),
                            child: Text(
                              '$_currentPage / $_totalPages',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.pepperRed,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right_rounded),
                            tooltip: 'Next Page (Right Arrow)',
                            onPressed: _currentPage < _totalPages
                                ? () => _pdfController.goToPage(pageNumber: _currentPage + 1)
                                : null,
                          ),

                          const SizedBox(width: 12),
                          const VerticalDivider(width: 1, indent: 12, endIndent: 12),
                          const SizedBox(width: 12),

                          // Auto-Scroll Toggle and Speed Selector
                          Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: _isAutoScrolling
                                  ? AppColors.pepperRed.withValues(alpha: 0.1)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _isAutoScrolling
                                    ? AppColors.pepperRed
                                    : AppColors.divider,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  onTap: () => _toggleAutoScroll(),
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(7),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _isAutoScrolling
                                              ? Icons.pause_circle_filled_rounded
                                              : Icons.play_circle_fill_rounded,
                                          size: 16,
                                          color: _isAutoScrolling
                                              ? AppColors.pepperRed
                                              : AppColors.textPrimary,
                                        ),
                                        if (!isCompact) ...[
                                          const SizedBox(width: 6),
                                          Text(
                                            _isAutoScrolling
                                                ? 'Auto-Scrolling'
                                                : 'Auto Scroll',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: _isAutoScrolling
                                                  ? AppColors.pepperRed
                                                  : AppColors.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                Container(width: 1, height: 18, color: AppColors.divider),
                                PopupMenuButton<double>(
                                  tooltip: 'Change Auto-Scroll Speed',
                                  initialValue: _scrollSpeedMultiplier,
                                  onSelected: _changeSpeed,
                                  padding: EdgeInsets.zero,
                                  itemBuilder: (context) => _speedOptions.map((speed) {
                                    final isSelected = speed == _scrollSpeedMultiplier;
                                    return PopupMenuItem<double>(
                                      value: speed,
                                      child: Row(
                                        children: [
                                          if (isSelected)
                                            const Icon(
                                              Icons.check_rounded,
                                              size: 16,
                                              color: AppColors.pepperRed,
                                            )
                                          else
                                            const SizedBox(width: 16),
                                          const SizedBox(width: 8),
                                          Text(
                                            '${speed}x Speed',
                                            style: TextStyle(
                                              fontWeight: isSelected
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                              color: isSelected
                                                  ? AppColors.pepperRed
                                                  : AppColors.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${_scrollSpeedMultiplier}x',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: _isAutoScrolling
                                                ? AppColors.pepperRed
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                        const Icon(
                                          Icons.arrow_drop_down_rounded,
                                          size: 16,
                                          color: AppColors.textSecondary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(width: 8),

                          // Enter Reading Mode Button
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.pepperRed,
                              side: const BorderSide(color: AppColors.pepperRed),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              padding: EdgeInsets.symmetric(horizontal: isCompact ? 8 : 12, vertical: 8),
                            ),
                            icon: const Icon(Icons.fullscreen_rounded, size: 16),
                            label: isCompact ? const SizedBox.shrink() : const Text('Reading Mode'),
                            onPressed: () => widget.onReadingModeChanged(true),
                          ),

                          const SizedBox(width: 8),

                          // Toggle Dictionary Panel Button
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _isPanelOpen ? AppColors.pepperRed : AppColors.textSecondary,
                              side: BorderSide(
                                color: _isPanelOpen ? AppColors.pepperRed : AppColors.divider,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              padding: EdgeInsets.symmetric(horizontal: isCompact ? 8 : 12, vertical: 8),
                            ),
                            icon: Icon(
                              _isPanelOpen ? Icons.menu_book_rounded : Icons.menu_book_outlined,
                              size: 16,
                            ),
                            label: isCompact ? const SizedBox.shrink() : Text(_isPanelOpen ? 'Hide' : 'Inspect'),
                            onPressed: () {
                              setState(() {
                                _isPanelOpen = !_isPanelOpen;
                              });
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),

              // Main Canvas: Full Window in Reading Mode, Dual-Pane in Normal Mode
              Expanded(
                child: Row(
                  children: [
                    // PDF Viewer
                    Expanded(
                      child: PdfViewer.file(
                        widget.pdf.filePath,
                        controller: _pdfController,
                        initialPageNumber: _currentPage,
                        params: PdfViewerParams(
                          backgroundColor: widget.isReadingMode ? Colors.black : const Color(0xFFE4E4E8),
                          layoutStrategy: widget.isReadingMode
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
                          onViewerReady: (doc, controller) {
                            setState(() {
                              _totalPages = doc.pages.length;
                              _isReady = true;
                            });
                            context.read<LibraryController>().updatePdfProgress(
                                  widget.pdf.id,
                                  _currentPage,
                                  doc.pages.length,
                                );
                          },
                          onPageChanged: _onPageChanged,
                          textSelectionParams: PdfTextSelectionParams(
                            onTextSelectionChange: (textSelection) async {
                              final hasText = textSelection.hasSelectedText;
                              _hasSelectedText = hasText;
                              if (hasText) {
                                if (_isAutoScrolling) {
                                  _stopAutoScroll();
                                }
                                final selected =
                                    await textSelection.getSelectedText();
                                final clean = selected.trim();
                                if (clean.isNotEmpty) {
                                  _defineWord(clean);
                                }
                              } else {
                                if (widget.isReadingMode &&
                                    _isReadingModeInspectorOpen) {
                                  setState(() {
                                    _isReadingModeInspectorOpen = false;
                                  });
                                }
                              }
                            },
                          ),
                          onGeneralTap: (context, controller, details) {
                            if (widget.isReadingMode &&
                                details.type ==
                                    PdfViewerGeneralTapType.doubleTap) {
                              _exitReadingModeOnDoubleTap();
                              return true;
                            }

                            final hasSelection = _hasSelectedText ||
                                (_isReady &&
                                    _pdfController
                                        .textSelectionDelegate.hasSelectedText);

                            if (!widget.isReadingMode) {
                              // If we just exited reading mode via double tap, ignore trailing tap events
                              if (_lastExitReadingModeTime != null &&
                                  DateTime.now().difference(_lastExitReadingModeTime!) <
                                      const Duration(milliseconds: 600)) {
                                return true;
                              }

                              if (hasSelection) {
                                _hasSelectedText = false;
                                _pdfController.textSelectionDelegate
                                    .clearTextSelection();
                                return true;
                              } else {
                                if (details.type ==
                                    PdfViewerGeneralTapType.tap) {
                                  widget.onReadingModeChanged(true);
                                  return true;
                                }
                              }
                            } else {
                              if (hasSelection) {
                                if (details.type ==
                                    PdfViewerGeneralTapType.tap) {
                                  _hasSelectedText = false;
                                  _pdfController.textSelectionDelegate
                                    .clearTextSelection();
                                  setState(() {
                                    _isReadingModeInspectorOpen = false;
                                  });
                                  return true;
                                }
                              } else {
                                if (details.type ==
                                    PdfViewerGeneralTapType.tap) {
                                  setState(() {
                                    _showReadingModeMenus =
                                        !_showReadingModeMenus;
                                  });
                                  return true;
                                }
                              }
                            }
                            return false;
                          },
                          customizeContextMenuItems: (params, items) {
                            items.insert(
                              0,
                              ContextMenuButtonItem(
                                label: 'Define in Inspector',
                                onPressed: () async {
                                  final text = await params.textSelectionDelegate.getSelectedText();
                                  params.dismissContextMenu();
                                  if (text.trim().isNotEmpty) {
                                    _defineWord(text);
                                  }
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ),

                    // Right-side Dictionary Inspector Panel (Normal Mode)
                    if (!widget.isReadingMode && _isPanelOpen)
                      DesktopDictionaryPanel(
                        onClose: () {
                          setState(() {
                            _isPanelOpen = false;
                          });
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),

          // Reading Mode: Overlays shown when tapped once
          if (widget.isReadingMode && _showReadingModeMenus) ...[
            // Top Floating Header Overlay
            Positioned(
              top: 16,
              left: 24,
              right: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(color: Colors.black38, blurRadius: 16, offset: Offset(0, 6)),
                  ],
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
                      tooltip: 'Back to Library',
                      onPressed: () {
                        widget.onReadingModeChanged(false);
                        widget.onBack();
                      },
                    ),
                    const SizedBox(width: 8),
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
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Text(
                            'Reading Mode (Double-click or Esc to return to normal)',
                            style: TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white38),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(Icons.fullscreen_exit_rounded, size: 18),
                      label: const Text('Exit Reading Mode'),
                      onPressed: () => widget.onReadingModeChanged(false),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Floating Pagination Overlay
            Positioned(
              bottom: 20,
              left: 48,
              right: 48,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(color: Colors.black38, blurRadius: 16, offset: Offset(0, 6)),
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
                        fontWeight: FontWeight.bold,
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

          // Reading Mode: Sliding Dictionary Inspector Pane from right
          if (widget.isReadingMode)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              top: 0,
              bottom: 0,
              right: _isReadingModeInspectorOpen ? 0 : -370,
              width: 360,
              child: Material(
                elevation: 16,
                color: Colors.white,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: const BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color: AppColors.pepperRed,
                        width: 2,
                      ),
                    ),
                  ),
                  child: DesktopDictionaryPanel(
                    onClose: () {
                      setState(() {
                        _isReadingModeInspectorOpen = false;
                      });
                      _hasSelectedText = false;
                      _pdfController.textSelectionDelegate.clearTextSelection();
                    },
                  ),
                ),
              ),
            ),

          // Floating Auto-Scroll HUD Pill (Visible whenever auto-scrolling or in reading mode menus)
          if (_isAutoScrolling || (widget.isReadingMode && _showReadingModeMenus))
            Positioned(
              bottom: widget.isReadingMode && _showReadingModeMenus ? 80 : 28,
              right: widget.isReadingMode && _isReadingModeInspectorOpen ? 380 : 28,
              child: Material(
                elevation: 10,
                borderRadius: BorderRadius.circular(24),
                color: Colors.black.withValues(alpha: 0.88),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                        tooltip: _isAutoScrolling
                            ? 'Pause Auto-Scroll (Space)'
                            : 'Start Auto-Scroll (Space)',
                        onPressed: () => _toggleAutoScroll(),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_rounded, color: Colors.white70, size: 16),
                        tooltip: 'Slow Down (- or [)',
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
                            fontSize: 12,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_rounded, color: Colors.white70, size: 16),
                        tooltip: 'Speed Up (+ or ])',
                        onPressed: _increaseSpeed,
                      ),
                      if (_isAutoScrolling) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 16),
                          tooltip: 'Stop Auto-Scroll (Esc)',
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
