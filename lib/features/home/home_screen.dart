import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/content/content_repository.dart';
import '../focus/tv_focusable.dart';

final homeRowsProvider = FutureProvider<List<HomeRow>>(
    (ref) => ref.watch(contentRepoProvider).homeRows());

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(homeRowsProvider);
    return Scaffold(
      backgroundColor: TvTheme.bg,
      body: rows.when(
        loading: () => const Center(
            child: CircularProgressIndicator(color: TvTheme.accent)),
        error: (e, _) => Center(
            child: Text('Could not load content.\n$e',
                textAlign: TextAlign.center,
                style: const TextStyle(color: TvTheme.textDim))),
        data: (rows) => FocusTraversalGroup(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(56, 32, 56, 32),
            itemCount: rows.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) return const _TopNav();
              return _ContentRow(row: rows[i - 1]);
            },
          ),
        ),
      ),
    );
  }
}

class _TopNav extends StatelessWidget {
  const _TopNav();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Row(
        children: [
          const Text('AETHER',
              style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 4,
                  color: TvTheme.accent)),
          const Spacer(),
          TvFocusable(
            borderRadius: 24,
            onSelect: () => context.go(Routes.search),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(children: [
                Icon(Icons.search, color: TvTheme.text),
                SizedBox(width: 8),
                Text('Search',
                    style: TextStyle(fontSize: 18, color: TvTheme.text)),
              ]),
            ),
          ),
          const SizedBox(width: 20),
          TvFocusable(
            borderRadius: 24,
            onSelect: () => context.go(Routes.settings),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(children: [
                Icon(Icons.settings, color: TvTheme.text),
                SizedBox(width: 8),
                Text('Settings',
                    style: TextStyle(fontSize: 18, color: TvTheme.text)),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContentRow extends StatelessWidget {
  const _ContentRow({required this.row});
  final HomeRow row;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.title,
            style: const TextStyle(
                fontSize: 22, fontWeight: FontWeight.w600, color: TvTheme.text)),
        const SizedBox(height: 14),
        SizedBox(
          height: 240,
          child: FocusTraversalGroup(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: row.items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 18),
              itemBuilder: (context, i) => _PosterCard(item: row.items[i]),
            ),
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({required this.item});
  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onSelect: () {
        // Demo: open player directly on the first resolved stream.
        context.go('${Routes.player}?url=https://example.com/demo.mp4'
            '&title=${Uri.encodeComponent(item.title)}');
      },
      child: SizedBox(
        width: 170,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 170,
                height: 240,
                color: TvTheme.surface,
                child: item.posterUrl != null
                    ? Image.network(item.posterUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _posterFallback())
                    : _posterFallback(),
              ),
            ),
            const SizedBox(height: 8),
            Text(item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 15, color: TvTheme.textDim)),
          ],
        ),
      ),
    );
  }

  Widget _posterFallback() => Center(
        child: Icon(Icons.movie_outlined,
            size: 48, color: TvTheme.textDim.withValues(alpha: 0.4)),
      );
}
