import 'dart:io';
import 'dart:typed_data';

import 'voice_player_base.dart';

class VoicePlayerImpl implements PlatformVoicePlayer {
  Process? _activeProcess;
  File? _tempWav;

  @override
  Future<void> playWavBytes(Uint8List bytes, {required void Function() onDone}) async {
    await stop();
    if (!Platform.isWindows) {
      onDone();
      return;
    }
    try {
      final dir = Directory.systemTemp;
      final file = File('${dir.path}\\aiteacher_tts_${DateTime.now().millisecondsSinceEpoch}.wav');
      await file.writeAsBytes(bytes, flush: true);
      _tempWav = file;

      final escaped = file.path.replaceAll("'", "''");
      _activeProcess = await Process.start('powershell', [
        '-NoProfile',
        '-Command',
        "\$p = New-Object System.Media.SoundPlayer '$escaped'; \$p.PlaySync();",
      ]);
      await _activeProcess!.exitCode;
    } catch (_) {
      // Fallback gracefully without crashing
    } finally {
      await _cleanupTemp();
      _activeProcess = null;
      onDone();
    }
  }

  @override
  Future<void> speakTextFallback(String text, {required void Function() onDone}) async {
    await stop();
    if (!Platform.isWindows) {
      onDone();
      return;
    }
    try {
      final clean = text.replaceAll("'", ' ').replaceAll('\n', ' ');
      _activeProcess = await Process.start('powershell', [
        '-NoProfile',
        '-Command',
        "Add-Type -AssemblyName System.Speech; \$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; \$s.Speak('$clean');",
      ]);
      await _activeProcess!.exitCode;
    } catch (_) {
      // Ignore audio hardware failures
    } finally {
      _activeProcess = null;
      onDone();
    }
  }

  @override
  Future<void> stop() async {
    final proc = _activeProcess;
    _activeProcess = null;
    if (proc != null) {
      try {
        proc.kill(ProcessSignal.sigkill);
      } catch (_) {}
    }
    await _cleanupTemp();
  }

  @override
  Future<String?> listenOnce() async {
    if (!Platform.isWindows) return null;
    try {
      const psScript = r'''
Add-Type -AssemblyName System.Speech
$rec = New-Object System.Speech.Recognition.SpeechRecognitionEngine
$rec.SetInputToDefaultAudioDevice()
$rec.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
$res = $rec.Recognize([TimeSpan]::FromSeconds(6))
if ($res -ne $null) { Write-Output $res.Text }
$rec.Dispose()
''';
      final result = await Process.run(
        'powershell',
        ['-NoProfile', '-Command', psScript],
      ).timeout(const Duration(seconds: 9));
      if (result.exitCode == 0) {
        final out = result.stdout.toString().trim();
        return out.isEmpty ? null : out;
      }
    } catch (_) {
      // Hardware mic or Windows speech recognizer unavailable -> caller displays fallback notice
    }
    return null;
  }

  Future<void> _cleanupTemp() async {
    final f = _tempWav;
    _tempWav = null;
    if (f != null && await f.exists()) {
      try {
        await f.delete();
      } catch (_) {}
    }
  }
}
