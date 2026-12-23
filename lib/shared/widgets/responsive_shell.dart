import 'package:flutter/material.dart';

import '../themes/app_theme.dart';

class ShellDestination {
  const ShellDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

/// Adaptive navigation shell:
/// - Narrow (< 720px): bottom [NavigationBar] + floating action button.
/// - Wide (>= 720px): left [NavigationRail] (extended at >= 1100px) with
///   leading primary action button.
class ResponsiveShell extends StatelessWidget {
  const ResponsiveShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.onPrimaryAction,
    this.primaryActionLabel = '记一笔',
  });

  static const double wideBreakpoint = 720;
  static const double extendedRailBreakpoint = 1100;

  final List<ShellDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback? onPrimaryAction;
  final String primaryActionLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finance = AppTheme.financeColors(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= wideBreakpoint;
        final isExtended = constraints.maxWidth >= extendedRailBreakpoint;
        final current = destinations[selectedIndex].builder(context);

        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onSelected,
                  extended: isExtended,
                  minExtendedWidth: 204,
                  labelType: isExtended
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 20),
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [finance.heroStart, finance.heroEnd],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(
                                Icons.account_balance_wallet_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            if (isExtended) ...[
                              const SizedBox(width: 10),
                              Text(
                                '轻账本',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (onPrimaryAction != null) ...[
                          const SizedBox(height: 20),
                          isExtended
                              ? SizedBox(
                                  width: 164,
                                  child: FilledButton.icon(
                                    onPressed: onPrimaryAction,
                                    icon: const Icon(Icons.add_rounded),
                                    label: Text(primaryActionLabel),
                                  ),
                                )
                              : FloatingActionButton.small(
                                  elevation: 0,
                                  onPressed: onPrimaryAction,
                                  tooltip: primaryActionLabel,
                                  child: const Icon(Icons.add_rounded),
                                ),
                        ],
                      ],
                    ),
                  ),
                  destinations: [
                    for (final item in destinations)
                      NavigationRailDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selectedIcon),
                        label: Text(item.label),
                      ),
                  ],
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 0.7,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.38,
                  ),
                ),
                Expanded(child: current),
              ],
            ),
          );
        }

        return Scaffold(
          body: current,
          floatingActionButton: onPrimaryAction == null
              ? null
              : FloatingActionButton.extended(
                  elevation: 1,
                  onPressed: onPrimaryAction,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(primaryActionLabel),
                ),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.38,
                  ),
                  width: 0.7,
                ),
              ),
            ),
            child: NavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelected,
              destinations: [
                for (final item in destinations)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.selectedIcon),
                    label: item.label,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
