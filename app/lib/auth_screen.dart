import 'package:flutter/material.dart';

import 'api.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.api, required this.onSignedIn});

  final ApiClient api;
  final VoidCallback onSignedIn;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final TextEditingController _server =
      TextEditingController(text: widget.api.baseUrl);
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();
  String _role = 'patient';
  bool _creating = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter a username and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    widget.api.baseUrl = _server.text.trim();
    try {
      if (_creating) {
        await widget.api.register(
          _username.text.trim(),
          _password.text,
          _role,
          inviteCode: _role == 'patient' ? null : _invite.text.trim(),
        );
      }
      await widget.api.login(_username.text.trim(), _password.text);
      widget.onSignedIn();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('YarnCare Connect')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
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
                  'This app does not translate, diagnose or decide how urgent a '
                  'case is. If someone is in danger, tell staff now or call 000.',
                ),
              ),
              const SizedBox(height: 16),
              Text(_creating ? 'Create an account' : 'Sign in', style: textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: _username,
                decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password (at least 8 characters)',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _submit(),
              ),
              if (_creating) ...[
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'patient', label: Text('Patient or family')),
                    ButtonSegment(value: 'interpreter', label: Text('Interpreter')),
                    ButtonSegment(value: 'staff', label: Text('Staff')),
                  ],
                  selected: {_role},
                  onSelectionChanged: (value) => setState(() => _role = value.first),
                ),
                if (_role != 'patient') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _invite,
                    decoration: const InputDecoration(
                      labelText: 'Invite code (interpreters and staff)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _server,
                decoration: const InputDecoration(
                  labelText: 'Server address',
                  helperText: 'On a real phone, use your computer\'s address on the same Wi-Fi.',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_creating ? 'Create account' : 'Sign in'),
              ),
              TextButton(
                onPressed: _busy ? null : () => setState(() => _creating = !_creating),
                child: Text(_creating ? 'I already have an account' : 'Create an account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
