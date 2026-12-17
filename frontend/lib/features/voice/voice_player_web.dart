import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'voice_player_base.dart';

class VoicePlayerImpl implements PlatformVoicePlayer {
  web.HTMLAudioElement? _audio;

  @override
  Future<void> playWavBytes(Uint8List bytes, {required void Function() onDone}) async {
    await stop();
    try {
      final b64 = base64Encode(bytes);
      final audio = web.HTMLAudioElement()
        ..src = 'data:audio/wav;base64,$b64';
      _audio = audio;

      final completer = Completer<void>();
      audio.onended = ((web.Event _) {
        if (!completer.isCompleted) completer.complete();
      }).toJS;
      audio.onerror = ((web.Event _) {
        if (!completer.isCompleted) completer.complete();
      }).toJS;

      await audio.play().toDart;
      await completer.future.timeout(const Duration(seconds: 60), onTimeout: () {});
    } catch (_) {
      // Browser autoplay restriction or audio failure falls back cleanly
    } finally {
      _audio = null;
      onDone();
    }
  }

  @override
  Future<void> speakTextFallback(String text, {required void Function() onDone}) async {
    await stop();
    try {
      final synth = web.window.speechSynthesis;
      synth.cancel();
      final utterance = web.SpeechSynthesisUtterance(text);
      final completer = Completer<void>();
      utterance.onend = ((web.Event _) {
        if (!completer.isCompleted) completer.complete();
      }).toJS;
      utterance.onerror = ((web.Event _) {
        if (!completer.isCompleted) completer.complete();
      }).toJS;
      synth.speak(utterance);
      await completer.future.timeout(const Duration(seconds: 45), onTimeout: () {});
    } catch (_) {}
    onDone();
  }

  @override
  Future<void> stop() async {
    final audio = _audio;
    _audio = null;
    if (audio != null) {
      try {
        audio.pause();
        audio.currentTime = 0;
      } catch (_) {}
    }
    try {
      web.window.speechSynthesis.cancel();
    } catch (_) {}
  }

  @override
  Future<String?> listenOnce() async => null;
}
