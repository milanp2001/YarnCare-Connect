import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'voice_recorder.dart';

/// Plays a recording. [loader] fetches the audio when the button is pressed.
class AudioPlayButton extends StatefulWidget {
  const AudioPlayButton({super.key, required this.loader, this.label = 'Play recording'});

  final Future<AudioData> Function() loader;
  final String label;

  @override
  State<AudioPlayButton> createState() => _AudioPlayButtonState();
}

class _AudioPlayButtonState extends State<AudioPlayButton> {
  final AudioPlayer _player = AudioPlayer();
  bool _loading = false;
  bool _playing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _player.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final audio = await widget.loader();
      await _player.play(BytesSource(audio.bytes, mimeType: audio.baseType));
      if (mounted) setState(() => _playing = true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException
              ? 'Could not load this recording. ${e.message}'
              : 'Could not play this recording. Try recording it again.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: _loading ? null : _toggle,
          icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
          label: Text(_playing ? 'Stop' : widget.label),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
      ],
    );
  }
}
