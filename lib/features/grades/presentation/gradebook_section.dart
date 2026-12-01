import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_palette.dart';
import '../../../shared/widgets/async_body.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/status_chip.dart';
import '../application/grade_providers.dart';
import '../data/grade_models.dart';

/// Final grades of the whole class (teachers on their course page).
class GradebookSection extends ConsumerWidget {
  const GradebookSection({super.key, required this.courseId});

  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final async = ref.watch(gradebookProvider(courseId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Final grades', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Weighted average of the assessments whose results were released. '
          'An assessment a student did not take counts as 0.',
          style: TextStyle(color: p.ink2, fontSize: 14, height: 1.4),
        ),
        const SizedBox(height: 12),
        AsyncBody<List<GradeRow>>(
          value: async,
          onRetry: () => ref.invalidate(gradebookProvider(courseId)),
          builder: (rows) {
            if (rows.isEmpty) {
              return Text('No enrolled student yet.', style: TextStyle(color: p.ink2));
            }
            if (rows.every((r) => r.percent == null)) {
              return Text(
                'Final grades appear once results of an assessment are released.',
                style: TextStyle(color: p.ink2, fontSize: 15),
              );
            }
            return Column(
              children: [
                for (var i = 0; i < rows.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SectionCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(color: p.ink2, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              rows[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (rows[i].certificate)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Icon(Icons.workspace_premium_rounded, color: p.gold, size: 20),
                            ),
                          Text(
                            rows[i].percent == null
                                ? '-'
                                : '${rows[i].percent!.toStringAsFixed(0)}%',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(width: 10),
                          if (rows[i].level != null)
                            StatusChip(
                              rows[i].level!,
                              tone: rows[i].level == 'Needs improvement'
                                  ? ChipTone.bad
                                  : ChipTone.good,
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
}
