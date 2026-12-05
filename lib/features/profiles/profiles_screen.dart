import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../focus/tv_focusable.dart';

/// Profile model: name + color avatar. Stored locally in SharedPreferences
/// (name + hue); avatars are generated, no assets needed.
class Profile {
  const Profile({required this.name, required this.hue});
  final String name;
  final int hue;

  Map<String, Object> toJson() => {'name': name, 'hue': hue};
  factory Profile.fromJson(Map<String, Object?> j) =>
      Profile(name: j['name'] as String? ?? 'Guest', hue: j['hue'] as int? ?? 260);
}

final profilesProvider =
    StateNotifierProvider<ProfilesNotifier, List<Profile>>((ref) {
  return ProfilesNotifier();
});

class ProfilesNotifier extends StateNotifier<List<Profile>> {
  ProfilesNotifier() : super(const []) {
    _load();
  }

  static const _key = 'aether_tv_profiles';

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getStringList(_key) ?? const [];
    state = raw.isNotEmpty
        ? raw
            .map((s) => Profile.fromJson(
                Map<String, Object?>.from(jsonDecode(s) as Map)))
            .toList()
        : const [Profile(name: 'Guest', hue: 260)];
  }

  Future<void> add(String name) async {
    final p = Profile(name: name, hue: (name.hashCode.abs()) % 360);
    state = [...state, p];
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(
        _key, state.map((e) => jsonEncode(e.toJson())).toList());
  }

  Future<void> select(Profile p) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('aether_tv_active_profile', p.name);
  }
}

class ProfilesScreen extends ConsumerStatefulWidget {
  const ProfilesScreen({super.key});

  @override
  ConsumerState<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends ConsumerState<ProfilesScreen> {
  @override
  Widget build(BuildContext context) {
    final profiles = ref.watch(profilesProvider);
    return Scaffold(
      backgroundColor: TvTheme.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              "Who's watching?",
              style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: TvTheme.text),
            ),
            const SizedBox(height: 40),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final p in profiles) ...[
                  _ProfileAvatar(profile: p),
                  const SizedBox(width: 32),
                ],
                _AddProfileTile(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileAvatar extends ConsumerWidget {
  const _ProfileAvatar({required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TvFocusable(
      autofocus: true,
      onSelect: () async {
        await ref.read(profilesProvider.notifier).select(profile);
        if (context.mounted) context.go(Routes.home);
      },
      child: SizedBox(
        width: 160,
        child: Column(
          children: [
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [
                    HSLColor.fromAHSL(1, profile.hue.toDouble(), 0.6, 0.45)
                        .toColor(),
                    HSLColor.fromAHSL(1, (profile.hue + 40) % 360, 0.6, 0.3)
                        .toColor(),
                  ],
                ),
              ),
              child: Center(
                child: Text(
                  profile.name.isEmpty ? '?' : profile.name[0].toUpperCase(),
                  style: const TextStyle(
                      fontSize: 56,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(profile.name,
                style: const TextStyle(
                    fontSize: 18, color: TvTheme.textDim)),
          ],
        ),
      ),
    );
  }
}

class _AddProfileTile extends ConsumerStatefulWidget {
  const _AddProfileTile();

  @override
  ConsumerState<_AddProfileTile> createState() => _AddProfileTileState();
}

class _AddProfileTileState extends ConsumerState<_AddProfileTile> {
  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onSelect: () => _showNameDialog(context),
      child: SizedBox(
        width: 160,
        child: Column(
          children: [
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: TvTheme.textDim, width: 2),
              ),
              child: const Icon(Icons.add, size: 56, color: TvTheme.textDim),
            ),
            const SizedBox(height: 12),
            const Text('Add profile',
                style: TextStyle(fontSize: 18, color: TvTheme.textDim)),
          ],
        ),
      ),
    );
  }

  void _showNameDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TvTheme.surface,
        title: const Text('Profile name',
            style: TextStyle(color: TvTheme.text)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: const TextStyle(color: TvTheme.text),
          decoration: TvTheme.inputDecoration('Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                ref.read(profilesProvider.notifier).add(name);
                Navigator.of(ctx).pop();
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
