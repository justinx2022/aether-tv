import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// The single D-pad focus primitive used across the whole app.
///
/// Netflix-style rules baked in:
/// - Focused element scales up slightly and gets an accent ring (visible at
///   10 feet).
/// - Activation is a plain onTap: works for D-pad OK/Enter (Flutter maps
///   DPAD_CENTER to tap on the focused node) AND for mouse/touch, one code
///   path for all inputs.
/// - Every focusable requests focus only when it doesn't already have it,
///   avoiding rebuild storms while traversing.
class TvFocusable extends StatefulWidget {
  const TvFocusable({
    super.key,
    required this.child,
    required this.onSelect,
    this.autofocus = false,
    this.requestFocusNode,
    this.borderRadius = 12,
    this.scale = 1.06,
  });

  final Widget child;
  final VoidCallback onSelect;
  final bool autofocus;
  final FocusNode? requestFocusNode;
  final double borderRadius;
  final double scale;

  @override
  State<TvFocusable> createState() => _TvFocusableState();
}

class _TvFocusableState extends State<TvFocusable> {
  late final FocusNode _node =
      widget.requestFocusNode ?? FocusNode(debugLabel: 'TvFocusable');
  bool _ownsNode = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _ownsNode = widget.requestFocusNode == null;
  }

  @override
  void dispose() {
    if (_ownsNode) _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => _focused = f),
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent || event is KeyRepeatEvent) {
          final k = event.logicalKey;
          if (k == LogicalKeyboardKey.enter ||
              k == LogicalKeyboardKey.numpadEnter ||
              k == LogicalKeyboardKey.select ||
              k == LogicalKeyboardKey.gameButtonA ||
              k == LogicalKeyboardKey.space) {
            widget.onSelect();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedScale(
          scale: _focused ? widget.scale : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(
                color: _focused ? TvTheme.accentHi : Colors.transparent,
                width: 3,
              ),
              boxShadow: _focused
                  ? [
                      BoxShadow(
                        color: TvTheme.accent.withValues(alpha: 0.35),
                        blurRadius: 18,
                      ),
                    ]
                  : const [],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
