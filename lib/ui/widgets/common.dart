import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'glass.dart';
import 'motion.dart';

/// Cover art / artist photo with a flat placeholder while loading.
class Artwork extends StatelessWidget {
  const Artwork({
    super.key,
    required this.url,
    this.size,
    this.radius = 8,
    this.circle = false,
    this.icon = Icons.music_note_rounded,
  });

  final String url;

  /// Null = fill the parent's constraints.
  final double? size;
  final double radius;
  final bool circle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final placeholder = Container(
      color: p.raised,
      alignment: Alignment.center,
      child: Icon(icon, color: p.muted, size: (size ?? 48) * 0.4),
    );
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final targetWidth = ((size ?? 320) * dpr).round().clamp(96, 640);
    Widget image = url.isEmpty
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            memCacheWidth: targetWidth,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
            fadeInDuration: const Duration(milliseconds: 200),
          );
    image = circle
        ? ClipOval(child: image)
        : ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
    return SizedBox(width: size, height: size, child: image);
  }
}

/// Screen and page title.
class DisplayTitle extends StatelessWidget {
  const DisplayTitle(
    this.text, {
    super.key,
    this.size = 28,
    this.color,
    this.maxLines,
  });

  final String text;
  final double size;
  final Color? color;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: AppText.display(size, color: color ?? context.palette.fg),
    ),
  );
}

/// Top of every screen: optional back button, title, then round actions.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          if (onBack != null) ...[
            GlassIconButton(
              Icons.chevron_left_rounded,
              tooltip: 'Back',
              onTap: onBack,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DisplayTitle(title, maxLines: 2),
                if (subtitle != null)
                  Text(subtitle!, style: AppText.ui(14, color: p.muted)),
              ],
            ),
          ),
          for (final action in actions) ...[const SizedBox(width: 8), action],
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.onSeeAll});

  final String title;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(child: DisplayTitle(title, size: 18, maxLines: 2)),
            if (onSeeAll != null)
              TextButton(onPressed: onSeeAll, child: const Text('See all')),
          ],
        ),
      ),
    );
  }
}

/// One choice chip, 48 high. Selected chips get an outline and a check mark.
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = selected ? p.accentText : p.fg;
    final leading = selected ? Icons.check_rounded : icon;
    return Semantics(
      button: true,
      selected: selected,
      child: GlassCard(
        radius: 24,
        selected: selected,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                Icon(leading, size: 18, color: color),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  style: AppText.ui(14, weight: FontWeight.w600, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal filter chips.
class PillTabs extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onChanged,
  });

  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      spacing: 8,
      children: [
        for (var i = 0; i < tabs.length; i++)
          GlassChip(
            label: tabs[i],
            selected: i == selected,
            onTap: () => onChanged(i),
          ),
      ],
    ),
  );
}

/// Round orange play/pause button for cards and headers.
class RoundPlayButton extends StatelessWidget {
  const RoundPlayButton({
    super.key,
    required this.onTap,
    this.size = 48,
    this.playing = false,
  });

  final VoidCallback? onTap;
  final double size;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: playing ? 'Pause' : 'Play',
      child: Pressable(
        onTap: onTap,
        scale: 0.9,
        tilt: 0,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
          child: Center(
            child: PlayPauseIcon(
              playing: playing,
              color: p.onAccent,
              size: size * 0.5,
            ),
          ),
        ),
      ),
    );
  }
}

/// Plain icon button with a full 48 dp touch area.
class IconBtn extends StatelessWidget {
  const IconBtn(
    this.icon, {
    super.key,
    required this.onTap,
    this.size = 22,
    this.color,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon, size: size, color: color ?? context.palette.fg),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.height = 160});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: const Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Entrance(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 36, color: p.muted),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.display(18, color: p.fg),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: AppText.ui(15, color: p.muted),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
    // In a box of fixed height (an empty tab, a short screen), scroll
    // instead of overflowing.
    return LayoutBuilder(
      builder: (context, constraints) => constraints.hasBoundedHeight
          ? SingleChildScrollView(
              child: SizedBox(width: constraints.maxWidth, child: content),
            )
          : content,
    );
  }
}

/// Scroll view that only takes drags when its content does not fit. Lists in
/// this app always scroll, which would block "drag down to close".
class FitScrollView extends StatelessWidget {
  const FitScrollView({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: const MaterialScrollBehavior(),
    child: SingleChildScrollView(
      primary: false,
      physics: const ClampingScrollPhysics(),
      padding: padding,
      child: child,
    ),
  );
}

/// Runs [load] once and shows loading / error-with-retry / data states.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({
    super.key,
    required this.load,
    required this.builder,
    this.loading,
  });

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? loading;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  late Future<T> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snap) {
        // While a retry runs, the snapshot still carries the old error.
        if (snap.hasError && snap.connectionState == ConnectionState.done) {
          return MessageView(
            icon: Icons.wifi_off_rounded,
            title: "Couldn't load this",
            subtitle: 'Check your connection and try again.',
            actionLabel: 'Try again',
            onAction: () => setState(() {
              _future = widget.load();
            }),
          );
        }
        if (!snap.hasData) return widget.loading ?? const LoadingView();
        return widget.builder(context, snap.data as T);
      },
    );
  }
}

String formatDuration(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// 1234567 → "1.2M".
String formatCount(int n) {
  if (n >= 1000000000) return '${(n / 1e9).toStringAsFixed(1)}B';
  if (n >= 1000000) return '${(n / 1e6).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1e3).toStringAsFixed(1)}K';
  return '$n';
}

/// Short message at the bottom. Pass [onUndo] after removing something.
void showSnack(BuildContext context, String message, {VoidCallback? onUndo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: Duration(seconds: onUndo == null ? 2 : 5),
        persist: false,
        action: onUndo == null
            ? null
            : SnackBarAction(label: 'Undo', onPressed: onUndo),
      ),
    );
}
