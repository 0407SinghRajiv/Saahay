import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../widgets/sahaay_brand_logo.dart';
import '../providers/auth_provider.dart';

/// Minimal branded opening screen for the SAHAAY Citizen App.
///
/// Renders only the solid SAHAAY background and centered logo while
/// silently initializing and restoring the user's authentication session
/// in the background.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.autoNavigate = true});

  final bool autoNavigate;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    scheduleMicrotask(_runSessionCheck);
  }

  Future<void> _runSessionCheck() async {
    if (!mounted) return;
    final authProvider = context.read<AuthProvider>();
    await authProvider.initializeSession();
    if (!mounted || !widget.autoNavigate) return;
    _navigateNext();
  }

  void _navigateNext() {
    if (_hasNavigated || !mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }
    final authProvider = context.read<AuthProvider>();
    if (!authProvider.isInitialized) {
      return;
    }

    _hasNavigated = true;
    final targetRoute =
        authProvider.isAuthenticated ? AppRoutes.home : AppRoutes.login;
    Navigator.of(context).pushReplacementNamed(targetRoute);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final shortestSide = Size(
              constraints.maxWidth,
              constraints.maxHeight,
            ).shortestSide;
            final logoWidth = (shortestSide * 0.44).clamp(140.0, 220.0);
            final logoHeight = logoWidth / SahaayBrandLogo.logoAspectRatio;
            final dpr = MediaQuery.devicePixelRatioOf(context);
            final cacheWidth = (logoWidth * dpr).round().clamp(160, 512);

            return Center(
              child: Image.asset(
                AppConstants.logoAssetPath,
                width: logoWidth,
                height: logoHeight,
                fit: BoxFit.contain,
                cacheWidth: cacheWidth,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                semanticLabel: '${AppConstants.appName} Logo',
              ),
            );
          },
        ),
      ),
    );
  }
}
