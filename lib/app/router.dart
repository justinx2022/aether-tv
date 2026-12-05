import 'package:go_router/go_router.dart';

import '../features/home/home_screen.dart';
import '../features/player/player_screen.dart';
import '../features/profiles/profiles_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';

/// Route names, kept as constants so back-navigation never uses magic strings.
class Routes {
  static const profiles = '/profiles';
  static const home = '/home';
  static const search = '/search';
  static const settings = '/settings';
  static const player = '/player';
}

final appRouter = GoRouter(
  initialLocation: Routes.profiles,
  routes: [
    GoRoute(
      path: Routes.profiles,
      builder: (_, __) => const ProfilesScreen(),
    ),
    GoRoute(path: Routes.home, builder: (_, __) => const HomeScreen()),
    GoRoute(path: Routes.search, builder: (_, __) => const SearchScreen()),
    GoRoute(path: Routes.settings, builder: (_, __) => const SettingsScreen()),
    GoRoute(
      path: Routes.player,
      builder: (_, state) => PlayerScreen(
        streamUrl: state.uri.queryParameters['url'] ?? '',
        title: state.uri.queryParameters['title'] ?? 'Now Playing',
      ),
    ),
  ],
);
