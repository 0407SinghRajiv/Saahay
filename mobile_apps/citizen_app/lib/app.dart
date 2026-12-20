import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/camera/camera_capture_service.dart';
import 'core/constants/app_constants.dart';
import 'core/constants/app_routes.dart';
import 'core/routing/auth_route_guard.dart';
import 'core/security/secure_storage_service.dart';
import 'core/theme/app_motion.dart';
import 'core/theme/app_theme.dart';
import 'features/alerts/screens/disaster_alerts_screen.dart';
import 'features/authentication/data/models/citizen_user_model.dart';
import 'features/authentication/data/repositories/auth_repository_impl.dart';
import 'features/authentication/data/services/supabase_auth_service.dart';
import 'features/authentication/domain/repositories/auth_repository.dart';
import 'features/authentication/presentation/providers/auth_provider.dart';
import 'features/authentication/presentation/screens/email_verification_screen.dart';
import 'features/authentication/presentation/screens/forgot_password_screen.dart';
import 'features/authentication/presentation/screens/login_screen.dart';
import 'features/authentication/presentation/screens/register_screen.dart';
import 'features/authentication/presentation/screens/splash_screen.dart';
import 'features/dashboard/screens/citizen_shell_screen.dart';
import 'features/incidents/data/repositories/incident_repository.dart';
import 'features/incidents/screens/report_incident_screen.dart';
import 'features/lost_found/data/repositories/lost_found_repository.dart';
import 'features/lost_found/screens/lost_found_screen.dart';
import 'features/map/screens/disaster_map_screen.dart';
import 'features/notifications/data/notification_repository.dart';
import 'features/profile/screens/user_profile_screen.dart';
import 'features/safe_zones/data/safe_zone_repository.dart';
import 'features/safe_zones/screens/nearby_safe_zones_screen.dart';
import 'features/safety_tips/screens/safety_tips_screen.dart';
import 'features/sos/screens/sos_emergency_screen.dart';
import 'providers/citizen_app_provider.dart';
import 'services/dashboard_cache_service.dart';
import 'services/location_service.dart';
import 'services/sahaay_api_service.dart';

/// Root MaterialApp configuration for SAHAAY Citizen App.
class SahaayCitizenApp extends StatelessWidget {
  const SahaayCitizenApp({
    super.key,
    this.authRepository,
    this.apiService,
    this.locationService,
    this.cacheService,
    this.safeZoneRepository,
    this.incidentRepository,
    this.lostFoundRepository,
    this.notificationRepository,
    this.cameraService,
    this.clock,
    this.enableDashboardAutoInit = true,
    this.initialRoute = AppRoutes.home,
    this.autoNavigateSplash = true,
    this.initialAuthenticatedUser,
    this.initialAuthStatus,
  });

  final AuthRepository? authRepository;
  final SahaayApiService? apiService;
  final LocationService? locationService;
  final DashboardCacheService? cacheService;
  final SafeZoneRepository? safeZoneRepository;
  final IncidentRepository? incidentRepository;
  final LostFoundRepository? lostFoundRepository;
  final CitizenNotificationRepository? notificationRepository;
  final CameraCaptureService? cameraService;
  final DateTime Function()? clock;
  final bool enableDashboardAutoInit;
  final String initialRoute;
  final bool autoNavigateSplash;
  final CitizenUser? initialAuthenticatedUser;
  final AuthStatus? initialAuthStatus;

  AuthRepository _resolveRepository() {
    if (authRepository != null) return authRepository!;
    return AuthRepositoryImpl(
      authService: SupabaseAuthService(
        client: Supabase.instance.client,
        secureStorage: SecureStorageService(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolvedStatus = initialAuthStatus ??
        (initialAuthenticatedUser != null
            ? AuthStatus.authenticated
            : AuthStatus.initializing);

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(
            repository: _resolveRepository(),
            initialUser: initialAuthenticatedUser,
            initialStatus: resolvedStatus,
          ),
        ),
        ChangeNotifierProxyProvider<AuthProvider, CitizenAppProvider>(
          create: (_) => CitizenAppProvider(
            apiService: apiService,
            locationService: locationService,
            cacheService: cacheService,
            safeZoneRepository: safeZoneRepository,
            incidentRepository: incidentRepository,
            lostFoundRepository: lostFoundRepository,
            notificationRepository: notificationRepository,
            cameraService: cameraService,
            enableAutoInit: enableDashboardAutoInit,
            initialLoggedIn: resolvedStatus == AuthStatus.authenticated ||
                resolvedStatus == AuthStatus.networkUnavailable,
          )..syncAuthenticatedUser(initialAuthenticatedUser),
          update: (_, auth, citizenProvider) {
            final target = citizenProvider ??
                CitizenAppProvider(
                  apiService: apiService,
                  locationService: locationService,
                  cacheService: cacheService,
                  safeZoneRepository: safeZoneRepository,
                  incidentRepository: incidentRepository,
                  lostFoundRepository: lostFoundRepository,
                  notificationRepository: notificationRepository,
                  cameraService: cameraService,
                  enableAutoInit: enableDashboardAutoInit,
                );
            target.syncAuthenticatedUser(auth.currentUser);
            return target;
          },
        ),
      ],
      child: _AuthLifecycleWatcher(
        child: MaterialApp(
          title: '${AppConstants.appName} Citizen',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          initialRoute: initialRoute,
          onGenerateInitialRoutes: (String initialRouteName) {
            return <Route<dynamic>>[
              _onGenerateRoute(RouteSettings(name: initialRouteName)),
            ];
          },
          onGenerateRoute: _onGenerateRoute,
        ),
      ),
    );
  }

  Route<dynamic> _onGenerateRoute(RouteSettings settings) {
    final routeName = settings.name ?? AppRoutes.home;

    Widget page;
    switch (routeName) {
      case AppRoutes.splash:
        page = SplashScreen(autoNavigate: autoNavigateSplash);
        return MaterialPageRoute<void>(settings: settings, builder: (_) => page);

      case AppRoutes.login:
      case AppRoutes.auth:
        page = const GuestRouteGate(child: LoginScreen());
        return _smoothAuthRoute(settings, page);

      case AppRoutes.register:
        page = const GuestRouteGate(child: RegisterScreen());
        return _smoothAuthRoute(settings, page);

      case AppRoutes.emailVerification:
        page = const GuestRouteGate(child: EmailVerificationScreen());
        return _smoothAuthRoute(settings, page);

      case AppRoutes.forgotPassword:
        final initialEmail =
            settings.arguments is String ? settings.arguments as String : null;
        page = GuestRouteGate(
          child: ForgotPasswordScreen(initialEmail: initialEmail),
        );
        return _smoothAuthRoute(settings, page);

      case AppRoutes.home:
        page = ProtectedRouteGate(child: CitizenShellScreen(clock: clock));
        break;
      case AppRoutes.alerts:
        page = const ProtectedRouteGate(child: DisasterAlertsScreen());
        break;
      case AppRoutes.sos:
        page = const ProtectedRouteGate(child: SosEmergencyScreen());
        break;
      case AppRoutes.reportIncident:
        page = const ProtectedRouteGate(child: ReportIncidentScreen());
        break;
      case AppRoutes.safeZones:
        page = const ProtectedRouteGate(child: NearbySafeZonesScreen());
        break;
      case AppRoutes.lostFound:
        page = const ProtectedRouteGate(child: LostFoundScreen());
        break;
      case AppRoutes.profile:
        page = const ProtectedRouteGate(child: UserProfileScreen());
        break;
      case AppRoutes.safetyTips:
        page = const ProtectedRouteGate(child: SafetyTipsScreen());
        break;
      case AppRoutes.disasterMap:
        page = const ProtectedRouteGate(child: DisasterMapScreen());
        break;
      default:
        page = const GuestRouteGate(child: LoginScreen());
        return _smoothAuthRoute(settings, page);
    }

    return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
  }

  PageRouteBuilder<void> _smoothAuthRoute(
    RouteSettings settings,
    Widget child,
  ) {
    return PageRouteBuilder<void>(
      settings: settings,
      transitionDuration: AppMotion.medium,
      reverseTransitionDuration: AppMotion.fast,
      pageBuilder: (_, _, _) => child,
      transitionsBuilder: (_, animation, _, widget) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: AppMotion.easeOut,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.02, 0),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(
            opacity: curved,
            child: widget,
          ),
        );
      },
    );
  }
}

class _AuthLifecycleWatcher extends StatefulWidget {
  const _AuthLifecycleWatcher({required this.child});

  final Widget child;

  @override
  State<_AuthLifecycleWatcher> createState() => _AuthLifecycleWatcherState();
}

class _AuthLifecycleWatcherState extends State<_AuthLifecycleWatcher> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (!auth.isInitialized) {
        auth.initializeSession();
      }
    });
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        context.read<AuthProvider>().refreshSessionIfNeeded();
        final citizen = context.read<CitizenAppProvider>();
        if (citizen.pendingSyncCount > 0) {
          unawaited(citizen.syncPendingNow());
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
