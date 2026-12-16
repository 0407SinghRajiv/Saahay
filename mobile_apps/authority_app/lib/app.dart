import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/constants/app_routes.dart';
import 'core/offline/authority_connectivity_service.dart';
import 'core/offline/authority_offline_database.dart';
import 'core/theme/app_theme.dart';
import 'features/alerts_management/screens/publish_alerts_screen.dart';
import 'features/authentication/screens/authority_login_screen.dart';
import 'features/authentication/screens/authority_splash_screen.dart';
import 'features/dashboard/screens/authority_shell_screen.dart';
import 'features/incident_management/screens/incident_management_screen.dart';
import 'features/live_monitoring/screens/live_monitoring_screen.dart';
import 'features/profile/screens/authority_profile_screen.dart';
import 'features/rescue_operations/screens/rescue_operations_screen.dart';
import 'features/safe_zone_management/screens/safe_zone_management_screen.dart';
import 'features/sos_management/screens/sos_requests_screen.dart';
import 'providers/authority_app_provider.dart';
import 'services/authority_api_service.dart';

/// Root MaterialApp configuration for SAHAAY Authority Command App.
class SahaayAuthorityApp extends StatelessWidget {
  const SahaayAuthorityApp({
    super.key,
    this.initialRoute = AppRoutes.splash,
    this.autoNavigateSplash = true,
    this.apiService,
    this.offlineDatabase,
    this.connectivityService,
    this.enableAutoSync = true,
  });

  final String initialRoute;
  final bool autoNavigateSplash;
  final AuthorityApiService? apiService;
  final AuthorityOfflineDatabase? offlineDatabase;
  final AuthorityConnectivityService? connectivityService;
  final bool enableAutoSync;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AuthorityAppProvider(
        apiService: apiService,
        offlineDatabase: offlineDatabase,
        connectivityService: connectivityService,
        enableAutoSync: enableAutoSync,
      ),
      child: MaterialApp(
        title: '${AppConstants.appName} Authority',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.commandTheme,
        initialRoute: initialRoute,
        routes: {
          AppRoutes.splash: (_) =>
              AuthoritySplashScreen(autoNavigate: autoNavigateSplash),
          AppRoutes.login: (_) => const AuthorityLoginScreen(),
          AppRoutes.dashboard: (_) => const AuthorityShellScreen(),
          AppRoutes.liveMonitoring: (_) => const LiveMonitoringScreen(),
          AppRoutes.sosRequests: (_) => const SosRequestsScreen(),
          AppRoutes.incidentManagement: (_) => const IncidentManagementScreen(),
          AppRoutes.publishAlerts: (_) => const PublishAlertsScreen(),
          AppRoutes.rescueOperations: (_) => const RescueOperationsScreen(),
          AppRoutes.safeZoneManagement: (_) => const SafeZoneManagementScreen(),
          AppRoutes.profile: (_) => const AuthorityProfileScreen(),
        },
      ),
    );
  }
}
