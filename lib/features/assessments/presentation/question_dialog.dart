import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../data/assessment_models.dart';

class QuestionDraft {
  const QuestionDraft({
    required this.kind,
    required this.body,
    required this.points,
    required this.topic,
    required this.modelAnswer,
    required this.options,
  });

  final String kind;
  final String body;
  final double points;
  final String topic;
  final String modelAnswer;
  final List<({String label, bool correct})> options;
}

Future<QuestionDraft?> showQuestionDialog(
  BuildContext context, {
  AQuestion? existing,
}) {
  return showDialog<QuestionDraft>(
    context: context,
    builder: (_) => _QuestionDialog(existing: existing),
  );
}

class _OptionRow {
  _OptionRow(String text, this.correct) : controller = TextEditingController(text: text);

  final TextEditingController controller;
  bool correct;
}

class _QuestionDialog extends StatefulWidget {
  const _QuestionDialog({this.existing});

  final AQuestion? existing;

  @override
  State<_QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<_QuestionDialog> {
  final _form = GlobalKey<FormState>();
  late final _body = TextEditingController(text: widget.existing?.body ?? '');
  late final _points = TextEditingController(
    text: widget.existing == null ? '1' : marks(widget.existing!.points),
  );
  late final _topic = TextEditingController(text: widget.existing?.topic ?? '');
  late final _model =
      TextEditingController(text: widget.existing?.modelAnswer ?? '');
  late String _kind = widget.existing?.kind ?? 'mcq';
  late final List<_OptionRow> _options = [
    for (final o in widget.existing?.options ?? const <QOption>[])
      _OptionRow(o.label, o.isCorrect),
    if ((widget.existing?.options ?? const <QOption>[]).isEmpty) ...[
      _OptionRow('', false),
      _OptionRow('', false),
    ],
  ];
  String? _optionError;

  @override
  void dispose() {
    _body.dispose();
    _points.dispose();
    _topic.dispose();
    _model.dispose();
    for (final o in _options) {
      o.controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    var options = <({String label, bool correct})>[];
    if (_kind == 'mcq') {
      options = [
        for (final o in _options)
          if (o.controller.text.trim().isNotEmpty)
            (label: o.controller.text.trim(), correct: o.correct),
      ];
      if (options.length < 2) {
        setState(() => _optionError = 'Add at least two choices.');
        return;
      }
      if (!options.any((o) => o.correct)) {
        setState(() => _optionError = 'Tick at least one correct choice.');
        return;
      }
    }
    Navigator.of(context).pop(
      QuestionDraft(
        kind: _kind,
        body: _body.text.trim(),
        points: double.parse(_points.text.trim().replaceAll(',', '.')),
        topic: _topic.text.trim(),
        modelAnswer: _model.text.trim(),
        options: options,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      backgroundColor: p.surface,
      title: Text(widget.existing == null ? 'Add question' : 'Edit question'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: _kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final e in questionKinds.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() {
                    _kind = v ?? 'mcq';
                    _optionError = null;
                  }),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _body,
                  minLines: 2,
                  maxLines: 8,
                  decoration: const InputDecoration(labelText: 'Question'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Write the question' : null,
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 110,
                      child: TextFormField(
                        controller: _points,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Marks'),
                        validator: (v) {
                          final n = double.tryParse(
                            (v ?? '').trim().replaceAll(',', '.'),
                          );
                          return n == null || n <= 0 ? 'More than 0' : null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _topic,
                        decoration: const InputDecoration(
                          labelText: 'Topic (optional)',
                          helperText: 'Used in the result report',
                        ),
                      ),
                    ),
                  ],
                ),
                if (_kind == 'mcq') ...[
                  const SizedBox(height: 16),
                  Text(
                    'Choices. Tick every correct one.',
                    style: TextStyle(color: p.ink2, fontSize: 13.5),
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < _options.length; i++)
                    Row(
                      children: [
                        Checkbox(
                          value: _options[i].correct,
                          onChanged: (v) =>
                              setState(() => _options[i].correct = v ?? false),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _options[i].controller,
                            decoration: InputDecoration(
                              hintText: 'Choice ${i + 1}',
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          onPressed: _options.length <= 2
                              ? null
                              : () => setState(() {
                                    _options.removeAt(i).controller.dispose();
                                  }),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                      ],
                    ),
                  if (_options.length < 8)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () =>
                            setState(() => _options.add(_OptionRow('', false))),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add a choice'),
                      ),
                    ),
                  if (_optionError != null)
                    Text(
                      _optionError!,
                      style: TextStyle(color: p.danger, fontSize: 13),
                    ),
                ] else ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _model,
                    minLines: 2,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Model answer (only you see it)',
                      helperText: 'Helps you mark faster',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
