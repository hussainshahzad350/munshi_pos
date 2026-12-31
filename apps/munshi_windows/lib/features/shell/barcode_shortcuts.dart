import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Detects rapid, Enter-terminated USB HID barcode wedge keystroke bursts
/// without interfering with normal human typing inside text fields.
class BarcodeWedgeBuffer {
  final int maxInterKeyMs;
  final int minLength;
  final int Function() nowMs;

  final StringBuffer _buffer = StringBuffer();
  int? _lastKeyMs;

  BarcodeWedgeBuffer({
    this.maxInterKeyMs = 60,
    this.minLength = 4,
    int Function()? nowMs,
  }) : nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  void clear() {
    _buffer.clear();
    _lastKeyMs = null;
  }

  /// Processes a single key down event.
  ///
  /// Returns the decoded barcode string when a valid rapid burst ends with
  /// Enter/NumpadEnter, or `null` otherwise.
  String? handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return null;
    final key = event.logicalKey;
    final ts = nowMs();

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final elapsed = _lastKeyMs == null ? null : ts - _lastKeyMs!;
      final raw = _buffer.toString().trim();
      clear();
      if (raw.length >= minLength &&
          elapsed != null &&
          elapsed <= maxInterKeyMs) {
        return raw;
      }
      return null;
    }

    final char = event.character;
    if (char == null || char.length != 1) {
      clear();
      return null;
    }
    final code = char.codeUnitAt(0);
    if (code < 0x20 || code > 0x7E) {
      clear();
      return null;
    }

    if (_lastKeyMs != null && (ts - _lastKeyMs!) > maxInterKeyMs) {
      _buffer.clear();
    }
    _buffer.write(char);
    _lastKeyMs = ts;
    return null;
  }
}

/// Returns true when focus is currently inside an editable text field so
/// printable shortcut characters are never stolen from user input.
bool isEditableTextFocused() {
  final focus = FocusManager.instance.primaryFocus;
  final ctx = focus?.context;
  if (ctx == null) return false;
  if (ctx.widget is EditableText) return true;
  return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Global desktop shortcut wrapper for Munshi POS (F1–F9 navigation + optional
/// USB HID barcode wedge capture when not typing inside a text field).
class DesktopShortcutHost extends StatefulWidget {
  final Widget child;
  final Map<LogicalKeyboardKey, VoidCallback> functionKeyActions;
  final VoidCallback? onFocusScan;
  final ValueChanged<String>? onBarcodeScanned;

  const DesktopShortcutHost({
    super.key,
    required this.child,
    this.functionKeyActions = const {},
    this.onFocusScan,
    this.onBarcodeScanned,
  });

  @override
  State<DesktopShortcutHost> createState() => _DesktopShortcutHostState();
}

class _DesktopShortcutHostState extends State<DesktopShortcutHost> {
  final BarcodeWedgeBuffer _wedge = BarcodeWedgeBuffer();

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    // Ctrl+B jumps focus straight to the barcode scan field even inside forms.
    final isCtrlB =
        event.logicalKey == LogicalKeyboardKey.keyB &&
        HardwareKeyboard.instance.isControlPressed;
    if (isCtrlB && widget.onFocusScan != null) {
      widget.onFocusScan!();
      return KeyEventResult.handled;
    }

    // Never hijack normal typing, Enter presses, or unsaved forms inside text fields.
    if (isEditableTextFocused()) {
      _wedge.clear();
      return KeyEventResult.ignored;
    }

    final fnAction = widget.functionKeyActions[event.logicalKey];
    if (fnAction != null) {
      fnAction();
      return KeyEventResult.handled;
    }

    if (widget.onBarcodeScanned != null) {
      final scanned = _wedge.handleKeyEvent(event);
      if (scanned != null) {
        widget.onBarcodeScanned!(scanned);
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    key: const ValueKey('desktop-shortcut-host'),
    autofocus: true,
    onKeyEvent: _handleKey,
    child: widget.child,
  );
}
