import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/sources/models.dart';
import '../../core/sources/repository.dart';
import '../focus/tv_focusable.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  List<MediaItem> _results = [];
  bool _loading = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 550), () => _search(q));
  }

  Future<void> _search(String q) async {
    final query = q.trim();
    if (query.length < 2) {
      if (mounted) setState(() { _results = []; _query = query; });
      return;
    }
    setState(() { _loading = true; _query = query; });
    try {
      final results = await ref.read(repoProvider).search(query);
      if (!mounted) return;
      setState(() { _results = results; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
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
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      onChanged: _onChanged,
                      onSubmitted: _search,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 20),
                      decoration: InputDecoration(
                        hintText: 'Search movies & series…',
                        hintStyle: const TextStyle(color: TvTheme.textDim),
                        prefixIcon: const Icon(Icons.search,
                            color: TvTheme.textDim, size: 26),
                        filled: true,
                        fillColor: TvTheme.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: TvTheme.accent, width: 2),
                        ),
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: TvTheme.accent))
                  : _results.isEmpty
                      ? Center(
                          child: Text(
                            _query.length < 2
                                ? 'Type to search'
                                : 'No results for "$_query"',
                            style: const TextStyle(
                                color: TvTheme.textDim, fontSize: 18),
                          ),
                        )
                      : GridView.builder(
                          padding:
                              const EdgeInsets.fromLTRB(48, 8, 48, 40),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 5,
                            mainAxisSpacing: 18,
                            crossAxisSpacing: 14,
                            childAspectRatio: 190 / 280,
                          ),
                          itemCount: _results.length,
                          itemBuilder: (context, i) =>
                              _ResultCard(item: _results[i]),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final MediaItem item;
  const _ResultCard({required this.item});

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
