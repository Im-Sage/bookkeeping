import 'package:bookkeeping/shared/widgets/responsive_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget buildTestApp(Size size) {
    final destinations = [
      ShellDestination(
        label: '总览',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        builder: (_) => const Center(child: Text('DashboardView')),
      ),
      ShellDestination(
        label: '设置',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        builder: (_) => const Center(child: Text('SettingsView')),
      ),
    ];

    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: ResponsiveShell(
            destinations: destinations,
            selectedIndex: 0,
            onSelected: (_) {},
            onPrimaryAction: () {},
          ),
        ),
      ),
    );
  }

  testWidgets('renders NavigationBar and FAB on narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildTestApp(const Size(390, 844)));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('DashboardView'), findsOneWidget);
  });

  testWidgets('renders NavigationRail on wide screens', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildTestApp(const Size(1280, 720)));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('DashboardView'), findsOneWidget);
  });
}
