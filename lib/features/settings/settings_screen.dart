import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/storage/store.dart';
import '../focus/tv_focusable.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _autoplay;
  late bool _hwDecode;
  late int _bufferMode;
  final Map<String, bool> _sources = {
    'VidZee': true,
    'VidRock': true,
    'VidSpark': true,
    'VixSrc': true,
    'VidApi': true,
    'Internet Archive': true,
    'Yoturkish': true,
  };

  @override
  void initState() {
    super.initState();
    _autoplay = Store.autoplayNext;
    _hwDecode = Store.hwDecode;
    _bufferMode = Store.bufferMode;
    for (final name in _sources.keys.toList()) {
      _sources[name] = Store.sourceEnabled(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TvTheme.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(48, 24, 48, 40),
          children: [
            Row(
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
                const Text('Settings',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 26),
            _SectionTitle('Player'),
            _SwitchTile(
              label: 'Autoplay next episode',
              hint: 'Return to the episode list when playback ends',
              value: _autoplay,
              onChanged: (v) {
                setState(() => _autoplay = v);
                Store.setAutoplayNext(v);
              },
            ),
            _SwitchTile(
              label: 'Hardware decoding',
              hint:
                  'Uses the TV\u2019s MediaCodec decoder (faster, but crashes some TVs). '
                  'Off = software decoding (safest). Restart the app after changing.',
              value: _hwDecode,
              onChanged: (v) {
                setState(() => _hwDecode = v);
                Store.setHwDecode(v);
              },
            ),
            _SectionTitle('Buffering'),
            Row(
              children: [
                for (final (i, label) in const [
                  (0, 'Lean'),
                  (1, 'Balanced'),
                  (2, 'Aggressive'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: TvFocusable(
                      onSelect: () {
                        setState(() => _bufferMode = i);
                        Store.setBufferMode(i);
                      },
                      borderRadius: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(
                          color: _bufferMode == i
                              ? TvTheme.accent
                              : TvTheme.surface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(label,
                            style: TextStyle(
                                color: _bufferMode == i
                                    ? Colors.white
                                    : TvTheme.textDim,
                                fontSize: 15,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Lean buffers less (faster start, more stalls). Aggressive buffers ahead (slower start, smoother playback).',
              style: TextStyle(color: TvTheme.textDim, fontSize: 13),
            ),
            _SectionTitle('Sources'),
            for (final e in _sources.entries)
              _SwitchTile(
                label: e.key,
                hint: null,
                value: e.value,
                onChanged: (v) {
                  setState(() => _sources[e.key] = v);
                  Store.setSourceEnabled(e.key, v);
                },
              ),
            _SectionTitle('About'),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: TvTheme.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Aether TV v2.0.3',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700)),
                  SizedBox(height: 6),
                  Text(
                    'Native Dart stream sources — no plugin engine. '
                    'Cinemeta catalogues with VidZee, VidRock, VidSpark, '
                    'VixSrc, VidApi and Internet Archive extractors, plus '
                    'Yoturkish for live Turkish content.',
                    style: TextStyle(color: TvTheme.textDim, fontSize: 14),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'github.com/justinx2022/aether-tv — wing.st provider lands in a future update.',
                    style: TextStyle(color: TvTheme.textDim, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 12),
      child: Text(text.toUpperCase(),
          style: const TextStyle(
              color: TvTheme.accent,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: 2)),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchTile({
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onSelect: () => onChanged(!value),
      borderRadius: 12,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: TvTheme.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600)),
                  if (hint != null) ...[
                    const SizedBox(height: 3),
                    Text(hint!,
                        style: const TextStyle(
                            color: TvTheme.textDim, fontSize: 13)),
                  ],
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged, activeColor: TvTheme.accent),
          ],
        ),
      ),
    );
  }
}
