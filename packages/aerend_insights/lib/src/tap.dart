import 'package:flutter/widgets.dart';

import 'insights.dart';

/// Gives a pressable card or button its stable element key (spec §3.5). The tap event sends the key, never a
/// coordinate — except on the five tap-map screens of Ærend Kunde (home, store, product, cart, checkout), where
/// [withPosition] adds the position as two numbers from 0 to 1. It listens only: the child's own gestures are untouched.
class InsightsTap extends StatefulWidget {
  const InsightsTap({super.key, required this.element, required this.child, this.withPosition = false});

  final String element;
  final bool withPosition;
  final Widget child;

  @override
  State<InsightsTap> createState() => _InsightsTapState();
}

class _InsightsTapState extends State<InsightsTap> {
  Offset? _down;
  DateTime? _at;

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (PointerDownEvent e) {
          _down = e.position;
          _at = DateTime.now();
        },
        onPointerUp: (PointerUpEvent e) {
          final Offset? d = _down;
          final DateTime? at = _at;
          _down = null;
          if (d == null || at == null) return;
          // A tap, not a scroll or a long press.
          if ((e.position - d).distance > 18 || DateTime.now().difference(at).inMilliseconds > 600) return;
          if (!widget.withPosition) {
            Insights.i.tap(widget.element);
            return;
          }
          final Size s = MediaQuery.maybeSizeOf(context) ?? Size.zero;
          Insights.i.tap(widget.element, x: s.width > 0 ? e.position.dx / s.width : null, y: s.height > 0 ? e.position.dy / s.height : null);
        },
        child: widget.child,
      );
}
