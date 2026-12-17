import 'dart:typed_data';

import 'voice_player_base.dart';

class VoicePlayerImpl implements PlatformVoicePlayer {
  @override
  Future<void> playWavBytes(Uint8List bytes, {required void Function() onDone}) async {
    onDone();
  }

  @override
  Future<void> speakTextFallback(String text, {required void Function() onDone}) async {
    onDone();
  }

  @override
  Future<void> stop() async {}

  @override
  Future<String?> listenOnce() async => null;
}
