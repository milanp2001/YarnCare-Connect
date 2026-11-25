import 'package:flutter/material.dart';

import 'api.dart';
import 'auth_screen.dart';
import 'patient_screen.dart';

void main() => runApp(const YarnCareApp());

class YarnCareApp extends StatelessWidget {
  const YarnCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'YarnCare Connect',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1F6F6B),
        useMaterial3: true,
      ),
      home: const _Gate(),
    );
  }
}

class _Gate extends StatefulWidget {
  const _Gate();

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  final ApiClient _api = ApiClient(baseUrl: defaultBaseUrl());
  bool _signedIn = false;

  void _signOut() {
    _api.signOut();
    setState(() => _signedIn = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_signedIn) {
      return AuthScreen(api: _api, onSignedIn: () => setState(() => _signedIn = true));
    }
    switch (_api.role) {
      case 'patient':
        return PatientScreen(api: _api, onSignOut: _signOut);
      default:
        return _ComingNext(role: _api.role ?? 'user', onSignOut: _signOut);
    }
  }
}

/// Placeholder until the interpreter and staff screens are built.
class _ComingNext extends StatelessWidget {
  const _ComingNext({required this.role, required this.onSignOut});

  final String role;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('YarnCare Connect'),
        actions: [
          IconButton(icon: const Icon(Icons.logout), tooltip: 'Sign out', onPressed: onSignOut),
        ],
      ),
      body: Center(child: Text('The $role screen is built in the next step.')),
    );
  }
}
