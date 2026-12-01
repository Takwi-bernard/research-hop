import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../shared/widgets/async_body.dart';
import '../../../shared/widgets/status_chip.dart';
import '../application/assessment_providers.dart';
import '../data/assessment_models.dart';
import 'assessment_widgets.dart';

/// What a student sees about one assessment, in one place.
class StudentState {
  const StudentState(this.label, this.tone, [this.note]);

  final String label;
  final ChipTone tone;
  final String? note;
}

AttemptRow? latestAttempt(Assessment a, List<AttemptRow> mine) {
  AttemptRow? latest;
  for (final r in mine) {
    if (r.assessmentId != a.id) continue;
    if (latest == null || r.attemptNo > latest.attemptNo) latest = r;
  }
  return latest;
}

Grant? usableGrant(Assessment a, List<Grant> grants, DateTime now) {
  Grant? best;
  for (final g in grants) {
    if (g.assessmentId != a.id || !g.usable(now)) continue;
    if (best == null || g.opensAt.isBefore(best.opensAt)) best = g;
  }
  return best;
}

StudentState studentStateFor(
  Assessment a,
  List<AttemptRow> mine,
  List<Grant> grants,
  DateTime now,
) {
  final latest = latestAttempt(a, mine);
  if (latest != null && !latest.submitted && now.isBefore(latest.deadlineAt)) {
    return const StudentState('In progress', ChipTone.good);
  }
  final grant = usableGrant(a, grants, now);
  if (grant != null) {
    return now.isBefore(grant.opensAt)
        ? StudentState(
            'Retake scheduled',
            ChipTone.warn,
            'Opens in ${countdownText(grant.opensAt.difference(now))}',
          )
        : const StudentState('Retake open', ChipTone.good);
  }
  if (latest == null) {
    switch (a.phase(now)) {
      case AssessmentPhase.upcoming:
        return StudentState(
          'Opens soon',
          ChipTone.warn,
          'Opens in ${countdownText(a.opensAt.difference(now))}',
        );
      case AssessmentPhase.open:
        return const StudentState('Open now', ChipTone.good);
      case AssessmentPhase.closed:
      case AssessmentPhase.draft:
        return const StudentState('Missed', ChipTone.bad);
    }
  }
  if (a.resultsVisible(now) && latest.result != null) {
    final r = latest.result!;
    return StudentState(
      r.passed == true ? 'Passed' : 'Not passed',
      r.passed == true ? ChipTone.good : ChipTone.bad,
      '${marks(r.score)} / ${marks(r.maxPoints)}',
    );
  }
  return StudentState(
    'Submitted',
    ChipTone.neutral,
    a.released && a.releaseAt != null
        ? 'Results on ${_shortDate(a.releaseAt!)}'
        : 'Results will be shared after marking',
  );
}

String _shortDate(DateTime d) {
  final l = d.toLocal();
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = l.hour.toString().padLeft(2, '0');
  final min = l.minute.toString().padLeft(2, '0');
  return '${l.day} ${m[l.month - 1]}, $h:$min';
}

/// "Assessments" block on a student's course page (enrolled students only).
class StudentAssessmentsSection extends ConsumerWidget {
  const StudentAssessmentsSection({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final async = ref.watch(assessmentsProvider);
    final attempts = ref.watch(myAttemptsProvider).value ?? const <AttemptRow>[];
    final grants = ref.watch(myGrantsProvider).value ?? const <Grant>[];

    return AsyncBody<List<Assessment>>(
      value: async,
      onRetry: () => ref.invalidate(assessmentsProvider),
      builder: (all) {
        final mine = all.where((a) => a.courseId == courseId && a.published).toList()
          ..sort((a, b) => a.opensAt.compareTo(b.opensAt));
        if (mine.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Assessments', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Quizzes, tests and exams for this course.',
                style: TextStyle(color: p.ink2, fontSize: 14),
              ),
              const SizedBox(height: 12),
              NowBuilder(
                builder: (context, now) => Column(
                  children: [
                    for (final a in mine)
                      Builder(
                        builder: (context) {
                          final s = studentStateFor(a, attempts, grants, now);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AssessmentTile(
                              assessment: a,
                              status: StatusChip(s.label, tone: s.tone),
                              trailingNote: s.note,
                              onTap: () => context.go('/student/assessments/${a.id}'),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
