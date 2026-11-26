import 'package:flutter/material.dart';

import 'api.dart';
import 'audio_play_button.dart';
import 'voice_recorder.dart';

// Prototype keyword list. Replace with a reviewed, tested list before real use.
const _urgentWords = [
  'chest pain',
  "can't breathe",
  'cannot breathe',
  'overdose',
  'suicide',
  'want to die',
  'bleeding',
];

class PatientScreen extends StatefulWidget {
  const PatientScreen({super.key, required this.api, required this.onSignOut});

  final ApiClient api;
  final VoidCallback onSignOut;

  @override
  State<PatientScreen> createState() => _PatientScreenState();
}

class _PatientScreenState extends State<PatientScreen> {
  final _name = TextEditingController();
  final _details = TextEditingController();
  final _language = TextEditingController();
  final VoiceRecorder _voice = VoiceRecorder();
  AudioData? _audio;
  bool _recording = false;
  bool _consent = false;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _requests = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _details.dispose();
    _language.dispose();
    _voice.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await widget.api.listRequests();
      if (!mounted) return;
      setState(() {
        _requests = items;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  Future<void> _showMessage(String title, String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      try {
        final audio = await _voice.stop();
        if (!mounted) return;
        setState(() {
          _recording = false;
          _audio = audio;
        });
      } catch (_) {
        if (mounted) {
          setState(() {
            _recording = false;
            _error = 'The recording failed. You can type the details instead.';
          });
        }
      }
      return;
    }
    try {
      final allowed = await _voice.start();
      if (!mounted) return;
      if (!allowed) {
        setState(() => _error = 'Microphone access was not allowed. You can type the details instead.');
        return;
      }
      setState(() {
        _recording = true;
        _audio = null;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Recording is not available here. You can type the details instead.');
    }
  }

  Future<void> _submit() async {
    if (_recording) {
      setState(() => _error = 'Stop the recording first.');
      return;
    }
    if (_name.text.trim().isEmpty || _details.text.trim().isEmpty) {
      setState(() => _error = 'Add a name and a short description.');
      return;
    }
    if (!_consent) {
      setState(() => _error = 'Tick the consent box to save this request.');
      return;
    }
    final lower = _details.text.toLowerCase();
    final urgent = _urgentWords.any(lower.contains);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.createRequest(
        patientName: _name.text.trim(),
        details: _details.text.trim(),
        languageNote: _language.text.trim(),
        consent: _consent,
        audio: _audio,
      );
      _name.clear();
      _details.clear();
      _language.clear();
      setState(() {
        _consent = false;
        _audio = null;
      });
      await _load();
      if (urgent && mounted) {
        await _showMessage(
          'This may be urgent',
          'Tell a member of staff now. If someone is in danger, call 000. '
              'Your request was saved, but this app cannot decide how urgent a case is.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this request?'),
        content: const Text('The details and any recording will be removed. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.deleteRequest(id);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ask for an interpreter'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Refresh', onPressed: _load),
          IconButton(icon: const Icon(Icons.logout), tooltip: 'Sign out', onPressed: widget.onSignOut),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Is this urgent? Tell a member of staff now. In an emergency, call 000. '
                  'This app does not translate, diagnose or decide urgency.',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Patient name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _details,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Why did the patient come in?',
                  helperText: 'A family member can write this.',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _language,
                decoration: const InputDecoration(
                  labelText: 'Language the patient speaks (if you know)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Text("Patient's own words (optional)", style: textTheme.titleSmall),
              const SizedBox(height: 4),
              const Text(
                'Record the patient speaking in their own language. '
                'The app does not translate it. An interpreter will listen.',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _toggleRecording,
                    icon: Icon(_recording ? Icons.stop : Icons.mic),
                    label: Text(
                      _recording ? 'Stop recording' : (_audio == null ? 'Record' : 'Record again'),
                    ),
                  ),
                  if (_recording) const Text('Recording...'),
                  if (_audio != null && !_recording) ...[
                    AudioPlayButton(loader: () async => _audio!, label: 'Play back'),
                    TextButton(
                      onPressed: () => setState(() => _audio = null),
                      child: const Text('Remove recording'),
                    ),
                  ],
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _consent,
                onChanged: (value) => setState(() => _consent = value ?? false),
                title: const Text('I agree to save these details and any recording so an interpreter can help.'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: const Text('Ask for an interpreter'),
              ),
              const SizedBox(height: 24),
              Text('Your requests', style: textTheme.titleMedium),
              const SizedBox(height: 8),
              if (_requests.isEmpty) const Text('No requests yet.'),
              for (final r in _requests)
                Card(
                  child: ListTile(
                    title: Text('Request ${r['id']}: ${r['patient_name']}'),
                    subtitle: Text(
                      '${r['has_audio'] == true ? 'Recording saved. ' : ''}'
                      '${r['status'] == 'waiting' ? 'Waiting for an interpreter' : '${r['record_label']}\n${r['english_record']}'}',
                    ),
                    isThreeLine: r['status'] != 'waiting',
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete request',
                      onPressed: () => _delete(r['id'] as int),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
