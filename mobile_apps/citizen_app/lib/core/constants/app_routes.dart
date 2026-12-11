/// Named routes for the SAHAAY Citizen App.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String emailVerification = '/verify-email';
  static const String forgotPassword = '/forgot-password';
  static const String auth = '/auth';
  static const String home = '/home';
  static const String alerts = '/alerts';
  static const String sos = '/sos';
  static const String reportIncident = '/report-incident';
  static const String safeZones = '/safe-zones';
  static const String lostFound = '/lost-found';
  static const String profile = '/profile';
  static const String safetyTips = '/safety-tips';
  static const String disasterMap = '/disaster-map';

  /// Routes that require an authenticated Citizen session.
  static const Set<String> protectedRoutes = {
    home,
    alerts,
    sos,
    reportIncident,
    safeZones,
    lostFound,
    profile,
    safetyTips,
    disasterMap,
  };

  /// Routes intended only for unauthenticated users.
  static const Set<String> guestOnlyRoutes = {
    login,
    register,
    auth,
    forgotPassword,
  };
}
