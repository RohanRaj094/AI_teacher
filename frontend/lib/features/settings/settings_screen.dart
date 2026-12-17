import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/api_constants.dart';
import '../../data/repositories/app_providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _urlCtrl;
  String _level = 'Beginner';
  String? _status;
  Map<String, dynamic>? _health;
  Map<String, dynamic>? _voiceCaps;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _nameCtrl = TextEditingController(text: user?.fullName ?? '');
    _urlCtrl = TextEditingController(text: ref.read(apiClientProvider).baseUrl);
    _level = user?.preferredLevel ?? 'Beginner';
    Future.microtask(_loadDiagnostics);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDiagnostics() async {
    try {
      final api = ref.read(apiClientProvider);
      final h = await api.get(ApiConstants.health) as Map<String, dynamic>;
      final v = await api.get('${ApiConstants.voice}/capabilities') as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _health = h;
          _voiceCaps = v;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveProfile() async {
    try {
      await ref.read(authProvider.notifier).updateProfile(
            fullName: _nameCtrl.text.trim(),
            preferredLevel: _level,
          );
      await ref.read(authProvider.notifier).updateBackendUrl(_urlCtrl.text.trim());
      ref.invalidate(dashboardProvider);
      setState(() => _status = 'Settings saved successfully.');
      await _loadDiagnostics();
    } catch (e) {
      setState(() => _status = 'Failed to save: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authProvider);
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Settings & Diagnostics',
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Student Profile',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _level,
                  decoration: const InputDecoration(labelText: 'Default Learning Level'),
                  items: const [
                    DropdownMenuItem(value: 'Beginner', child: Text('Beginner')),
                    DropdownMenuItem(value: 'Intermediate', child: Text('Intermediate')),
                    DropdownMenuItem(value: 'Advanced', child: Text('Advanced')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _level = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _urlCtrl,
                  decoration: const InputDecoration(labelText: 'FastAPI Backend URL'),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _saveProfile,
                      icon: const Icon(Icons.save),
                      label: const Text('Save Changes'),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: () => ref.read(authProvider.notifier).logout(),
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign Out'),
                    ),
                  ],
                ),
                if (_status != null) ...[
                  const SizedBox(height: 10),
                  Text(_status!, style: TextStyle(color: theme.colorScheme.primary)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Appearance',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('System')),
                    ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                    ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (s) =>
                      ref.read(themeModeProvider.notifier).setThemeMode(s.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Backend & Voice Diagnostics',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text('Account: ${auth.user?.email ?? "-"}'),
                if (_health != null) ...[
                  Text('Backend Status: ${_health!['status']} (${_health!['database']})'),
                  Text('AI Provider: ${_health!['ai_provider']} (Demo Mode: ${_health!['demo_mode']})'),
                ],
                if (_voiceCaps != null) ...[
                  Text('TTS Provider: ${_voiceCaps!['tts_provider']} (Available: ${_voiceCaps!['tts_available']})'),
                  Text('STT Provider: ${_voiceCaps!['stt_provider']} (Available: ${_voiceCaps!['stt_available']})'),
                  Text('Voice Info: ${_voiceCaps!['message']}'),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
