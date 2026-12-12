import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mindtwin/core/theme/app_theme.dart';
import 'package:mindtwin/widgets/therapist_nav_rail.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.darkMedicalTheme,
      home: Scaffold(body: Row(children: [child])),
    );

List<NavigationRailDestination> _destinations() => const [
      NavigationRailDestination(icon: Icon(Icons.dashboard), label: Text('Dashboard')),
      NavigationRailDestination(icon: Icon(Icons.people), label: Text('Patients')),
      NavigationRailDestination(icon: Icon(Icons.calendar_today), label: Text('Appointments')),
      NavigationRailDestination(icon: Icon(Icons.science), label: Text('Simulator (debug)')),
      NavigationRailDestination(icon: Icon(Icons.hub), label: Text('Network')),
    ];

void main() {
  testWidgets('nav rail does not overflow on a short window', (tester) async {
    tester.view.physicalSize = const Size(400, 460);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        TherapistNavRail(
          selectedIndex: 1,
          onDestinationSelected: (_) {},
          destinations: _destinations(),
          onLogout: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Compact mode hides the wordmark but keeps every nav label reachable.
    expect(find.text('MindTwin'), findsNothing);
    expect(find.text('Dashboard'), findsOneWidget);
  });

  testWidgets('nav rail shows the wordmark when there is room', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        TherapistNavRail(
          selectedIndex: 0,
          onDestinationSelected: (_) {},
          destinations: _destinations(),
          onLogout: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('MindTwin'), findsOneWidget);
  });
}
