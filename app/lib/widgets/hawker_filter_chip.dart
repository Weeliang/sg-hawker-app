import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _kAccent = Color(0xFFFF6B35);
const _kAccentSplash = Color(0x33FF6B35);

// ─────────────────────────────────────────────────────────────────────────────
// HawkerFilterChip — toggleable filter chip (SAFE A / B / C / SB)
//
// Colors pulled from colorScheme so light/dark mode are automatic:
//   unselected → scheme.surface bg, scheme.onSurface text, scheme.outline border
//   selected   → orange bg, white text, orange border
// ─────────────────────────────────────────────────────────────────────────────
class HawkerFilterChip extends StatefulWidget {
  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  const HawkerFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  State<HawkerFilterChip> createState() => _HawkerFilterChipState();
}

class _HawkerFilterChipState extends State<HawkerFilterChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 80),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: Curves.easeIn,
        reverseCurve: Curves.elasticOut,
      ),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    final cs = Theme.of(context).colorScheme;

    final bg = sel ? _kAccent : cs.surface;
    final border = sel ? _kAccent : cs.outline;
    final textColor = sel ? Colors.white : cs.onSurface;

    return Listener(
      onPointerDown: (_) => _ctrl.forward(),
      onPointerUp: (_) => _ctrl.reverse(),
      onPointerCancel: (_) => _ctrl.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border, width: 1.5),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                widget.onSelected(!widget.selected);
              },
              splashColor: _kAccentSplash,
              highlightColor: _kAccentSplash,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (sel) ...[
                      Icon(Icons.check, size: 13, color: textColor),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// HawkerDropChip — action chip with active visual state (Cuisine picker)
// ─────────────────────────────────────────────────────────────────────────────
class HawkerDropChip extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const HawkerDropChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  State<HawkerDropChip> createState() => _HawkerDropChipState();
}

class _HawkerDropChipState extends State<HawkerDropChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 80),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: Curves.easeIn,
        reverseCurve: Curves.elasticOut,
      ),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final cs = Theme.of(context).colorScheme;

    final bg = active ? _kAccent : cs.surface;
    final border = active ? _kAccent : cs.outline;
    final textColor = active ? Colors.white : cs.onSurface;

    return Listener(
      onPointerDown: (_) => _ctrl.forward(),
      onPointerUp: (_) => _ctrl.reverse(),
      onPointerCancel: (_) => _ctrl.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border, width: 1.5),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                widget.onTap();
              },
              splashColor: _kAccentSplash,
              highlightColor: _kAccentSplash,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.restaurant_menu, size: 14, color: textColor),
                    const SizedBox(width: 6),
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.keyboard_arrow_down, size: 14, color: textColor),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
