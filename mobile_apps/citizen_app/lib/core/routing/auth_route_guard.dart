import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/authentication/presentation/providers/auth_provider.dart';
import '../constants/app_routes.dart';
import '../theme/app_colors.dart';

/// Route guard preventing unauthenticated or unauthorized users from accessing
/// protected Citizen pages.
///
/// If authentication state becomes invalid (e.g., direct route push or expired
/// session), redirects once to [AppRoutes.login] without duplicate pushes.
class ProtectedRouteGate extends StatefulWidget {
  const ProtectedRouteGate({super.key, required this.child});

  final Widget child;

  @override
  State<ProtectedRouteGate> createState() => _ProtectedRouteGateState();
}

class _ProtectedRouteGateState extends State<ProtectedRouteGate> {
  bool _redirectScheduled = false;

  void _scheduleLoginRedirect() {
    if (_redirectScheduled || !mounted) return;
    _redirectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.login,
        (route) => false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (!auth.isInitialized ||
        auth.status == AuthStatus.loading ||
        auth.status == AuthStatus.sessionRefreshing) {
      return widget.child;
    }

    if (!auth.isAuthenticated) {
      _scheduleLoginRedirect();
      return const _RouteRedirectScaffold(message: 'Checking authorization...');
    }

    _redirectScheduled = false;
    return widget.child;
  }
}

/// Route guard ensuring already-authenticated citizens do not repeatedly see
/// Login or Registration screens.
class GuestRouteGate extends StatefulWidget {
  const GuestRouteGate({super.key, required this.child});

  final Widget child;

  @override
  State<GuestRouteGate> createState() => _GuestRouteGateState();
}

class _GuestRouteGateState extends State<GuestRouteGate> {
  bool _redirectScheduled = false;

  void _scheduleHomeRedirect() {
    if (_redirectScheduled || !mounted) return;
    _redirectScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(
        AppRoutes.home,
        (route) => false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.isAuthenticated) {
      _scheduleHomeRedirect();
      return const _RouteRedirectScaffold(message: 'Opening Citizen Home...');
    }

    _redirectScheduled = false;
    return widget.child;
  }
}

class _RouteRedirectScaffold extends StatelessWidget {
  const _RouteRedirectScaffold({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: AppColors.primaryBlue),
            const SizedBox(height: 14),
            Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
