import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/repositories/app_providers.dart';

class _NavItem {
  final String route;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _NavItem({
    required this.route,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

class SaasShell extends ConsumerStatefulWidget {
  final String currentLocation;
  final Widget child;

  const SaasShell({
    super.key,
    required this.currentLocation,
    required this.child,
  });

  @override
  ConsumerState<SaasShell> createState() => _SaasShellState();
}

class _SaasShellState extends ConsumerState<SaasShell> {
  bool _sidebarExpanded = true;

  static const _items = [
    _NavItem(
      route: '/dashboard',
      label: 'Dashboard',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
    ),
    _NavItem(
      route: '/subjects',
      label: 'Subjects',
      icon: Icons.menu_book_outlined,
      selectedIcon: Icons.menu_book,
    ),
    _NavItem(
      route: '/classroom',
      label: 'AI Classroom',
      icon: Icons.smart_toy_outlined,
      selectedIcon: Icons.smart_toy,
    ),
    _NavItem(
      route: '/materials',
      label: 'Materials',
      icon: Icons.folder_copy_outlined,
      selectedIcon: Icons.folder_copy,
    ),
    _NavItem(
      route: '/quizzes',
      label: 'Quizzes',
      icon: Icons.quiz_outlined,
      selectedIcon: Icons.quiz,
    ),
    _NavItem(
      route: '/progress',
      label: 'Progress',
      icon: Icons.insights_outlined,
      selectedIcon: Icons.insights,
    ),
    _NavItem(
      route: '/settings',
      label: 'Settings',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
    ),
  ];

  int _selectedIndexForLocation(String loc) {
    if (loc.startsWith('/classroom')) return 2;
    for (int i = 0; i < _items.length; i++) {
      if (loc.startsWith(_items[i].route)) return i;
    }
    return 0;
  }

  String _breadcrumbForLocation(String loc) {
    final activeLesson = ref.watch(activeLessonProvider).lesson;
    if (loc.startsWith('/classroom')) {
      return activeLesson != null
          ? 'Classroom • ${activeLesson.title}'
          : 'AI Teacher Classroom';
    }
    final idx = _selectedIndexForLocation(loc);
    return _items[idx].label;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = ref.watch(authProvider);
    final healthAsync = ref.watch(backendHealthProvider);
    final themeMode = ref.watch(themeModeProvider);
    final activeLesson = ref.watch(activeLessonProvider).lesson;
    final selectedIdx = _selectedIndexForLocation(widget.currentLocation);

    final topBar = Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.28)),
        ),
      ),
      child: Row(
        children: [
          if (MediaQuery.of(context).size.width >= 1060)
            IconButton(
              tooltip: _sidebarExpanded ? 'Collapse Sidebar' : 'Expand Sidebar',
              onPressed: () => setState(() => _sidebarExpanded = !_sidebarExpanded),
              icon: Icon(_sidebarExpanded ? Icons.menu_open : Icons.menu),
            ),
          Expanded(
            child: Text(
              _breadcrumbForLocation(widget.currentLocation),
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Live backend connection badge
          healthAsync.when(
            loading: () => const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            error: (_, _) => Tooltip(
              message: 'Backend disconnected. Click to retry.',
              child: ActionChip(
                avatar: const Icon(Icons.cloud_off, size: 15, color: Colors.red),
                label: const Text('Offline', style: TextStyle(fontSize: 12)),
                onPressed: () => ref.invalidate(backendHealthProvider),
                visualDensity: VisualDensity.compact,
              ),
            ),
            data: (h) {
              final isDemo = h['demo_mode'] == true;
              return Tooltip(
                message: 'API Connected (${h['ai_provider']})',
                child: Chip(
                  avatar: const Icon(Icons.circle, size: 10, color: Colors.green),
                  label: Text(
                    isDemo ? 'Demo AI' : '${h['ai_provider']}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: themeMode == ThemeMode.dark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            onPressed: () => ref
                .read(themeModeProvider.notifier)
                .setThemeMode(themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark),
            icon: Icon(
              themeMode == ThemeMode.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 20,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Account Menu',
            onSelected: (val) {
              if (val == 'settings') context.go('/settings');
              if (val == 'logout') ref.read(authProvider.notifier).logout();
            },
            itemBuilder: (_) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Text(auth.user?.email ?? 'Student'),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'settings',
                child: ListTile(
                  leading: Icon(Icons.settings_outlined),
                  title: Text('Profile & Settings'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: ListTile(
                  leading: Icon(Icons.logout),
                  title: Text('Sign Out'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Text(
                      (auth.user?.fullName.isNotEmpty == true
                              ? auth.user!.fullName[0]
                              : 'S')
                          .toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  if (MediaQuery.of(context).size.width >= 900) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(
                        auth.user?.fullName ?? 'Student',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 18),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;

        // Desktop SaaS Collapsible Sidebar (>= 1060px)
        if (width >= 1060) {
          final railWidth = _sidebarExpanded ? 228.0 : 74.0;
          return Scaffold(
            body: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: railWidth,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    border: Border(
                      right: BorderSide(color: theme.dividerColor.withValues(alpha: 0.28)),
                    ),
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 56,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisAlignment: _sidebarExpanded
                                ? MainAxisAlignment.start
                                : MainAxisAlignment.center,
                            children: [
                              CircleAvatar(
                                radius: 17,
                                backgroundColor: theme.colorScheme.primary,
                                child: const Icon(Icons.school, color: Colors.white, size: 18),
                              ),
                              if (_sidebarExpanded) ...[
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'AI Teacher',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          children: [
                            for (int i = 0; i < _items.length; i++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Tooltip(
                                  message: _sidebarExpanded ? '' : _items[i].label,
                                  child: ListTile(
                                    selected: selectedIdx == i,
                                    selectedTileColor:
                                        theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: _sidebarExpanded ? 12 : 0,
                                    ),
                                    leading: _sidebarExpanded
                                        ? Icon(selectedIdx == i
                                            ? _items[i].selectedIcon
                                            : _items[i].icon)
                                        : Center(
                                            child: Icon(selectedIdx == i
                                                ? _items[i].selectedIcon
                                                : _items[i].icon),
                                          ),
                                    title: _sidebarExpanded ? Text(_items[i].label) : null,
                                    onTap: () {
                                      final item = _items[i];
                                      if (item.route == '/classroom' && activeLesson != null) {
                                        context.go('/classroom/${activeLesson.id}');
                                      } else {
                                        context.go(item.route);
                                      }
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      topBar,
                      Expanded(child: widget.child),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        // Tablet Compact NavigationRail (768..1059px)
        if (width >= 768) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: selectedIdx,
                  onDestinationSelected: (i) {
                    final item = _items[i];
                    if (item.route == '/classroom' && activeLesson != null) {
                      context.go('/classroom/${activeLesson.id}');
                    } else {
                      context.go(item.route);
                    }
                  },
                  labelType: NavigationRailLabelType.selected,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: CircleAvatar(
                      backgroundColor: theme.colorScheme.primary,
                      child: const Icon(Icons.school, color: Colors.white, size: 18),
                    ),
                  ),
                  destinations: _items
                      .map(
                        (item) => NavigationRailDestination(
                          icon: Icon(item.icon),
                          selectedIcon: Icon(item.selectedIcon),
                          label: Text(item.label),
                        ),
                      )
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Column(
                    children: [
                      topBar,
                      Expanded(child: widget.child),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        // Mobile Layout (< 768px)
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                topBar,
                Expanded(child: widget.child),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: selectedIdx > 4 ? 0 : selectedIdx,
            onDestinationSelected: (i) {
              final item = _items[i];
              if (item.route == '/classroom' && activeLesson != null) {
                context.go('/classroom/${activeLesson.id}');
              } else {
                context.go(item.route);
              }
            },
            destinations: const [
              NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'Subjects'),
              NavigationDestination(icon: Icon(Icons.smart_toy_outlined), label: 'Teacher'),
              NavigationDestination(icon: Icon(Icons.folder_copy_outlined), label: 'PDFs'),
              NavigationDestination(icon: Icon(Icons.quiz_outlined), label: 'Quiz'),
            ],
          ),
        );
      },
    );
  }
}
