import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/sources/cinemeta_provider.dart';
import '../../core/sources/models.dart';
import '../focus/tv_focusable.dart';

const _genres = [
  'Trending',
  'Action',
  'Adventure',
  'Animation',
  'Comedy',
  'Crime',
  'Documentary',
  'Drama',
  'Family',
  'Fantasy',
  'Horror',
  'Mystery',
  'Romance',
  'Sci-Fi',
  'Thriller',
  'War',
  'Western',
];

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _cinemeta = CinemetaProvider();
  final _scroll = ScrollController();
  String _type = 'movie';
  String _genre = 'Trending';
  final List<MediaItem> _items = [];
  int _skip = 0;
  bool _loading = false;
  bool _error = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  void _onScroll() {
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 1200) {
      _load();
    }
  }

  Future<void> _load() async {
    if (_loading || _done || !mounted) return;
    setState(() { _loading = true; _error = false; });
    try {
      final genre = _genre == 'Trending' ? '' : _genre;
      final batch = await _cinemeta.catalog(_type, genre, _skip);
      if (!mounted) return;
      setState(() {
        _items.addAll(batch);
        _skip += batch.length;
        if (batch.length < 100) _done = true;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _reset() {
    setState(() { _items.clear(); _skip = 0; _done = false; _error = false; });
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TvTheme.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(48, 20, 48, 0),
              child: Row(
                children: [
                  TvFocusable(
                    onSelect: () => context.pop(),
                    borderRadius: 10,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.arrow_back,
                          color: Colors.white, size: 28),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Text('Explore',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w800)),
                  const Spacer(),
                  _TypeToggle(
                    value: _type,
                    onChanged: (t) {
                      if (t == _type) return;
                      setState(() => _type = t);
                      _reset();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 48),
                children: [
                  for (final g in _genres)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _GenreChip(
                        label: g,
                        selected: g == _genre,
                        onSelect: () {
                          if (g == _genre) return;
                          setState(() => _genre = g);
                          _reset();
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _items.isEmpty && _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: TvTheme.accent))
                  : _items.isEmpty && _error
                      ? Center(
                          child: Text('Could not load titles — press back and retry',
                              style: const TextStyle(
                                  color: TvTheme.textDim, fontSize: 17)))
                      : GridView.builder(
                          controller: _scroll,
                          padding:
                              const EdgeInsets.fromLTRB(48, 8, 48, 40),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 5,
                            mainAxisSpacing: 18,
                            crossAxisSpacing: 14,
                            childAspectRatio: 190 / 280,
                          ),
                          itemCount:
                              _items.length + (_done || _error ? 0 : 5),
                          itemBuilder: (context, i) {
                            if (i >= _items.length) {
                              return Container(
                                decoration: BoxDecoration(
                                  color: TvTheme.surface,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              );
                            }
                            return _ExploreCard(item: _items[i]);
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeToggle extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _TypeToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (label, t) in [('Movies', 'movie'), ('Series', 'series')])
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: TvFocusable(
              onSelect: () => onChanged(t),
              autofocus: t == 'movie',
              borderRadius: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: value == t ? TvTheme.accent : TvTheme.surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(label,
                    style: TextStyle(
                        color: value == t ? Colors.white : TvTheme.textDim,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          ),
      ],
    );
  }
}

class _GenreChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelect;
  const _GenreChip({
    required this.label,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onSelect: onSelect,
      borderRadius: 24,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? TvTheme.accent : TvTheme.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(label,
            style: TextStyle(
                color: selected ? Colors.white : TvTheme.textDim,
                fontSize: 15,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
      ),
    );
  }
}

class _ExploreCard extends StatelessWidget {
  final MediaItem item;
  const _ExploreCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onSelect: () => context.push(Routes.details, extra: item),
      borderRadius: 10,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.posterUrl != null)
                Image.network(
                  item.posterUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _Fallback(item: item),
                  loadingBuilder: (_, child, progress) =>
                      progress == null ? child : Container(color: TvTheme.surface),
                )
              else
                _Fallback(item: item),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 22, 10, 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.85),
                        Colors.transparent
                      ],
                      stops: const [0.0, 0.8],
                    ),
                  ),
                  child: Text(item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  final MediaItem item;
  const _Fallback({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: TvTheme.surface,
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Text(item.title,
          textAlign: TextAlign.center,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              color: TvTheme.text, fontSize: 15, fontWeight: FontWeight.w600)),
    );
  }
}
