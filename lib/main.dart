import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'app/theme.dart';
import 'app/router.dart';
import 'core/storage/store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // REQUIRED for media_kit: without this the native player backend is not
  // registered and the video surface renders blank/white on Android TV.
  MediaKit.ensureInitialized();
  await Store.init();
  // Landscape fullscreen, immersive: TV apps never show status bars.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const ProviderScope(child: AetherTvApp()));
}

class AetherTvApp extends ConsumerWidget {
  const AetherTvApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Aether TV',
      debugShowCheckedModeBanner: false,
      theme: TvTheme.dark(),
      routerConfig: appRouter,
      // Global type scale: TV default text runs oversized; scale everything
      // down uniformly (including player overlay) for a tighter, Netflix-like
      // density without touching every widget.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(0.82),
        ),
        child: child!,
      ),
      // Scrollbars are mouse-only chrome; TVs never show them.
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        scrollbars: false,
      ),
    );
  }
}
