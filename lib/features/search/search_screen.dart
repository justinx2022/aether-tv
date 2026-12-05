import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/content/content_repository.dart';
import '../focus/tv_focusable.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  List<MediaItem> _results = const [];
  bool _searching = false;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _run(String q) async {
    if (q.trim().length < 2) return;
    setState(() => _searching = true);
    final repo = ref.read(contentRepoProvider);
    try {
      final r = await repo.search(q.trim());
      if (mounted) setState(() { _results = r; _searching = false; });
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TvTheme.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(56, 40, 56, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // TV search: on-screen keyboard is the phone way. On TV the
              // hardware/remote keyboard feeds this field directly.
              TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                style: const TextStyle(fontSize: 22, color: TvTheme.text),
                textInputAction: TextInputAction.search,
                onSubmitted: _run,
                onChanged: (v) { if (v.length > 2) _run(v); },
                decoration: TvTheme.inputDecoration('Search movies and shows'),
              ),
              const SizedBox(height: 28),
              if (_searching)
                const Center(
                    child: CircularProgressIndicator(color: TvTheme.accent))
              else
                Expanded(
                  child: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 6,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 18,
                      childAspectRatio: 170 / 263,
                    ),
                    itemCount: _results.length,
                    itemBuilder: (context, i) {
                      final item = _results[i];
                      return TvFocusable(
                        autofocus: i == 0,
                        onSelect: () {},
                        child: Container(
                          decoration: BoxDecoration(
                            color: TvTheme.surface,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.all(10),
                          alignment: Alignment.bottomLeft,
                          child: Text(item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: TvTheme.text)),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
