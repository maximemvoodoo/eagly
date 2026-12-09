import 'package:flutter/material.dart';

/// A draggable vertical divider between two side-by-side areas: a hairline
/// that thickens and takes the accent while hovered. [onDrag] gets each
/// horizontal move in logical pixels; the caller resizes.
class const SplitHandle({super.key, required final ValueChanged<double> onDrag})
    extends StatefulWidget {
  /// The width the handle takes in its row.
  static const double width = 7;

  @override
  State<SplitHandle> createState() => _SplitHandleState();
}

class _SplitHandleState extends State<SplitHandle> {
  bool _active = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _active = true),
      onExit: (_) => setState(() => _active = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => widget.onDrag(details.delta.dx),
        child: SizedBox(
          width: SplitHandle.width,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: _active ? 3 : 1,
              color: _active ? cs.primary : cs.outlineVariant,
            ),
          ),
        ),
      ),
    );
  }
}
