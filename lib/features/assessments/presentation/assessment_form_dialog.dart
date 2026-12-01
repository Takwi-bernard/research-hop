import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../data/assessment_models.dart';
import 'assessment_widgets.dart';

class AssessmentFormData {
  const AssessmentFormData({
    required this.title,
    required this.kind,
    required this.instructions,
    required this.opensAt,
    required this.durationMinutes,
    required this.passPercent,
    required this.weight,
    required this.shuffle,
    required this.requiresReview,
  });

  final String title;
  final String kind;
  final String instructions;
  final DateTime opensAt;
  final int durationMinutes;
  final int passPercent;
  final double weight;
  final bool shuffle;
  final bool requiresReview;
}

/// Create (existing == null) or edit the settings of an assessment.
Future<AssessmentFormData?> showAssessmentForm(
  BuildContext context, {
  Assessment? existing,
}) {
  return showDialog<AssessmentFormData>(
    context: context,
    builder: (_) => _AssessmentForm(existing: existing),
  );
}

class _AssessmentForm extends StatefulWidget {
  const _AssessmentForm({this.existing});

  final Assessment? existing;

  @override
  State<_AssessmentForm> createState() => _AssessmentFormState();
}

class _AssessmentFormState extends State<_AssessmentForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _instructions =
      TextEditingController(text: widget.existing?.instructions ?? '');
  late final _duration = TextEditingController(
    text: '${widget.existing?.durationMinutes ?? 30}',
  );
  late final _pass =
      TextEditingController(text: '${widget.existing?.passPercent ?? 50}');
  late final _weight = TextEditingController(
    text: widget.existing == null ? '1' : marks(widget.existing!.weight),
  );
  late String _kind = widget.existing?.kind ?? 'quiz';
  late DateTime? _opens = widget.existing?.opensAt;
  late bool _shuffle = widget.existing?.shuffle ?? true;
  late bool _review = widget.existing?.requiresReview ?? true;
  String? _opensError;

  @override
  void dispose() {
    _title.dispose();
    _instructions.dispose();
    _duration.dispose();
    _pass.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _pickOpens() async {
    final picked = await pickDateTime(context, initial: _opens);
    if (picked != null) {
      setState(() {
        _opens = picked;
        _opensError = null;
      });
    }
  }

  void _submit() {
    final okForm = _form.currentState?.validate() ?? false;
    if (_opens == null) {
      setState(() => _opensError = 'Choose when it opens');
      return;
    }
    if (!okForm) return;
    if (!_opens!.isAfter(DateTime.now())) {
      setState(() => _opensError = 'Choose a time in the future');
      return;
    }
    Navigator.of(context).pop(
      AssessmentFormData(
        title: _title.text.trim(),
        kind: _kind,
        instructions: _instructions.text.trim(),
        opensAt: _opens!,
        durationMinutes: int.parse(_duration.text.trim()),
        passPercent: int.parse(_pass.text.trim()),
        weight: double.parse(_weight.text.trim().replaceAll(',', '.')),
        shuffle: _shuffle,
        requiresReview: _review,
      ),
    );
  }

  String? _intIn(String? v, int min, int max) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < min || n > max) return '$min to $max';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      backgroundColor: p.surface,
      title: Text(widget.existing == null ? 'New assessment' : 'Settings'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: widget.existing == null,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: (v) => (v ?? '').trim().length < 3
                      ? 'At least 3 letters'
                      : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: [
                    for (final e in assessmentKinds.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _kind = v ?? 'quiz'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _instructions,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Instructions for students (optional)',
                  ),
                ),
                const SizedBox(height: 14),
                Text('Opens', style: TextStyle(color: p.ink2, fontSize: 13)),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _pickOpens,
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(
                    _opens == null ? 'Choose day and time' : formatDateTime(_opens!),
                  ),
                ),
                if (_opensError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _opensError!,
                      style: TextStyle(color: p.danger, fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _duration,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Minutes'),
                        validator: (v) => _intIn(v, 1, 600),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _pass,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Pass mark %'),
                        validator: (v) => _intIn(v, 0, 100),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _weight,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Weight',
                          helperText: 'In final grade',
                        ),
                        validator: (v) {
                          final n = double.tryParse(
                            (v ?? '').trim().replaceAll(',', '.'),
                          );
                          return n == null || n < 0 ? 'A number' : null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Different question order per student'),
                  value: _shuffle,
                  onChanged: (v) => setState(() => _shuffle = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Administrator reviews results first'),
                  value: _review,
                  onChanged: (v) => setState(() => _review = v),
                ),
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
        FilledButton(
          onPressed: _submit,
          child: Text(widget.existing == null ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}
