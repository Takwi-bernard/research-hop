import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/async_body.dart';
import '../../../shared/widgets/snack.dart';
import '../application/assessment_providers.dart';
import '../data/assessment_models.dart';
import 'assessment_form_dialog.dart';
import 'assessment_widgets.dart';

/// "Assessments" block shown on a teacher's course page.
class TeacherAssessmentsSection extends ConsumerWidget {
  const TeacherAssessmentsSection({super.key, required this.courseId});

  final String courseId;

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final data = await showAssessmentForm(context);
    if (data == null) return;
    try {
      final id = await ref.read(assessmentRepositoryProvider).create(
            courseId: courseId,
            title: data.title,
            kind: data.kind,
            instructions: data.instructions,
            opensAt: data.opensAt,
            durationMinutes: data.durationMinutes,
            passPercent: data.passPercent,
            weight: data.weight,
          );
      ref.invalidate(assessmentsProvider);
      if (context.mounted) context.go('/teacher/assessments/$id');
    } catch (error) {
      if (context.mounted) showAppSnack(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final async = ref.watch(assessmentsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Assessments',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            AppButton(
              label: 'New',
              expand: false,
              style: AppButtonStyle.outlined,
              leading: const Icon(Icons.add_rounded, size: 18),
              onPressed: () => _create(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AsyncBody<List<Assessment>>(
          value: async,
          onRetry: () => ref.invalidate(assessmentsProvider),
          builder: (all) {
            final mine = all.where((a) => a.courseId == courseId).toList()
              ..sort((a, b) => b.opensAt.compareTo(a.opensAt));
            if (mine.isEmpty) {
              return Text(
                'No assessment yet. Quizzes, tests and exams you create appear here.',
                style: TextStyle(color: p.ink2, fontSize: 15),
              );
            }
            return NowBuilder(
              builder: (context, now) => Column(
                children: [
                  for (final a in mine)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AssessmentTile(
                        assessment: a,
                        status: staffStatusChip(a, now),
                        onTap: () => context.go('/teacher/assessments/${a.id}'),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
