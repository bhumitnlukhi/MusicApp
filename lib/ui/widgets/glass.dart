import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'common.dart';
import 'motion.dart';

/// Screen background: the plain theme color with three very soft washes of
/// the ribbon colors. Painted once, never animated.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _WashPainter(p.isDark, MediaQuery.sizeOf(context)),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _WashPainter extends CustomPainter {
  const _WashPainter(this.dark, this.screen);

  final bool dark;

  /// The wash is laid out for the whole screen. Beside the side rail this
  /// box covers only the right part, and the colors still have to meet.
  final Size screen;

  @override
  void paint(Canvas canvas, Size box) {
    final size = Size(screen.width, box.height);
    canvas
      ..clipRect(Offset.zero & box)
      ..translate(box.width - screen.width, 0);
    void wash(Color color, double alpha, double x, double y) {
      final rect = Rect.fromCircle(
        center: Offset(size.width * x, size.height * y),
        radius: size.longestSide * 0.45,
      );
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }

    wash(AppColors.ribbon[0], dark ? 0.10 : 0.12, 0.16, 0.18);
    wash(AppColors.ribbon[1], dark ? 0.08 : 0.10, 0.86, 0.32);
    wash(AppColors.ribbon[3], dark ? 0.10 : 0.10, 0.26, 0.74);
  }

  @override
  bool shouldRepaint(_WashPainter old) =>
      old.dark != dark || old.screen != screen;
}

/// Translucent card. It has no live blur, so lists of these stay cheap. Use
/// [GlassBar] for the few surfaces that float over scrolling content.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 16,
    this.selected = false,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Draws the accent outline. Also show a check mark: color alone is not
  /// enough.
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: selected
            ? Color.alphaBlend(p.accent.withValues(alpha: 0.12), p.glass)
            : p.glass,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: selected ? p.accentText : p.glassBorder,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Padding(padding: padding, child: child),
      ),
    );
    if (onTap == null && onLongPress == null) return card;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      tilt: 0,
      scale: 0.98,
      child: card,
    );
  }
}

/// Frosted surface with a real background blur. Only for the navigation bar
/// and the mini player: every live blur costs a full pass per frame.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.child, this.radius = 28});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.35 : 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: shape,
              border: Border.all(color: p.glassBorder),
            ),
            child: ColoredBox(
              // Opaque enough to keep text readable over any cover.
              color: (p.isDark ? p.raised : p.surface).withValues(alpha: 0.82),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades scrolling content out behind floating bottom bars, so no stray text
/// shows between them. Also keeps very large text from filling small bars.
class BottomBarArea extends StatelessWidget {
  const BottomBarArea({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bg = context.palette.bg;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bg.withValues(alpha: 0), bg.withValues(alpha: 0.96)],
          stops: const [0, 0.45],
        ),
      ),
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: child,
        ),
      ),
    );
  }
}

/// Round 48 dp icon button on glass. [filled] is for the one main action.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton(
    this.icon, {
    super.key,
    required this.onTap,
    required this.tooltip,
    this.filled = false,
    this.size = 48,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onTap;

  /// Also the screen reader label.
  final String tooltip;
  final bool filled;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      iconSize: 22,
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        backgroundColor: filled ? p.accent : p.glass,
        foregroundColor: filled ? p.onAccent : (color ?? p.fg),
        side: filled ? null : BorderSide(color: p.glassBorder),
        shape: const CircleBorder(),
      ),
      icon: Icon(icon),
    );
  }
}

/// Opens a bottom sheet in the app style: drag handle, title, close button,
/// then [builder]. Scrolls when the content is taller than the screen.
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  Widget? trailing,
  required WidgetBuilder builder,
}) {
  // Keeps the theme of the screen that opened the sheet.
  final theme = Theme.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.sheetColor(context.palette),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => Theme(
      data: theme,
      child: Builder(
        builder: (context) {
          final p = context.palette;
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: FitScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: AppText.display(22, color: p.fg),
                            ),
                          ),
                        ),
                        ?trailing,
                        const SizedBox(width: 8),
                        GlassIconButton(
                          Icons.close_rounded,
                          tooltip: 'Close',
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    if (subtitle != null)
                      Text(subtitle, style: AppText.ui(14, color: p.muted)),
                    const SizedBox(height: 16),
                    builder(context),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
