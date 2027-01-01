import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models.dart';
import '../../recommendation/controller.dart';
import '../../state/home_controller.dart';
import '../../state/player_controller.dart';
import '../navigation.dart';
import '../voice/voice_button.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/mini_player.dart';
import '../widgets/motion.dart';
import 'discover_screen.dart';
import 'library_screen.dart';
import 'search_screen.dart';

/// The three tabs: Home, Search, Library. Each tab keeps its scroll state (IndexedStack),
/// and the nav bar takes the current tab's light/dark theme.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  final _searchFocus = FocusNode();
  // Keeps the tabs' state when the layout switches between bar and rail.
  final _tabsKey = GlobalKey();
  StreamSubscription<String>? _errorSub;
  StreamSubscription<Track>? _skipSub;

  @override
  void initState() {
    super.initState();
    _errorSub = context.read<PlayerController>().errors.listen((message) {
      if (mounted) showSnack(context, message);
    });
    _skipSub = context.read<RecommendationController>().earlySkipEvents.listen((
      track,
    ) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Skipped "${track.title}"'),
          action: SnackBarAction(
            label: 'Less like this',
            onPressed: () {
              context.read<RecommendationController>().lessLikeThis(track);
            },
          ),
          duration: const Duration(seconds: 4),
          persist: false,
        ),
      );
    });
    shellTabRequest.addListener(_onTabRequest);
    // Bind autoplay even before the user opens For You.
    context.read<RecommendationController>();
  }

  @override
  void dispose() {
    _errorSub?.cancel();
    _skipSub?.cancel();
    shellTabRequest.removeListener(_onTabRequest);
    _searchFocus.dispose();
    super.dispose();
  }

  void _onTabRequest() {
    final tab = shellTabRequest.value;
    if (tab == null || !mounted) return;
    shellTabRequest.value = null;
    _select(tab.index);
    // A search with its words already given needs no keyboard.
    if (tab != ShellTab.search || searchQueryRequest.value != null) return;
    // The tab can only take focus once it is the visible one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _select(int i) {
    if (i != ShellTab.search.index) _searchFocus.unfocus();
    if (_tab == i && i == ShellTab.home.index) {
      context.read<HomeController>().setSelection('All');
    }
    setState(() => _tab = i);
  }

  void _openDeviceSongs() {
    LibraryScreen.deviceTabRequest.value++;
    _select(ShellTab.library.index);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 600;

    final tabs = _TabStack(
      key: _tabsKey,
      index: _tab,
      children: [
        DiscoverScreen(onOpenDeviceSongs: _openDeviceSongs),
        SearchScreen(focusNode: _searchFocus),
        const LibraryScreen(),
      ],
    );

    // extendBody lets content scroll behind the glass, and gives the tabs a
    // bottom padding that covers the mini player and the bar.
    final scaffold = Scaffold(
      extendBody: true,
      body: tabs,
      bottomNavigationBar: BottomBarArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            if (!isWide) _BottomNav(selected: _tab, onSelect: _select),
          ],
        ),
      ),
    );

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: ThemedScreen(
        child: Builder(
          builder: (context) => isWide
              // The rail sits outside the Scaffold, so snack bars and the
              // mini player stay to its right.
              ? Material(
                  color: context.palette.bg,
                  child: AppBackdrop(
                    child: Row(
                      children: [
                        _SideNavRail(selected: _tab, onSelect: _select),
                        Expanded(
                          child: MediaQuery.removePadding(
                            context: context,
                            removeLeft: true,
                            child: scaffold,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : scaffold,
        ),
      ),
    );
  }
}

/// Like an [IndexedStack] (every tab keeps its state), but the incoming tab
/// fades in while rising slightly forward in depth.
class _TabStack extends StatelessWidget {
  const _TabStack({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          _TabPage(key: ValueKey(i), active: i == index, child: children[i]),
      ],
    );
  }
}

class _TabPage extends StatefulWidget {
  const _TabPage({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<_TabPage>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: widget.active ? 1 : 0,
  );

  @override
  void didUpdateWidget(_TabPage old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active) {
      widget.active
          ? _c.forward(from: 0)
          : _c.animateBack(0, duration: Motion.fast);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !widget.active,
      child: ExcludeFocus(
        excluding: !widget.active,
        child: TickerMode(
          enabled: widget.active,
          child: AnimatedBuilder(
            animation: _c,
            // Tab switches only fade/move this cached layer.
            child: RepaintBoundary(child: widget.child),
            builder: (context, child) {
              final t = Curves.easeOutCubic.transform(_c.value);
              // Hidden tabs are neither painted nor visible to semantics.
              // A short fade and rise. A perspective scale here repaints the
              // whole tab on every frame of the switch.
              return Visibility(
                visible: _c.value > 0,
                maintainState: true,
                maintainAnimation: true,
                maintainSize: true,
                child: Opacity(
                  opacity: _c.value,
                  child: Transform.translate(
                    offset: Offset(0, (1 - t) * 12),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

const _navItems = [
  (Icons.home_outlined, Icons.home_rounded, 'Home'),
  (Icons.search_rounded, Icons.search_rounded, 'Search'),
  (Icons.library_music_outlined, Icons.library_music_rounded, 'Library'),
];

/// Floating glass bar across the bottom.
class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final bar = GlassBar(
      child: Row(
        children: [
          for (var i = 0; i < _navItems.length; i++)
            Expanded(
              child: _NavItem(
                index: i,
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
            ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: voiceSupported(context)
          ? Row(
              children: [
                Expanded(child: bar),
                const SizedBox(width: 8),
                const VoiceButton(blurred: true),
              ],
            )
          : bar,
    );
  }
}

/// One destination: icon over label. The selected one has a filled icon and a
/// heavier label besides the accent color.
class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.index,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (icon, selectedIcon, label) = _navItems[index];
    final color = selected ? p.accentText : p.muted;
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        onTap: onTap,
        scale: 0.9,
        tilt: 0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 58, minWidth: 64),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 6),
              Icon(selected ? selectedIcon : icon, size: 24, color: color),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.ui(
                  13,
                  weight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

/// The same destinations as a floating glass column on wide screens.
class _SideNavRail extends StatelessWidget {
  const _SideNavRail({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => SafeArea(
    right: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
      child: GlassBar(
        child: IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 88,
              minHeight: double.infinity,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _navItems.length; i++)
                          _NavItem(
                            index: i,
                            selected: i == selected,
                            onTap: () => onSelect(i),
                          ),
                      ],
                    ),
                  ),
                ),
                if (voiceSupported(context))
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Center(child: VoiceButton()),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
