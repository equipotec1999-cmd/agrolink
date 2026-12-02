import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/settings/presentation/about_screen.dart';
import '../../features/stats/presentation/stats_screen.dart';
import '../../shared/layout/responsive.dart';
import '../../features/team/presentation/team_screens.dart';
import '../../features/admin/presentation/compliance_rules_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/profile/presentation/user_profile_screen.dart';
import '../../features/reviews/presentation/seller_profile_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/verify_contact_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/chat/presentation/inbox_screen.dart';
import '../../features/favorites/presentation/favorites_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/legal/presentation/legal_screens.dart';
import '../../features/listings/presentation/create_listing_screen.dart';
import '../../features/listings/presentation/listing_detail_screen.dart';
import '../../features/moderation/presentation/moderation_screen.dart';
import '../../features/moderation/presentation/report_thread_screen.dart';
import '../../features/my_listings/data/my_listings_repository.dart';
import '../../features/my_listings/presentation/edit_listing_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/operations/domain/operation.dart';
import '../../features/operations/presentation/operation_detail_screen.dart';
import '../../features/operations/presentation/operations_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/saved_searches/presentation/saved_searches_screen.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/security/presentation/security_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/security/presentation/two_factor_challenge_screen.dart';
import '../../features/verification/presentation/verification_screen.dart';
import '../../shared/widgets/app_shell.dart';

CustomTransitionPage<void> _fadePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 550),
    transitionsBuilder: (context, animation, secondaryAnimation, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
}

CustomTransitionPage<void> _sheetPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return SlideTransition(
        position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(curved),
        child: child,
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', pageBuilder: (context, state) => _fadePage(state, const ReadableWidth(brand: true, child: LoginScreen()))),
      GoRoute(
        path: '/two-factor',
        // Sin token pendiente (p. ej. recarga de la app) no hay nada que verificar: a iniciar sesión.
        redirect: (context, state) => state.extra is String ? null : '/login',
        builder: (context, state) => ReadableWidth(brand: true, child: TwoFactorChallengeScreen(challengeToken: state.extra! as String)),
      ),
      GoRoute(path: '/register', builder: (context, state) => const ReadableWidth(brand: true, child: RegisterScreen())),
      GoRoute(path: '/forgot-password', builder: (context, state) => const ReadableWidth(brand: true, child: ForgotPasswordScreen())),
      GoRoute(
        path: '/verify-contact',
        builder: (context, state) {
          final args = state.extra is Map ? state.extra as Map : const {};
          return VerifyContactScreen(
            destination: (args['destination'] as String?) ?? '',
            channel: (args['channel'] as String?) ?? 'email',
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, shell) => _fadePage(state, AppShell(shell: shell)),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/search', builder: (context, state) => const SearchScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/inbox', builder: (context, state) => const ReadableWidth(maxWidth: 1100, nav: false, child: InboxScreen())),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/profile', builder: (context, state) => const ReadableWidth(maxWidth: 1100, nav: false, child: ProfileScreen())),
          ]),
        ],
      ),
      GoRoute(path: '/compliance-rules', builder: (context, state) => const ReadableWidth(child: ComplianceRulesScreen())),
      GoRoute(path: '/saved-searches', builder: (context, state) => const ReadableWidth(child: SavedSearchesScreen())),
      GoRoute(path: '/settings', builder: (context, state) => const ReadableWidth(child: SettingsScreen())),
      GoRoute(path: '/team/moderators', builder: (context, state) => const ReadableWidth(child: ModeratorsScreen())),
      GoRoute(path: '/about', builder: (context, state) => const ReadableWidth(child: AboutScreen())),
      GoRoute(path: '/team/join', builder: (context, state) => const ReadableWidth(child: ModeratorInviteScreen())),
      GoRoute(path: '/profile/edit', builder: (context, state) => const ReadableWidth(child: EditProfileScreen())),
      GoRoute(path: '/verification', builder: (context, state) => const ReadableWidth(child: VerificationScreen())),
      GoRoute(path: '/security', builder: (context, state) => const ReadableWidth(child: SecurityScreen())),
      GoRoute(
        path: '/listing/:id/edit',
        redirect: (context, state) => state.extra is MyListing ? null : '/profile',
        builder: (context, state) => ReadableWidth(child: EditListingScreen(listing: state.extra! as MyListing)),
      ),
      GoRoute(
        path: '/listing/:id',
        builder: (context, state) => ListingDetailScreen(
          id: state.pathParameters['id']!,
          heroTag: state.uri.queryParameters['hero'],
        ),
      ),
      GoRoute(path: '/create', pageBuilder: (context, state) => _sheetPage(state, const ReadableWidth(child: CreateListingScreen()))),
      GoRoute(
        path: '/chat/:id',
        builder: (context, state) => ReadableWidth(maxWidth: 1000, child: ChatScreen(conversationId: state.pathParameters['id']!)),
      ),
      GoRoute(path: '/moderation', builder: (context, state) => const ReadableWidth(child: ModerationScreen())),
      GoRoute(path: '/moderation/reports/:id/thread', builder: (context, state) => ReadableWidth(child: ReportThreadScreen(reportId: state.pathParameters['id']!))),
      GoRoute(path: '/purchases', builder: (context, state) => const ReadableWidth(child: OperationsScreen(role: OperationRole.buyer))),
      GoRoute(path: '/sellers/:id', builder: (context, state) => ReadableWidth(child: SellerProfileScreen(sellerId: state.pathParameters['id']!))),
      GoRoute(path: '/operations/:id', builder: (context, state) => ReadableWidth(child: OperationDetailScreen(operationId: state.pathParameters['id']!))),
      GoRoute(path: '/sales', builder: (context, state) => const ReadableWidth(child: OperationsScreen(role: OperationRole.seller))),
      GoRoute(path: '/users/:id', builder: (context, state) => UserProfileScreen(userId: state.pathParameters['id']!)),
      GoRoute(path: '/favorites', builder: (context, state) => const ReadableWidth(maxWidth: 1400, child: FavoritesScreen())),
      GoRoute(path: '/stats', builder: (context, state) => const ReadableWidth(maxWidth: 1200, child: StatsScreen())),
      GoRoute(path: '/notifications', builder: (context, state) => const ReadableWidth(child: NotificationsScreen())),
      GoRoute(
        path: '/legal/:doc',
        redirect: (context, state) =>
            const {'privacidad', 'terminos'}.contains(state.pathParameters['doc']) ? null : '/legal/privacidad',
        builder: (context, state) => ReadableWidth(child: LegalDocScreen(doc: state.pathParameters['doc']!)),
      ),
    ],
  );
});
