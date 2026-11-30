import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth_provider.dart';
import '../theme/app_theme.dart';

const double kDesktopBreakpoint = 900.0;

class FitBrotherBrandLogo extends StatelessWidget {
  final bool compact;
  final bool lightOnDark;

  const FitBrotherBrandLogo({
    super.key,
    this.compact = false,
    this.lightOnDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.fitColors;
    final textColor =
        lightOnDark ? colors.sidebarForeground : colors.textPrimary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 32 : 38,
          height: compact ? 32 : 38,
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.fitness_center,
            color: colors.onAccent,
            size: compact ? 18 : 22,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Fit Brother',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 16 : 18,
                  letterSpacing: -0.3,
                ),
              ),
              if (!compact)
                Text(
                  'PERFORMANCE STUDIO',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: lightOnDark
                        ? colors.accent
                        : colors.accentText,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class ThemeModeToggleButton extends ConsumerWidget {
  final bool onSidebar;

  const ThemeModeToggleButton({super.key, this.onSidebar = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;
    final colors = context.fitColors;

    return IconButton(
      key: const Key('theme_toggle_button'),
      tooltip: isDark ? 'Mudar para modo claro' : 'Mudar para modo escuro',
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        color: onSidebar ? colors.sidebarForeground : colors.textPrimary,
      ),
      onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
    );
  }
}

class _TrainerNavItem {
  final String label;
  final IconData icon;
  final String route;
  final bool isPush;

  const _TrainerNavItem({
    required this.label,
    required this.icon,
    required this.route,
    this.isPush = true,
  });
}

const _trainerNavItems = <_TrainerNavItem>[
  _TrainerNavItem(
    label: 'Painel',
    icon: Icons.dashboard_outlined,
    route: '/dashboard',
    isPush: false,
  ),
  _TrainerNavItem(
    label: 'Workout Builder',
    icon: Icons.layers_outlined,
    route: '/workout-builder',
  ),
  _TrainerNavItem(
    label: 'Planos Legados',
    icon: Icons.assignment_outlined,
    route: '/workouts',
  ),
  _TrainerNavItem(
    label: 'Biblioteca',
    icon: Icons.menu_book_outlined,
    route: '/catalog',
  ),
  _TrainerNavItem(
    label: 'Novo Aluno',
    icon: Icons.person_add_outlined,
    route: '/students/create',
  ),
  _TrainerNavItem(
    label: 'Segurança MFA',
    icon: Icons.security_outlined,
    route: '/settings/security',
  ),
  _TrainerNavItem(
    label: 'Privacidade & LGPD',
    icon: Icons.privacy_tip_outlined,
    route: '/privacy',
  ),
];

/// Shell responsivo especializado para Personal Trainer:
/// - Desktop (>= 900px): Sidebar grafite persistente com destaque verde-lima.
/// - Mobile (< 900px): AppBar + Drawer responsivo.
class TrainerScaffold extends ConsumerWidget {
  final String title;
  final String activeRoute;
  final Widget body;
  final Widget? floatingActionButton;
  final List<Widget> actions;
  final bool showBackOnMobile;

  const TrainerScaffold({
    super.key,
    required this.title,
    required this.activeRoute,
    required this.body,
    this.floatingActionButton,
    this.actions = const [],
    this.showBackOnMobile = false,
  });

  void _navigate(BuildContext context, _TrainerNavItem item, {bool closeDrawer = false}) {
    if (closeDrawer) {
      Navigator.of(context).pop();
    }
    if (item.route == activeRoute) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    if (!item.isPush || item.route == '/dashboard') {
      router.go(item.route);
    } else {
      router.push(item.route);
    }
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    await ref.read(authProvider.notifier).logout();
    if (!context.mounted) return;
    GoRouter.maybeOf(context)?.go('/login');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.fitColors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= kDesktopBreakpoint;

        if (!isDesktop) {
          return Scaffold(
            backgroundColor: colors.background,
            appBar: AppBar(
              title: Text(title),
              leading: showBackOnMobile && Navigator.of(context).canPop()
                  ? const BackButton()
                  : null,
              actions: [
                ...actions,
                const ThemeModeToggleButton(),
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: 'Sair',
                  onPressed: () => _logout(context, ref),
                ),
              ],
            ),
            drawer: showBackOnMobile && Navigator.of(context).canPop()
                ? null
                : _buildDrawer(context, ref, colors),
            body: body,
            floatingActionButton: floatingActionButton,
          );
        }

        return Scaffold(
          key: const Key('trainer_desktop_scaffold'),
          backgroundColor: colors.background,
          floatingActionButton: floatingActionButton,
          body: Row(
            children: [
              _TrainerDesktopSidebar(
                key: const Key('trainer_desktop_sidebar'),
                activeRoute: activeRoute,
                onSelect: (item) => _navigate(context, item),
                onLogout: () => _logout(context, ref),
              ),
              Expanded(
                child: Column(
                  children: [
                    Container(
                      height: 64,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        border: Border(
                          bottom: BorderSide(color: colors.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: colors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          ...actions,
                          const ThemeModeToggleButton(),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1180),
                          child: body,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDrawer(
    BuildContext context,
    WidgetRef ref,
    FitBrotherColors colors,
  ) {
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;

    return Drawer(
      key: const Key('trainer_mobile_drawer'),
      backgroundColor: colors.sidebarBackground,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: colors.sidebarForeground.withValues(alpha: 0.12),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FitBrotherBrandLogo(lightOnDark: true),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Personal Trainer',
                      style: TextStyle(
                        color: colors.accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                children: _trainerNavItems.map((item) {
                  final selected = item.route == activeRoute;
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    tileColor: selected ? colors.accent : Colors.transparent,
                    leading: Icon(
                      item.icon,
                      color: selected
                          ? colors.onAccent
                          : colors.sidebarForeground.withValues(alpha: 0.8),
                    ),
                    title: Text(
                      item.label,
                      style: TextStyle(
                        color: selected
                            ? colors.onAccent
                            : colors.sidebarForeground,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    onTap: () => _navigate(context, item, closeDrawer: true),
                  );
                }).toList(),
              ),
            ),
            Divider(
              color: colors.sidebarForeground.withValues(alpha: 0.12),
              height: 1,
            ),
            ListTile(
              leading: Icon(
                isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                color: colors.sidebarForeground,
              ),
              title: Text(
                isDark ? 'Modo Claro' : 'Modo Escuro',
                style: TextStyle(color: colors.sidebarForeground),
              ),
              onTap: () => ref.read(themeModeProvider.notifier).toggle(),
            ),
            ListTile(
              leading: Icon(Icons.logout, color: colors.danger),
              title: Text(
                'Sair da conta',
                style: TextStyle(
                  color: colors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => _logout(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrainerDesktopSidebar extends ConsumerWidget {
  final String activeRoute;
  final void Function(_TrainerNavItem item) onSelect;
  final VoidCallback onLogout;

  const _TrainerDesktopSidebar({
    super.key,
    required this.activeRoute,
    required this.onSelect,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.fitColors;
    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark;

    return Material(
      color: colors.sidebarBackground,
      child: Container(
        width: 268,
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: colors.sidebarForeground.withValues(alpha: 0.1),
            ),
          ),
        ),
        child: SafeArea(
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FitBrotherBrandLogo(lightOnDark: true),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Personal Trainer',
                      style: TextStyle(
                        color: colors.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              color: colors.sidebarForeground.withValues(alpha: 0.1),
              height: 1,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: _trainerNavItems.map((item) {
                  final selected = item.route == activeRoute;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected ? colors.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => onSelect(item),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                item.icon,
                                size: 20,
                                color: selected
                                    ? colors.onAccent
                                    : colors.sidebarForeground
                                        .withValues(alpha: 0.78),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  item.label,
                                  style: TextStyle(
                                    color: selected
                                        ? colors.onAccent
                                        : colors.sidebarForeground,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            Divider(
              color: colors.sidebarForeground.withValues(alpha: 0.1),
              height: 1,
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: Icon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      color: colors.sidebarForeground,
                    ),
                    title: Text(
                      isDark ? 'Modo Claro' : 'Modo Escuro',
                      style: TextStyle(
                        color: colors.sidebarForeground,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () => ref.read(themeModeProvider.notifier).toggle(),
                  ),
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    leading: Icon(Icons.logout, color: colors.danger),
                    title: Text(
                      'Sair da conta',
                      style: TextStyle(
                        color: colors.danger,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    onTap: onLogout,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}
