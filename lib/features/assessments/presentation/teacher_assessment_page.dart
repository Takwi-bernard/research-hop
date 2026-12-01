import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/async_body.dart';
import '../../../shared/widgets/dialogs.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snack.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../shell/page_frame.dart';
import '../application/assessment_providers.dart';
import '../data/assessment_models.dart';
import 'assessment_form_dialog.dart';
import 'assessment_widgets.dart';
import 'question_dialog.dart';

/// Where a teacher builds, schedules and marks one assessment.
class TeacherAssessmentPage extends ConsumerStatefulWidget {
  const TeacherAssessmentPage({super.key, required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<TeacherAssessmentPage> createState() =>
      _TeacherAssessmentPageState();
}

class _TeacherAssessmentPageState extends ConsumerState<TeacherAssessmentPage> {
  bool _busy = false;
  bool _finalized = false;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(assessmentProvider(widget.assessmentId));
      ref.invalidate(questionsProvider(widget.assessmentId));
      ref.invalidate(attemptsProvider(widget.assessmentId));
      ref.invalidate(assessmentsProvider);
      if (mounted && done != null) showAppSnack(context, done);
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editSettings(Assessment a) async {
    final data = await showAssessmentForm(context, existing: a);
    if (data == null) return;
    await _run(
      () => ref.read(assessmentRepositoryProvider).updateSettings(
            a.id,
            title: data.title,
            kind: data.kind,
            instructions: data.instructions,
            opensAt: data.opensAt,
            durationMinutes: data.durationMinutes,
            passPercent: data.passPercent,
            weight: data.weight,
            shuffle: data.shuffle,
            requiresReview: data.requiresReview,
          ),
      done: 'Saved',
    );
  }

  Future<void> _publish(Assessment a) async {
    final ok = await confirmDialog(
      context,
      title: 'Publish this assessment?',
      message: 'Students are told when it opens. Questions stay hidden until '
          '${formatDateTime(a.opensAt)}, and you can still edit them until then.',
      confirmLabel: 'Publish',
    );
    if (!ok) return;
    await _run(
      () => ref.read(assessmentRepositoryProvider).setPublished(a.id, true),
      done: 'Published',
    );
  }

  Future<void> _unpublish(Assessment a) async {
    await _run(
      () => ref.read(assessmentRepositoryProvider).setPublished(a.id, false),
      done: 'Back to draft',
    );
  }

  Future<void> _delete(Assessment a) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete this assessment?',
      message: 'Its questions are deleted too. This cannot be undone.',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ref.read(assessmentRepositoryProvider).delete(a.id);
      ref.invalidate(assessmentsProvider);
      if (mounted) context.go('/teacher/courses/${a.courseId}');
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showAppSnack(context, friendlyError(error), error: true);
      }
    }
  }

  Future<void> _addQuestion(Assessment a, int count) async {
    final draft = await showQuestionDialog(context);
    if (draft == null) return;
    await _run(
      () => ref.read(assessmentRepositoryProvider).saveQuestion(
            assessmentId: a.id,
            position: count + 1,
            kind: draft.kind,
            body: draft.body,
            points: draft.points,
            topic: draft.topic,
            modelAnswer: draft.modelAnswer,
            options: draft.options,
          ),
    );
  }

  Future<void> _editQuestion(Assessment a, AQuestion q) async {
    final draft = await showQuestionDialog(context, existing: q);
    if (draft == null) return;
    await _run(
      () => ref.read(assessmentRepositoryProvider).saveQuestion(
            id: q.id,
            assessmentId: a.id,
            position: q.position,
            kind: draft.kind,
            body: draft.body,
            points: draft.points,
            topic: draft.topic,
            modelAnswer: draft.modelAnswer,
            options: draft.options,
          ),
    );
  }

  Future<void> _deleteQuestion(AQuestion q) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete this question?',
      message: q.body.length > 80 ? '${q.body.substring(0, 80)}...' : q.body,
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!ok) return;
    await _run(() => ref.read(assessmentRepositoryProvider).deleteQuestion(q.id));
  }

  Future<void> _finish(Assessment a) async {
    final when = await chooseReleaseTime(context);
    if (when == null || !mounted) return;
    await _run(
      () => ref.read(assessmentRepositoryProvider).finishMarking(a.id, when),
      done: a.requiresReview
          ? 'Sent to the administrator for review'
          : 'Results released',
    );
  }

  Future<void> _answerRetake(RetakeRequest r, Assessment a, bool approve) async {
    DateTime? opens;
    String reply = '';
    if (approve) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Retake for ${r.studentLabel}'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'now'),
              child: Text('Open now (${a.durationMinutes} minutes)'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'pick'),
              child: const Text('Choose a day and time'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      opens = choice == 'now' ? DateTime.now() : await pickDateTime(context);
      if (opens == null) return;
    }
    if (!mounted) return;
    final values = await showFieldsDialog(
      context,
      title: approve ? 'Message to the student' : 'Why not?',
      confirmLabel: approve ? 'Approve' : 'Decline',
      fields: [
        DialogField(label: approve ? 'Message (optional)' : 'Reason', maxLines: 3),
      ],
    );
    if (values == null) return;
    reply = values[0];
    await _run(
      () => ref.read(assessmentRepositoryProvider).answerRetake(
            r.id,
            approve: approve,
            opensAt: opens,
            reply: reply,
          ),
      done: approve ? 'Retake approved' : 'Request declined',
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncA = ref.watch(assessmentProvider(widget.assessmentId));

    return PageFrame(
      maxWidth: 860,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                final a = asyncA.value;
                context.go(a == null
                    ? '/teacher/courses'
                    : '/teacher/courses/${a.courseId}');
              },
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Course'),
            ),
          ),
          AsyncBody<Assessment?>(
            value: asyncA,
            onRetry: () => ref.invalidate(assessmentProvider(widget.assessmentId)),
            builder: (a) {
              if (a == null) {
                return const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Assessment not found',
                );
              }
              return NowBuilder(builder: (context, now) => _body(a, now));
            },
          ),
        ],
      ),
    );
  }

  Widget _body(Assessment a, DateTime now) {
    final p = context.palette;
    final phase = a.phase(now);
    final editable = now.isBefore(a.opensAt);

    if (phase == AssessmentPhase.closed && !_finalized) {
      _finalized = true;
      ref
          .read(assessmentRepositoryProvider)
          .finalizeExpired(a.id)
          .then((_) => ref.invalidate(attemptsProvider(a.id)))
          .catchError((_) {});
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(a.title, style: Theme.of(context).textTheme.headlineMedium),
            ),
            const SizedBox(width: 10),
            staffStatusChip(a, now),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${kindLabel(a.kind)}  ·  ${a.courseTitle}',
          style: TextStyle(color: p.ink2, fontSize: 15),
        ),
        const SizedBox(height: 16),
        _settingsCard(a, now, editable),
        const SizedBox(height: 24),
        if (phase == AssessmentPhase.draft || phase == AssessmentPhase.upcoming)
          _questionsBlock(a, editable),
        if (phase == AssessmentPhase.draft) ...[
          const SizedBox(height: 18),
          AppButton(
            label: 'Publish',
            loading: _busy,
            onPressed: () => _publish(a),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Delete assessment',
            style: AppButtonStyle.text,
            onPressed: _busy ? null : () => _delete(a),
          ),
        ],
        if (phase == AssessmentPhase.upcoming) ...[
          const SizedBox(height: 18),
          AppButton(
            label: 'Back to draft',
            style: AppButtonStyle.outlined,
            onPressed: _busy ? null : () => _unpublish(a),
          ),
        ],
        if (phase == AssessmentPhase.open || phase == AssessmentPhase.closed)
          _afterOpen(a, phase, now),
      ],
    );
  }

  Widget _settingsCard(Assessment a, DateTime now, bool editable) {
    final p = context.palette;
    final phase = a.phase(now);
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Schedule and rules',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (editable)
                TextButton(
                  onPressed: _busy ? null : () => _editSettings(a),
                  child: const Text('Edit'),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _line(Icons.event_rounded, 'Opens ${formatDateTime(a.opensAt)}'),
          _line(
            Icons.timer_outlined,
            '${a.durationMinutes} minutes, same window for everyone (closes ${formatDateTime(a.endsAt)})',
          ),
          _line(
            Icons.flag_outlined,
            'Pass mark ${a.passPercent}%  ·  weight ${marks(a.weight)} in the final grade',
          ),
          _line(
            Icons.shuffle_rounded,
            a.shuffle ? 'Each student gets a different order' : 'Same order for all',
          ),
          _line(
            Icons.verified_user_outlined,
            a.requiresReview
                ? 'The administrator reviews results before students see them'
                : 'Results go straight to students',
          ),
          if (a.instructions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(a.instructions, style: TextStyle(color: p.ink2, height: 1.45)),
          ],
          if (phase == AssessmentPhase.upcoming)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Opens in ${countdownText(a.opensAt.difference(now))}. Students cannot see the questions before then.',
                style: TextStyle(color: p.softInk, fontWeight: FontWeight.w600),
              ),
            ),
          if (a.reviewNote != null && a.resultState == 'hidden')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Administrator note: ${a.reviewNote}',
                style: TextStyle(color: p.warnInk, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }

  Widget _line(IconData icon, String text) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: p.ink2),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
        ],
      ),
    );
  }

  Widget _questionsBlock(Assessment a, bool editable) {
    final p = context.palette;
    final async = ref.watch(questionsProvider(a.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Questions',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (editable)
              AppButton(
                label: 'Add',
                expand: false,
                style: AppButtonStyle.outlined,
                leading: const Icon(Icons.add_rounded, size: 18),
                onPressed: _busy
                    ? null
                    : () => _addQuestion(a, async.value?.length ?? 0),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Total ${marks(a.totalPoints)} marks. Choice questions are marked automatically; '
          'the others are marked by you after the assessment.',
          style: TextStyle(color: p.ink2, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 12),
        AsyncBody<List<AQuestion>>(
          value: async,
          onRetry: () => ref.invalidate(questionsProvider(a.id)),
          builder: (qs) {
            if (qs.isEmpty) {
              return Text(
                'No question yet. Tap Add to write the first one.',
                style: TextStyle(color: p.ink2),
              );
            }
            return Column(
              children: [
                for (var i = 0; i < qs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SectionCard(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Q${i + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    StatusChip(questionKinds[qs[i].kind] ?? ''),
                                    StatusChip('${marks(qs[i].points)} marks'),
                                    if ((qs[i].topic ?? '').isNotEmpty)
                                      StatusChip(qs[i].topic!),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  qs[i].body,
                                  style: const TextStyle(fontSize: 15.5, height: 1.45),
                                ),
                                for (final o in qs[i].options)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Row(
                                      children: [
                                        Icon(
                                          o.isCorrect
                                              ? Icons.check_circle_rounded
                                              : Icons.radio_button_unchecked,
                                          size: 18,
                                          color: o.isCorrect ? p.accent : p.ink2,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(o.label)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (editable)
                            PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') _editQuestion(a, qs[i]);
                                if (v == 'delete') _deleteQuestion(qs[i]);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'delete', child: Text('Delete')),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _afterOpen(Assessment a, AssessmentPhase phase, DateTime now) {
    final p = context.palette;
    final attempts = ref.watch(attemptsProvider(a.id));
    final retakes = ref.watch(retakeRequestsProvider(a.id));
    final open = (retakes.value ?? const <RetakeRequest>[]).where((r) => r.open).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phase == AssessmentPhase.open)
          SectionCard(
            child: Row(
              children: [
                Icon(Icons.timer_outlined, color: p.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Open now. Closes in ${countdownText(a.endsAt.difference(now))}.',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        if (open.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('Retake requests', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          for (final r in open)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.studentLabel,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    Text(
                      timeAgo(r.createdAt),
                      style: TextStyle(color: p.ink2, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(r.reason, style: const TextStyle(height: 1.45)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        AppButton(
                          label: 'Approve',
                          expand: false,
                          onPressed: _busy ? null : () => _answerRetake(r, a, true),
                        ),
                        AppButton(
                          label: 'Decline',
                          expand: false,
                          style: AppButtonStyle.outlined,
                          onPressed: _busy ? null : () => _answerRetake(r, a, false),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text('Submissions', style: Theme.of(context).textTheme.titleLarge),
            ),
            IconButton(
              tooltip: 'Refresh',
              onPressed: () => ref.invalidate(attemptsProvider(a.id)),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AsyncBody<List<AttemptRow>>(
          value: attempts,
          onRetry: () => ref.invalidate(attemptsProvider(a.id)),
          builder: (rows) {
            if (rows.isEmpty) {
              return Text(
                'Nobody has started yet.',
                style: TextStyle(color: p.ink2, fontSize: 15),
              );
            }
            final waiting = rows.where((r) => r.result?.fullyMarked != true).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${rows.length} attempt${rows.length == 1 ? '' : 's'}'
                  '${waiting > 0 ? '  ·  $waiting still to mark' : '  ·  all marked'}',
                  style: TextStyle(color: p.ink2, fontSize: 14),
                ),
                const SizedBox(height: 10),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SectionCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      onTap: r.submitted
                          ? () => context.go(
                                '/teacher/assessments/${a.id}/attempt/${r.id}',
                              )
                          : null,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.attemptNo > 1
                                      ? '${r.studentLabel} (retake)'
                                      : r.studentLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15.5,
                                  ),
                                ),
                                Text(
                                  r.submitted
                                      ? 'Submitted ${formatDateTime(r.submittedAt!)}'
                                      : 'Still writing',
                                  style: TextStyle(color: p.ink2, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          if (r.result != null && r.submitted) ...[
                            Text(
                              '${marks(r.result!.score)} / ${marks(r.result!.maxPoints)}',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(width: 10),
                            r.result!.fullyMarked
                                ? StatusChip(
                                    r.result!.passed == true ? 'Passed' : 'Not passed',
                                    tone: r.result!.passed == true
                                        ? ChipTone.good
                                        : ChipTone.bad,
                                  )
                                : const StatusChip('To mark', tone: ChipTone.warn),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right_rounded, color: p.ink2),
                          ] else
                            const StatusChip('Writing', tone: ChipTone.warn),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                if (phase == AssessmentPhase.closed) _finishCard(a, rows),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _finishCard(Assessment a, List<AttemptRow> rows) {
    final p = context.palette;
    if (a.pendingReview) {
      return _info(
        Icons.hourglass_top_rounded,
        'Sent to the administrator for review. You will get an alert when it is approved or sent back.',
        p.warnBg,
        p.warnInk,
      );
    }
    if (a.released) {
      return _info(
        Icons.check_circle_rounded,
        a.releaseAt != null && a.releaseAt!.isAfter(DateTime.now())
            ? 'Approved. Students see results on ${formatDateTime(a.releaseAt!)}.'
            : 'Results are visible to students.',
        p.softBg,
        p.softInk,
      );
    }
    final waiting = rows.where((r) => r.result?.fullyMarked != true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          label: a.requiresReview ? 'Marking done: send for review' : 'Marking done: release results',
          loading: _busy,
          onPressed: waiting > 0 ? null : () => _finish(a),
        ),
        if (waiting > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Mark the $waiting attempt${waiting == 1 ? '' : 's'} marked "To mark" first.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.ink2, fontSize: 14),
            ),
          ),
      ],
    );
  }

  Widget _info(IconData icon, String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Icon(icon, color: fg),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: fg, height: 1.4))),
        ],
      ),
    );
  }
}
