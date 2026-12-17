import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/api_constants.dart';
import '../../data/repositories/app_providers.dart';
import 'voice_player.dart';
import 'voice_player_base.dart';

class VoiceState {
  final bool isSpeaking;
  final bool isPaused;
  final bool isListening;
  final bool isMuted;
  final bool autoSpeak;
  final String lastSpokenText;
  final String? statusMessage;

  const VoiceState({
    this.isSpeaking = false,
    this.isPaused = false,
    this.isListening = false,
    this.isMuted = false,
    this.autoSpeak = false,
    this.lastSpokenText = '',
    this.statusMessage,
  });

  VoiceState copyWith({
    bool? isSpeaking,
    bool? isPaused,
    bool? isListening,
    bool? isMuted,
    bool? autoSpeak,
    String? lastSpokenText,
    String? statusMessage,
    bool clearMessage = false,
  }) {
    return VoiceState(
      isSpeaking: isSpeaking ?? this.isSpeaking,
      isPaused: isPaused ?? this.isPaused,
      isListening: isListening ?? this.isListening,
      isMuted: isMuted ?? this.isMuted,
      autoSpeak: autoSpeak ?? this.autoSpeak,
      lastSpokenText: lastSpokenText ?? this.lastSpokenText,
      statusMessage: clearMessage ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

class VoiceController extends Notifier<VoiceState> {
  late final PlatformVoicePlayer _player;

  @override
  VoiceState build() {
    _player = VoicePlayerImpl();
    ref.onDispose(() {
      _player.stop();
    });
    return const VoiceState();
  }

  Future<void> speak(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;

    state = state.copyWith(lastSpokenText: cleaned, clearMessage: true);
    if (state.isMuted) return;

    await _player.stop();
    state = state.copyWith(isSpeaking: true, isPaused: false);

    try {
      final api = ref.read(apiClientProvider);
      final resp = await api.post(
        '${ApiConstants.voice}/tts',
        body: {'text': cleaned, 'rate': 0},
      ) as Map<String, dynamic>;

      if (!state.isSpeaking || state.isMuted) return;

      final mode = resp['mode'] as String? ?? 'client_tts';
      final b64 = resp['audio_base64'] as String?;
      if (mode == 'audio_base64' && b64 != null && b64.isNotEmpty) {
        final bytes = Uint8List.fromList(base64Decode(b64));
        await _player.playWavBytes(
          bytes,
          onDone: () {
            state = state.copyWith(isSpeaking: false, isPaused: false);
          },
        );
      } else {
        await _player.speakTextFallback(
          cleaned,
          onDone: () {
            state = state.copyWith(isSpeaking: false, isPaused: false);
          },
        );
      }
    } catch (_) {
      await _player.speakTextFallback(
        cleaned,
        onDone: () {
          state = state.copyWith(isSpeaking: false, isPaused: false);
        },
      );
    }
  }

  Future<void> stopSpeaking() async {
    await _player.stop();
    state = state.copyWith(isSpeaking: false, isPaused: false);
  }

  Future<void> togglePlayPause() async {
    if (state.isSpeaking) {
      await _player.stop();
      state = state.copyWith(isSpeaking: false, isPaused: true);
    } else if (state.lastSpokenText.isNotEmpty) {
      await speak(state.lastSpokenText);
    }
  }

  Future<void> replayLast() async {
    if (state.lastSpokenText.isNotEmpty) {
      await speak(state.lastSpokenText);
    }
  }

  Future<void> toggleMute() async {
    final nextMuted = !state.isMuted;
    if (nextMuted) {
      await stopSpeaking();
    }
    state = state.copyWith(isMuted: nextMuted);
  }

  void toggleAutoSpeak() {
    state = state.copyWith(autoSpeak: !state.autoSpeak);
  }

  /// Interrupts active AI speech immediately and listens via device STT or triggers text fallback message.
  Future<String?> interruptSpeechAndListen() async {
    await stopSpeaking();
    state = state.copyWith(
      isListening: true,
      statusMessage: 'Listening... speak your question (or type below).',
    );
    final transcript = await _player.listenOnce();
    if (transcript != null && transcript.isNotEmpty) {
      state = state.copyWith(
        isListening: false,
        statusMessage: 'Recognized voice input—review or edit before sending.',
      );
      return transcript;
    }
    state = state.copyWith(
      isListening: false,
      statusMessage: 'No microphone transcript captured. Text input remains ready.',
    );
    return null;
  }
}

final voiceControllerProvider =
    NotifierProvider<VoiceController, VoiceState>(VoiceController.new);
