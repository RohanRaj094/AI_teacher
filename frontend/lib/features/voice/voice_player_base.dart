import 'dart:typed_data';

abstract class PlatformVoicePlayer {
  Future<void> playWavBytes(Uint8List bytes, {required void Function() onDone});
  Future<void> speakTextFallback(String text, {required void Function() onDone});
  Future<void> stop();
  Future<String?> listenOnce();
}
