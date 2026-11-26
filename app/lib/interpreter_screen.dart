import 'package:flutter/material.dart';

import 'api.dart';
import 'audio_play_button.dart';

/// The interpreter's queue: waiting requests, plus records this interpreter has written.
class InterpreterScreen extends StatefulWidget {
  const InterpreterScreen({super.key, required this.api, required this.onSignOut});

  final ApiClient api;
  final VoidCallback onSignOut;

  @override
  State<InterpreterScreen> createState() => _InterpreterScreenState();
}

class _InterpreterScreenState extends State<InterpreterScreen> {
  List<Map<String, dynamic>> _requests = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _open(Map<String, dynamic> request) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RecordScreen(api: widget.api, request: request),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final waiting = _requests.where((r) => r['status'] == 'waiting').toList();
    final done = _requests.where((r) => r['status'] == 'recorded').toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Interpreter queue'),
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
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              Text('Waiting for an interpreter', style: textTheme.titleMedium),
              const SizedBox(height: 8),
              if (waiting.isEmpty) const Text('No requests are waiting.'),
              for (final r in waiting)
                Card(
                  child: ListTile(
                    title: Text('Request ${r['id']}: ${r['patient_name']}'),
                    subtitle: Text(r['details'] as String, maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(r),
                  ),
                ),
              const SizedBox(height: 24),
              Text('Records you have written', style: textTheme.titleMedium),
              const SizedBox(height: 8),
              if (done.isEmpty) const Text('None yet.'),
              for (final r in done)
                Card(
                  child: ListTile(
                    title: Text('Request ${r['id']}: ${r['patient_name']}'),
                    subtitle: Text('${r['record_label']}\n${r['english_record']}'),
                    isThreeLine: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Where an interpreter reads a request and writes the English record.
class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key, required this.api, required this.request});

  final ApiClient api;
  final Map<String, dynamic> request;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  final _record = TextEditingController();
  final _who = TextEditingController();
  bool _confirmed = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _record.dispose();
    _who.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_record.text.trim().isEmpty || _who.text.trim().isEmpty) {
      setState(() => _error = 'Write the record and add your name and role.');
      return;
    }
    if (!_confirmed) {
      setState(() => _error = 'Tick the box to confirm the record matches what the patient said.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.writeRecord(
        widget.request['id'] as int,
        englishRecord: _record.text.trim(),
        interpreterNameRole: _who.text.trim(),
        confirmed: _confirmed,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final note = r['language_note'] as String?;
    return Scaffold(
      appBar: AppBar(title: Text('Request ${r['id']}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Patient: ${r['patient_name']}', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text(r['details'] as String),
                      if (note != null && note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text('Language noted: $note'),
                      ],
                      const SizedBox(height: 8),
                      if (r['has_audio'] == true) ...[
                        Text('${r['audio_label']}'),
                        const SizedBox(height: 4),
                        AudioPlayButton(
                          loader: () => widget.api.fetchAudio(r['id'] as int),
                          label: "Play the patient's recording",
                        ),
                      ] else
                        const Text('No recording was added.'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Write what the patient said as faithfully as you can. '
                  'Do not add medical conclusions or guesses.',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _record,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(
                  labelText: 'English record of what the patient said',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _who,
                decoration: const InputDecoration(
                  labelText: 'Your name and role',
                  border: OutlineInputBorder(),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _confirmed,
                onChanged: (value) => setState(() => _confirmed = value ?? false),
                title: const Text('I confirm this record matches what the patient said.'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: const Text('Submit English record'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
