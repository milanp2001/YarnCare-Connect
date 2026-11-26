import 'package:flutter/material.dart';

import 'api.dart';
import 'audio_play_button.dart';

/// Staff see only requests an interpreter has finished, labelled as interpreter-written.
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key, required this.api, required this.onSignOut});

  final ApiClient api;
  final VoidCallback onSignOut;

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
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

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Interpreter records'),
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
                  'A person wrote each record below. The app did not translate or diagnose. '
                  'Staff decide how urgent a case is.',
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              const SizedBox(height: 16),
              if (_requests.isEmpty) const Text('No interpreter records yet.'),
              for (final r in _requests)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Request ${r['id']}: ${r['patient_name']}', style: textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text('Reason given: ${r['details']}'),
                        if ((r['language_note'] as String?)?.isNotEmpty ?? false)
                          Text('Language noted: ${r['language_note']}'),
                        const SizedBox(height: 8),
                        Text('${r['record_label']}', style: textTheme.labelLarge),
                        const SizedBox(height: 4),
                        Text('${r['english_record']}'),
                        const SizedBox(height: 4),
                        if (r['has_audio'] == true) ...[
                          Text('${r['audio_label']}', style: textTheme.bodySmall),
                          const SizedBox(height: 4),
                          AudioPlayButton(
                            loader: () => widget.api.fetchAudio(r['id'] as int),
                            label: "Play the patient's recording",
                          ),
                        ] else
                          Text('No recording was added.', style: textTheme.bodySmall),
                      ],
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
