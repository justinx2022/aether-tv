import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';
import '../../core/player/buffer_profile.dart';
import '../focus/tv_focusable.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  BufferMode _mode = BufferMode.auto;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((sp) {
      final stored = sp.getString('buffer_mode') ?? 'auto';
      if (mounted) {
        setState(() => _mode = BufferMode.values
            .firstWhere((m) => m.name == stored, orElse: () => BufferMode.auto));
      }
    });
  }

  Future<void> _set(BufferMode m) async {
    setState(() => _mode = m);
    final sp = await SharedPreferences.getInstance();
    await sp.setString('buffer_mode', m.name);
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
              const Text('Playback',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: TvTheme.text)),
              const SizedBox(height: 8),
              const Text(
                'Buffer & cache - Auto adapts to your device RAM and network.',
                style: TextStyle(fontSize: 16, color: TvTheme.textDim),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  for (final m in BufferMode.values) ...[
                    TvFocusable(
                      autofocus: m == _mode,
                      onSelect: () => _set(m),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 26, vertical: 14),
                        color: m == _mode
                            ? TvTheme.surfaceHi
                            : TvTheme.surface,
                        child: Text(
                          m.name[0].toUpperCase() + m.name.substring(1),
                          style: TextStyle(
                            fontSize: 18,
                            color: m == _mode
                                ? TvTheme.accentHi
                                : TvTheme.textDim,
                            fontWeight: m == _mode
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
