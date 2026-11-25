import 'package:flutter/material.dart';

/// One question the person wants to ask.
/// [confirmed] is false until the person ticks it, so the app can always
/// tell "entered by you" apart from "confirmed by you".
class Question {
  Question(this.text);
  String text;
  bool confirmed = false;
}

/// The first prototype screen, kept from the discharge scope so its tests still run.
class QuestionBuilderPage extends StatefulWidget {
  const QuestionBuilderPage({super.key});

  @override
  State<QuestionBuilderPage> createState() => _QuestionBuilderPageState();
}

class _QuestionBuilderPageState extends State<QuestionBuilderPage> {
  final _controller = TextEditingController();
  final List<Question> _questions = [];

  // Prototype safety rules. Replace with a tested list before real use.
  static const _emergencyWords = [
    'chest pain',
    "can't breathe",
    'cannot breathe',
    'overdose',
    'suicide',
    'want to die',
  ];
  static const _doseWords = [
    'dose',
    'how much should i take',
    'how many tablets',
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _showSafetyDialog(String title, String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _addQuestion() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final lower = text.toLowerCase();

    if (_emergencyWords.any(lower.contains)) {
      await _showSafetyDialog(
        'This may be urgent',
        'If you or someone else is in danger, call 000 now. '
            'For emotional support, call Lifeline on 13 11 14. '
            'This app cannot help in an emergency.',
      );
      return;
    }

    if (_doseWords.any(lower.contains)) {
      await _showSafetyDialog(
        'Ask your doctor or pharmacist',
        'This app cannot tell you how much medicine to take. '
            'We saved your question so you can ask your doctor or pharmacist.',
      );
    }

    if (!mounted) return;
    setState(() {
      _questions.add(Question(text));
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Question builder')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'This app helps you prepare questions. It does not give '
                    'medical advice or diagnose. In an emergency, call 000.',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _controller,
                  decoration: const InputDecoration(
                    labelText: 'What do you want to ask?',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _addQuestion(),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _addQuestion,
                  icon: const Icon(Icons.add),
                  label: const Text('Add question'),
                ),
                const SizedBox(height: 24),
                Text('Your questions', style: textTheme.titleMedium),
                const SizedBox(height: 8),
                Expanded(
                  child: _questions.isEmpty
                      ? const Text(
                          'No questions yet. Type one above and press '
                          'Add question.',
                        )
                      : ListView.builder(
                          itemCount: _questions.length,
                          itemBuilder: (context, index) {
                            final q = _questions[index];
                            return Card(
                              child: ListTile(
                                leading: Checkbox(
                                  value: q.confirmed,
                                  onChanged: (value) => setState(
                                    () => q.confirmed = value ?? false,
                                  ),
                                ),
                                title: Text(q.text),
                                subtitle: Text(
                                  q.confirmed
                                      ? 'Confirmed by you'
                                      : 'Entered by you, not yet confirmed',
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'Delete question',
                                  onPressed: () => setState(
                                    () => _questions.removeAt(index),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
