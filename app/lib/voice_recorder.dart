import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// A finished recording, ready to upload or play.
class AudioData {
  AudioData({required this.bytes, required this.mimeType});

  final Uint8List bytes;
  final String mimeType;

  /// The type without codec details, for example audio/mp4 instead of audio/mp4;codecs=mp4a.40.2.
  String get baseType => mimeType.split(';').first.trim();

  String get filename => baseType.contains('mp4') || baseType.contains('m4a') ? 'recording.m4a' : 'recording.webm';
}

/// Records the patient's own words. It never transcribes or translates anything.
class VoiceRecorder {
  final AudioRecorder _recorder = AudioRecorder();

  /// Returns false if the person did not allow microphone access.
  Future<bool> start() async {
    if (!await _recorder.hasPermission()) return false;
    var path = '';
    if (!kIsWeb) {
      final dir = await getTemporaryDirectory();
      path = '${dir.path}/yarncare_${DateTime.now().millisecondsSinceEpoch}.m4a';
    }
    await _recorder.start(const RecordConfig(), path: path);
    return true;
  }

  /// Stops recording and returns the audio, or null if nothing was recorded.
  Future<AudioData?> stop() async {
    final path = await _recorder.stop();
    if (path == null || path.isEmpty) return null;
    if (kIsWeb) {
      // On the web the result is a temporary browser address, so read it back as bytes.
      final resp = await http.get(Uri.parse(path));
      final type = resp.headers['content-type'];
      return AudioData(
        bytes: resp.bodyBytes,
        mimeType: (type == null || type.isEmpty) ? 'audio/webm' : type,
      );
    }
    final bytes = await File(path).readAsBytes();
    return AudioData(bytes: bytes, mimeType: 'audio/mp4');
  }

  Future<void> dispose() => _recorder.dispose();
}
