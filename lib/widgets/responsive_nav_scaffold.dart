import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../utils/admin_navigation_helper.dart';
import '../utils/responsive_helper.dart';
import '../widgets/shared_bottom_nav.dart';
import '../services/auth_service.dart';
import '../widgets/app_sidebar.dart';

class ResponsiveNavScaffold extends StatelessWidget {
  final int currentIndex;
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Color? backgroundColor;

  final bool isAdmin;
  final Widget? drawer;
  final String? mobileTitle;

  const ResponsiveNavScaffold({
    super.key,
    required this.currentIndex,
    required this.body,
    this.appBar,
    this.backgroundColor,
    this.isAdmin = false,
    this.drawer,
    this.mobileTitle,
  });

  String _defaultMobileTitle() {
    if (isAdmin) return '';
    switch (currentIndex) {
      case 0:
        return 'Featured Live Lots';
      case 1:
        return 'Watchlist';
      case 2:
        return 'Post or Sell';
      case 3:
        return 'Notifications';
      case 4:
        return 'Profile';
      default:
        return '';
    }
  }

  void _onDestinationSelected(BuildContext context, int index) async {
    if (index == currentIndex) return;

    if (isAdmin) {
      switch (index) {
        case 0:
          context.go('/admin');
          break;
        case 1:
          context.push('/admin/post-management');
          break;
        case 2:
          context.push('/admin/bidding');
          break;
        case 3:
          context.push('/admin-approval');
          break;
        case 4:
          context.push('/admin/notifications');
          break;
        case 5:
          await AdminNavigationHelper.confirmAndSwitchToClient(context);
          break;
      }
      return;
    }

    switch (index) {
      case 0:
        context.go('/browse');
        break;
      case 1:
        context.go('/watchlist');
        break;
      case 2:
        context.go('/post_vehicle');
        break;
      case 3:
        context.go('/notifications');
        break;
      case 4:
        if (AuthService.currentUserRole == 'admin') {
          context.go('/admin');
        } else {
          context.go('/profile');
        }
        break;
    }
  }

  int _resolveEffectiveIndex(BuildContext context) {
    if (isAdmin) return currentIndex;
    try {
      final path = GoRouterState.of(context).uri.path;
      switch (path) {
        case '/browse':
          return 0;
        case '/watchlist':
          return 1;
        case '/post_vehicle':
          return 2;
        case '/notifications':
          return 3;
        case '/profile':
          return 4;
      }
    } catch (_) {
      // Fallback to provided currentIndex when GoRouter is not in context.
    }
    return currentIndex;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveIndex = _resolveEffectiveIndex(context);
    final bool isDesktopOrTablet = ResponsiveHelper.isDesktop(context) ||
        ResponsiveHelper.isTablet(context);

    if (isDesktopOrTablet) {
      return Scaffold(
        backgroundColor:
            backgroundColor ?? Theme.of(context).colorScheme.surface,
        drawer: drawer,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSidebar(
              currentIndex: effectiveIndex,
              isAdmin: isAdmin,
              onDestinationSelected: (index) =>
                  _onDestinationSelected(context, index),
            ),
            Expanded(
              child: Column(
                children: [
                  if (appBar != null) appBar!,
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      final effectiveTitle = mobileTitle ?? _defaultMobileTitle();
      final PreferredSizeWidget mobileAppBar = appBar ??
          AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            toolbarHeight: 56,
            titleSpacing: 16,
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.asset(
                      'assets/images/logo.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                if (effectiveTitle.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      effectiveTitle,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                            letterSpacing: -0.3,
                          ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          );
      return Scaffold(
        appBar: mobileAppBar,
        backgroundColor:
            backgroundColor ?? Theme.of(context).colorScheme.surface,
        drawer: drawer,
        body: body,
        bottomNavigationBar:
            isAdmin ? null : SharedBottomNav(currentIndex: effectiveIndex),
      );
    }
  }
}
