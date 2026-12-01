import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/web_files.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snack.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../shell/page_frame.dart';
import '../application/assessment_providers.dart';
import '../data/assessment_models.dart';

/// A teacher marks one student's written and file answers.
class TeacherMarkingPage extends ConsumerStatefulWidget {
  const TeacherMarkingPage({
    super.key,
    required this.assessmentId,
    required this.attemptId,
  });

  final String assessmentId;
  final String attemptId;

  @override
  ConsumerState<TeacherMarkingPage> createState() => _TeacherMarkingPageState();
}

class _TeacherMarkingPageState extends ConsumerState<TeacherMarkingPage> {
  List<MarkItem>? _items;
  Object? _error;
  AttemptRow? _attempt;
  final Map<String, TextEditingController> _points = {};
  final Map<String, TextEditingController> _comments = {};
  final Set<String> _saving = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [..._points.values, ..._comments.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final repo = ref.read(assessmentRepositoryProvider);
      final rows = await repo.attempts(widget.assessmentId);
      AttemptRow? found;
      for (final r in rows) {
        if (r.id == widget.attemptId) found = r;
      }
      if (found == null) throw StateError('missing');
      final items = await repo.markItems(found);
      for (final it in items) {
        final id = it.question.id;
        _points.putIfAbsent(
          id,
          () => TextEditingController(text: it.points == null ? '' : marks(it.points!)),
        );
        _comments.putIfAbsent(
          id,
          () => TextEditingController(text: it.comment ?? ''),
        );
      }
      if (!mounted) return;
      setState(() {
        _attempt = found;
        _items = items;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save(MarkItem it) async {
    final id = it.question.id;
    final raw = _points[id]!.text.trim().replaceAll(',', '.');
    final value = double.tryParse(raw);
    if (value == null || value < 0 || value > it.question.points) {
      showAppSnack(
        context,
        'Marks must be between 0 and ${marks(it.question.points)}.',
        error: true,
      );
      return;
    }
    setState(() => _saving.add(id));
    try {
      await ref.read(assessmentRepositoryProvider).markAnswer(
            widget.attemptId,
            id,
            value,
            _comments[id]!.text.trim(),
          );
      ref.invalidate(attemptsProvider(widget.assessmentId));
      await _load();
      if (mounted) showAppSnack(context, 'Saved');
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _saving.remove(id));
    }
  }

  Future<void> _openFile(String path) async {
    try {
      final url = await ref.read(assessmentRepositoryProvider).answerFileUrl(path);
      openInNewTab(url);
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final items = _items;
    final back = '/teacher/assessments/${widget.assessmentId}';

    return PageFrame(
      maxWidth: 820,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go(back),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Submissions'),
            ),
          ),
          if (items == null && _error == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
            )
          else if (_error != null && items == null)
            EmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Could not open this attempt',
              message: friendlyError(_error!),
              action: AppButton(
                label: 'Try again',
                expand: false,
                style: AppButtonStyle.outlined,
                onPressed: _load,
              ),
            )
          else ...[
            Text(
              _attempt?.studentLabel ?? '',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            if (_attempt?.result != null)
              Text(
                'Score ${marks(_attempt!.result!.score)} / ${marks(_attempt!.result!.maxPoints)}'
                '${_attempt!.result!.fullyMarked ? '' : '  ·  ${_attempt!.result!.pendingManual} to mark'}',
                style: TextStyle(color: p.ink2, fontSize: 15),
              ),
            const SizedBox(height: 18),
            for (var i = 0; i < items!.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _card(i, items[i]),
              ),
          ],
        ],
      ),
    );
  }

  Widget _card(int index, MarkItem it) {
    final p = context.palette;
    final q = it.question;
    final id = q.id;
    final saving = _saving.contains(id);

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Q${index + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
              StatusChip(questionKinds[q.kind] ?? ''),
              StatusChip('${marks(q.points)} marks'),
              if (it.points == null) const StatusChip('To mark', tone: ChipTone.warn),
            ],
          ),
          const SizedBox(height: 8),
          Text(q.body, style: const TextStyle(fontSize: 15.5, height: 1.45)),
          const SizedBox(height: 12),
          if (q.isChoice) ...[
            for (final o in q.options)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(
                      it.selected.contains(o.id)
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked,
                      size: 18,
                      color: it.selected.contains(o.id) ? p.ink : p.ink2,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(o.label)),
                    if (o.isCorrect)
                      Icon(Icons.check_rounded, size: 18, color: p.accent),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Text(
              'Marked automatically: ${marks(it.points ?? 0)} / ${marks(q.points)}',
              style: TextStyle(color: p.ink2, fontWeight: FontWeight.w600),
            ),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.surface2,
                borderRadius: BorderRadius.circular(12),
              ),
              child: it.filePath != null
                  ? Row(
                      children: [
                        Icon(Icons.insert_drive_file_outlined, color: p.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            it.fileName ?? 'File',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TextButton(
                          onPressed: () => _openFile(it.filePath!),
                          child: const Text('Open'),
                        ),
                      ],
                    )
                  : (it.text ?? '').trim().isEmpty
                      ? Text('No answer', style: TextStyle(color: p.ink2))
                      : SelectableText(
                          it.text!,
                          style: const TextStyle(fontSize: 15.5, height: 1.5),
                        ),
            ),
            if ((q.modelAnswer ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Model answer: ${q.modelAnswer}',
                style: TextStyle(color: p.softInk, height: 1.45, fontSize: 14),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _points[id],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Marks',
                      helperText: 'of ${marks(q.points)}',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _comments[id],
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Comment for the student (optional)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: AppButton(
                label: it.points == null ? 'Save marks' : 'Update marks',
                expand: false,
                loading: saving,
                onPressed: () => _save(it),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
