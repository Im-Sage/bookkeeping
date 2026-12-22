import 'package:flutter/material.dart';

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
                  labelType: isExtended
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 16),
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.account_balance_wallet_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 26,
                            ),
                            if (isExtended) ...[
                              const SizedBox(width: 8),
                              Text(
                                '轻账本',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ],
                          ],
                        ),
                        if (onPrimaryAction != null) ...[
                          const SizedBox(height: 16),
                          isExtended
                              ? FilledButton.icon(
                                  onPressed: onPrimaryAction,
                                  icon: const Icon(Icons.add),
                                  label: Text(primaryActionLabel),
                                )
                              : FloatingActionButton.small(
                                  onPressed: onPrimaryAction,
                                  tooltip: primaryActionLabel,
                                  child: const Icon(Icons.add),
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
                const VerticalDivider(width: 1, thickness: 1),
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
                  onPressed: onPrimaryAction,
                  icon: const Icon(Icons.add),
                  label: Text(primaryActionLabel),
                ),
          bottomNavigationBar: NavigationBar(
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
        );
      },
    );
  }
}
