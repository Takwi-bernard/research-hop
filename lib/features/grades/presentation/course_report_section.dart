import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/async_body.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snack.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../assessments/data/assessment_models.dart';
import '../application/grade_providers.dart';
import '../data/grade_models.dart';
import 'certificate_print.dart';

/// "My result report" on a student's course page: final grade, level,
/// position, strengths by topic, next steps and the certificate.
class CourseReportSection extends ConsumerStatefulWidget {
  const CourseReportSection({super.key, required this.courseId});

  final String courseId;

  @override
  ConsumerState<CourseReportSection> createState() => _CourseReportSectionState();
}

class _CourseReportSectionState extends ConsumerState<CourseReportSection> {
  bool _busy = false;

  Future<void> _issue() async {
    setState(() => _busy = true);
    try {
      await ref.read(gradeRepositoryProvider).issueCertificate(widget.courseId);
      ref.invalidate(standingProvider(widget.courseId));
      if (mounted) showAppSnack(context, 'Your certificate is ready');
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(standingProvider(widget.courseId));
    return AsyncBody<Standing>(
      value: async,
      onRetry: () => ref.invalidate(standingProvider(widget.courseId)),
      builder: (s) {
        if (s.items.isEmpty || s.percent == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: _report(s),
        );
      },
    );
  }

  Widget _report(Standing s) {
    final p = context.palette;
    final percent = s.percent ?? 0;
    final steps = s.nextSteps();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('My result report', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 24,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${percent.toStringAsFixed(0)}%',
                        style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, height: 1),
                      ),
                      const SizedBox(height: 4),
                      Text('Final grade', style: TextStyle(color: p.ink2)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusChip(
                        s.level ?? '',
                        tone: s.passed ? ChipTone.good : ChipTone.bad,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.passed
                            ? 'Passed (pass mark ${s.passPercent}%)'
                            : 'Below the pass mark of ${s.passPercent}%',
                        style: TextStyle(color: p.ink2, fontSize: 14),
                      ),
                    ],
                  ),
                  if (s.rank != null && s.cohort != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${s.rank} of ${s.cohort}',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                        Text('Position in the class', style: TextStyle(color: p.ink2, fontSize: 14)),
                      ],
                    ),
                ],
              ),
              if (!s.complete)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    '${s.pending} assessment${s.pending == 1 ? '' : 's'} of this course '
                    '${s.pending == 1 ? 'is' : 'are'} still to come. Your grade can change.',
                    style: TextStyle(color: p.warnInk, fontSize: 14),
                  ),
                ),
              const SizedBox(height: 18),
              Text('How each assessment counted', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              for (final i in s.items) _bar(
                label: i.taken ? i.title : '${i.title} (not taken)',
                value: i.percent,
                trailing: 'x${marks(i.weight)}',
              ),
              if (s.topics.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('Your strengths by topic', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                for (final t in s.topics)
                  _bar(label: t.topic, value: t.percent, trailing: t.band, topic: t),
              ],
              if (steps.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('What to do next', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final step in steps)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.arrow_right_alt_rounded, color: p.accent),
                        const SizedBox(width: 8),
                        Expanded(child: Text(step, style: const TextStyle(height: 1.45))),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _certificate(s),
      ],
    );
  }

  Widget _bar({
    required String label,
    required double value,
    required String trailing,
    TopicScore? topic,
  }) {
    final p = context.palette;
    final color = topic == null
        ? p.accent
        : (topic.percent >= 70 ? p.accent : (topic.percent >= 50 ? p.gold : p.danger));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              Text(
                '${value.toStringAsFixed(0)}%  ·  $trailing',
                style: TextStyle(color: p.ink2, fontSize: 13.5),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (value / 100).clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                backgroundColor: p.line,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _certificate(Standing s) {
    final p = context.palette;
    final code = s.certificate;

    if (code != null) {
      final cert = ref.watch(certificateProvider(code));
      final settings = ref.watch(siteSettingsProvider);
      final ready = cert.value != null && settings.value != null;
      return SectionCard(
        child: Row(
          children: [
            Icon(Icons.workspace_premium_rounded, color: p.gold, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Your certificate',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  Text('Number $code', style: TextStyle(color: p.ink2, fontSize: 13.5)),
                ],
              ),
            ),
            AppButton(
              label: ready ? 'Open' : 'Loading',
              expand: false,
              onPressed: ready
                  ? () => openCertificate(cert: cert.value!, settings: settings.value!)
                  : null,
            ),
          ],
        ),
      );
    }

    if (s.complete && s.passed) {
      return SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.workspace_premium_rounded, color: p.gold, size: 30),
                const SizedBox(width: 14),
                const Expanded(
                  child: Text(
                    'Congratulations. You earned a certificate.',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AppButton(label: 'Get my certificate', loading: _busy, onPressed: _issue),
          ],
        ),
      );
    }

    final text = !s.complete
        ? 'Your certificate becomes available when every assessment of the course is finished and your final grade is at least ${s.passPercent}%.'
        : 'A certificate needs a final grade of at least ${s.passPercent}%.';
    return Text(text, style: TextStyle(color: p.ink2, fontSize: 14, height: 1.4));
  }
}
