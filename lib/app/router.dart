import 'package:go_router/go_router.dart';

import '../core/sources/models.dart';
import '../features/details/details_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/home/home_screen.dart';
import '../features/player/player_screen.dart';
import '../features/profiles/profiles_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screen.dart';

class Routes {
  static const profiles = '/profiles';
  static const home = '/home';
  static const search = '/search';
  static const settings = '/settings';
  static const details = '/details';
  static const player = '/player';
  static const explore = '/explore';
}

final appRouter = GoRouter(
  initialLocation: Routes.profiles,
  routes: [
    GoRoute(
      path: Routes.profiles,
      builder: (c, s) => const ProfilesScreen(),
    ),
    GoRoute(
      path: Routes.home,
      builder: (c, s) => const HomeScreen(),
    ),
    GoRoute(
      path: Routes.search,
      builder: (c, s) => const SearchScreen(),
    ),
    GoRoute(
      path: Routes.settings,
      builder: (c, s) => const SettingsScreen(),
    ),
    GoRoute(
      path: Routes.explore,
      builder: (c, s) => const ExploreScreen(),
    ),
    GoRoute(
      path: Routes.details,
      builder: (c, s) => DetailsScreen(item: s.extra as MediaItem),
    ),
    GoRoute(
      path: Routes.player,
      builder: (c, s) {
        final args = s.extra as PlayerArgs;
        return PlayerScreen(args: args);
      },
    ),
  ],
);
