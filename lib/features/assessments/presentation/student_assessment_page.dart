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
import 'assessment_widgets.dart';
import 'student_assessments_section.dart';

/// Schedule, start, retake request and results for one assessment.
class StudentAssessmentPage extends ConsumerStatefulWidget {
  const StudentAssessmentPage({super.key, required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<StudentAssessmentPage> createState() =>
      _StudentAssessmentPageState();
}

class _StudentAssessmentPageState extends ConsumerState<StudentAssessmentPage> {
  bool _busy = false;
  String? _reviewAttempt;

  Future<void> _askRetake(Assessment a) async {
    final values = await showFieldsDialog(
      context,
      title: 'Ask for a retake',
      message: 'Tell your teacher what happened. If they agree, they will open '
          'a new window for one more attempt.',
      confirmLabel: 'Send request',
      fields: const [
        DialogField(label: 'Your explanation', maxLines: 5, required: true),
      ],
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(assessmentRepositoryProvider).requestRetake(a.id, values[0]);
      ref.invalidate(myRetakesProvider);
      if (mounted) showAppSnack(context, 'Request sent to your teacher');
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(assessmentProvider(widget.assessmentId));
    return PageFrame(
      maxWidth: 760,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                final a = async.value;
                context.go(
                  a == null ? '/student/courses' : '/student/courses/${a.courseId}',
                );
              },
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Course'),
            ),
          ),
          AsyncBody<Assessment?>(
            value: async,
            onRetry: () => ref.invalidate(assessmentProvider(widget.assessmentId)),
            builder: (a) {
              if (a == null) {
                return const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Not available',
                  message: 'This assessment is not open to you.',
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
    final attempts = (ref.watch(myAttemptsProvider).value ?? const <AttemptRow>[])
        .where((r) => r.assessmentId == a.id)
        .toList();
    final grants = ref.watch(myGrantsProvider).value ?? const <Grant>[];
    final retakes = (ref.watch(myRetakesProvider).value ?? const <RetakeRequest>[])
        .where((r) => r.assessmentId == a.id)
        .toList();

    final all = ref.watch(myAttemptsProvider).value ?? const <AttemptRow>[];
    final state = studentStateFor(a, all, grants, now);
    final latest = latestAttempt(a, attempts);
    final grant = usableGrant(a, grants, now);
    final writing = latest != null && !latest.submitted && now.isBefore(latest.deadlineAt);
    final canStartFirst = latest == null && a.phase(now) == AssessmentPhase.open;
    final canStartGrant = grant != null && !now.isBefore(grant.opensAt);
    final openRequest = retakes.where((r) => r.open).toList();
    final lastAnswered = retakes.where((r) => !r.open).toList();
    final canAsk = !writing &&
        grant == null &&
        openRequest.isEmpty &&
        (latest != null || a.phase(now) == AssessmentPhase.closed);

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
            StatusChip(state.label, tone: state.tone),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${kindLabel(a.kind)}  ·  ${a.courseTitle}',
          style: TextStyle(color: p.ink2, fontSize: 15),
        ),
        const SizedBox(height: 18),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line(Icons.event_rounded, 'Opens ${formatDateTime(a.opensAt)}'),
              _line(
                Icons.timer_outlined,
                '${a.durationMinutes} minutes. Everyone writes in the same window, '
                'so it closes at ${formatDateTime(a.endsAt)} even if you start late.',
              ),
              _line(
                Icons.format_list_numbered_rounded,
                '${a.questionCount} question${a.questionCount == 1 ? '' : 's'}, '
                '${marks(a.totalPoints)} marks. Pass mark ${a.passPercent}%.',
              ),
              _line(
                Icons.visibility_off_outlined,
                'Questions appear one at a time and stay hidden until it opens.',
              ),
              if (a.instructions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(a.instructions, style: const TextStyle(height: 1.5)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (writing || canStartFirst || canStartGrant)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (writing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Time left: ${countdownText(latest!.deadlineAt.difference(now))}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.ink2, fontWeight: FontWeight.w600),
                  ),
                )
              else if (canStartFirst)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Closes in ${countdownText(a.endsAt.difference(now))}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.ink2, fontWeight: FontWeight.w600),
                  ),
                )
              else if (grant != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'Your retake closes in ${countdownText(grant.endsAt.difference(now))}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.ink2, fontWeight: FontWeight.w600),
                  ),
                ),
              AppButton(
                label: writing ? 'Continue' : (canStartGrant ? 'Start retake' : 'Start'),
                onPressed: () => context.go('/student/assessments/${a.id}/take'),
              ),
            ],
          )
        else if (latest == null && a.phase(now) == AssessmentPhase.upcoming)
          _countdownCard(a, now)
        else if (grant != null)
          _info(
            Icons.event_available_rounded,
            'Your retake opens ${formatDateTime(grant.opensAt)} '
            '(in ${countdownText(grant.opensAt.difference(now))}).',
            p.softBg,
            p.softInk,
          ),
        if (openRequest.isNotEmpty) ...[
          const SizedBox(height: 14),
          _info(
            Icons.hourglass_top_rounded,
            'Your retake request is with your teacher. You will get an alert when they answer.',
            p.warnBg,
            p.warnInk,
          ),
        ],
        if (lastAnswered.isNotEmpty && lastAnswered.first.status == 'declined' && grant == null) ...[
          const SizedBox(height: 14),
          _info(
            Icons.info_outline_rounded,
            'Your last retake request was not approved'
            '${(lastAnswered.first.teacherReply ?? '').isEmpty ? '.' : ': ${lastAnswered.first.teacherReply}'}',
            p.surface2,
            p.ink,
          ),
        ],
        if (canAsk) ...[
          const SizedBox(height: 14),
          AppButton(
            label: 'Ask for a retake',
            style: AppButtonStyle.outlined,
            loading: _busy,
            onPressed: () => _askRetake(a),
          ),
        ],
        ..._results(a, attempts, now),
      ],
    );
  }

  Widget _countdownCard(Assessment a, DateTime now) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: p.softBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text('Opens in', style: TextStyle(color: p.softInk)),
          const SizedBox(height: 6),
          Text(
            countdownText(a.opensAt.difference(now)),
            style: TextStyle(
              color: p.softInk,
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _results(Assessment a, List<AttemptRow> attempts, DateTime now) {
    final p = context.palette;
    final submitted = attempts.where((r) => r.submitted || now.isAfter(r.deadlineAt)).toList();
    if (submitted.isEmpty) return const [];
    final visible = a.resultsVisible(now);
    return [
      const SizedBox(height: 26),
      Text('Your results', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      if (!visible)
        _info(
          Icons.lock_clock_outlined,
          a.released && a.releaseAt != null
              ? 'Results will be shown on ${formatDateTime(a.releaseAt!)}.'
              : 'Your answers are in. Results appear after marking and a short review.',
          p.surface2,
          p.ink,
        )
      else
        for (final r in submitted)
          if (r.result != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _resultCard(a, r),
            ),
    ];
  }

  Widget _resultCard(Assessment a, AttemptRow r) {
    final p = context.palette;
    final res = r.result!;
    final open = _reviewAttempt == r.id;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  r.attemptNo > 1 ? 'Retake' : 'Attempt',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              StatusChip(
                res.passed == true ? 'Passed' : 'Not passed',
                tone: res.passed == true ? ChipTone.good : ChipTone.bad,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FigureBox(
                label: 'Score',
                value: '${marks(res.score)} / ${marks(res.maxPoints)}',
              ),
              FigureBox(
                label: 'Percent',
                value: '${res.percent.toStringAsFixed(0)}%',
              ),
              FigureBox(label: 'Pass mark', value: '${a.passPercent}%'),
            ],
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => setState(() => _reviewAttempt = open ? null : r.id),
            child: Text(open ? 'Hide my answers' : 'See my answers'),
          ),
          if (open) _review(r.id),
          if (!open)
            Text(
              'Submitted ${r.submittedAt == null ? '' : formatDateTime(r.submittedAt!)}',
              style: TextStyle(color: p.ink2, fontSize: 13),
            ),
        ],
      ),
    );
  }

  Widget _review(String attemptId) {
    final p = context.palette;
    final async = ref.watch(myResultProvider(attemptId));
    return AsyncBody<StudentResult>(
      value: async,
      onRetry: () => ref.invalidate(myResultProvider(attemptId)),
      builder: (res) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final it in res.items)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.surface2,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Question ${it.position}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        '${marks(it.awarded ?? 0)} / ${marks(it.points)}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(it.body, style: const TextStyle(height: 1.45)),
                  const SizedBox(height: 8),
                  if (it.kind == 'mcq') ...[
                    Text(
                      'You chose: ${it.yourChoices.isEmpty ? 'nothing' : it.yourChoices.join(', ')}',
                      style: TextStyle(color: p.ink2),
                    ),
                    Text(
                      'Correct: ${it.correctChoices.join(', ')}',
                      style: TextStyle(color: p.softInk, fontWeight: FontWeight.w600),
                    ),
                  ] else if (it.yourFile != null)
                    Text('You sent: ${it.yourFile}', style: TextStyle(color: p.ink2))
                  else
                    Text(
                      (it.yourText ?? '').trim().isEmpty
                          ? 'No answer'
                          : 'You wrote: ${it.yourText}',
                      style: TextStyle(color: p.ink2, height: 1.4),
                    ),
                  if ((it.comment ?? '').isNotEmpty && it.comment != 'No answer') ...[
                    const SizedBox(height: 6),
                    Text(
                      'Teacher: ${it.comment}',
                      style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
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
          Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
        ],
      ),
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
