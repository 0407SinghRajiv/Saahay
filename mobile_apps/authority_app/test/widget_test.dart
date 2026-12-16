import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sahaay_authority/app.dart';
import 'package:sahaay_authority/core/constants/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Authority App phone layout and command navigation smoke test', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const SahaayAuthorityApp(
        initialRoute: AppRoutes.splash,
        autoNavigateSplash: false,
      ),
    );

    expect(find.text('SAHAAY COMMAND'), findsOneWidget);
    expect(find.text('AUTHORITY PORTAL • UI TEMPLATE'), findsOneWidget);

    await tester.tap(find.text('Proceed to Command Login'));
    await tester.pumpAndSettle();

    expect(find.text('Authorized Officer Sign In'), findsOneWidget);

    await tester.ensureVisible(find.text('Enter Command Center'));
    await tester.tap(find.text('Enter Command Center'));
    await tester.pumpAndSettle();

    expect(find.text('Operational KPIs (Sample)'), findsOneWidget);
    expect(find.text('Command Modules'), findsOneWidget);

    await tester.tap(find.text('Monitor'));
    await tester.pumpAndSettle();
    expect(find.text('Live Disaster Monitoring'), findsOneWidget);

    await tester.tap(find.text('SOS'));
    await tester.pumpAndSettle();
    expect(find.text('SOS Requests'), findsOneWidget);

    await tester.tap(find.text('Incidents'));
    await tester.pumpAndSettle();
    expect(find.text('Incident Management'), findsOneWidget);
  });
}
