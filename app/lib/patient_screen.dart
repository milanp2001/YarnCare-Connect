import 'package:flutter/material.dart';

import 'api.dart';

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

  Future<void> _submit() async {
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
      );
      _name.clear();
      _details.clear();
      _language.clear();
      setState(() => _consent = false);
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
                  helperText: 'A family member can write this. The patient\'s own words are added by recording (next step).',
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
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _consent,
                onChanged: (value) => setState(() => _consent = value ?? false),
                title: const Text('I agree to save these details so an interpreter can help.'),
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
                      r['status'] == 'waiting'
                          ? 'Waiting for an interpreter'
                          : '${r['record_label']}\n${r['english_record']}',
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
