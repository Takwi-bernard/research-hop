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

/// Every assessment on the platform. Results waiting for review come first.
class AdminAssessmentsPage extends ConsumerStatefulWidget {
  const AdminAssessmentsPage({super.key});

  @override
  ConsumerState<AdminAssessmentsPage> createState() => _AdminAssessmentsPageState();
}

class _AdminAssessmentsPageState extends ConsumerState<AdminAssessmentsPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(assessmentsProvider);
    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            title: 'Assessments',
            subtitle: 'Review results before students see them, and follow every quiz, test and exam.',
            action: AppButton(
              label: 'Certificates',
              expand: false,
              style: AppButtonStyle.outlined,
              leading: const Icon(Icons.workspace_premium_outlined, size: 18),
              onPressed: () => context.go('/admin/assessments/settings'),
            ),
          ),
          AsyncBody<List<Assessment>>(
            value: async,
            onRetry: () => ref.invalidate(assessmentsProvider),
            builder: (all) => NowBuilder(builder: (context, now) => _list(all, now)),
          ),
        ],
      ),
    );
  }

  Widget _list(List<Assessment> all, DateTime now) {
    final review = all.where((a) => a.pendingReview).toList();
    final live = all
        .where((a) =>
            a.published &&
            (a.phase(now) == AssessmentPhase.open ||
                a.phase(now) == AssessmentPhase.upcoming))
        .toList()
      ..sort((a, b) => a.opensAt.compareTo(b.opensAt));
    final done = all
        .where((a) => a.published && a.phase(now) == AssessmentPhase.closed && !a.pendingReview)
        .toList();

    final tabs = [review, live, done];
    final shown = tabs[_tab];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChipTabs(
          labels: const ['To review', 'Open or coming', 'Finished'],
          counts: [review.length, live.length, done.length],
          selected: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 16),
        if (shown.isEmpty)
          EmptyState(
            icon: _tab == 0 ? Icons.task_alt_rounded : Icons.event_busy_outlined,
            title: _tab == 0
                ? 'Nothing to review'
                : (_tab == 1 ? 'Nothing scheduled' : 'Nothing finished yet'),
            message: _tab == 0
                ? 'When a teacher finishes marking, the results wait here for you.'
                : null,
          )
        else
          for (final a in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AssessmentTile(
                assessment: a,
                showCourse: true,
                status: staffStatusChip(a, now),
                onTap: () => context.go('/admin/assessments/${a.id}'),
              ),
            ),
      ],
    );
  }
}

/// One assessment: its results, and approve or send back.
class AdminAssessmentPage extends ConsumerStatefulWidget {
  const AdminAssessmentPage({super.key, required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<AdminAssessmentPage> createState() => _AdminAssessmentPageState();
}

class _AdminAssessmentPageState extends ConsumerState<AdminAssessmentPage> {
  bool _busy = false;

  Future<void> _approve(Assessment a) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Approve and release'),
        children: [
          if (a.releaseAt != null)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'teacher'),
              child: Text('Keep the teacher\'s time (${formatDateTime(a.releaseAt!)})'),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'now'),
            child: const Text('Release now'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'pick'),
            child: const Text('Choose another day and time'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    DateTime? when;
    if (choice == 'now') when = DateTime.now();
    if (choice == 'pick') {
      when = await pickDateTime(context);
      if (when == null) return;
    }
    await _run(
      () => ref.read(assessmentRepositoryProvider).reviewResults(
            a.id,
            approve: true,
            releaseAt: when,
          ),
      'Approved. Students are being told.',
    );
  }

  Future<void> _sendBack(Assessment a) async {
    final values = await showFieldsDialog(
      context,
      title: 'Send back to the teacher',
      message: 'Say what needs a second look.',
      confirmLabel: 'Send back',
      fields: const [DialogField(label: 'Note', maxLines: 4, required: true)],
    );
    if (values == null) return;
    await _run(
      () => ref.read(assessmentRepositoryProvider).reviewResults(
            a.id,
            approve: false,
            note: values[0],
          ),
      'Sent back to the teacher',
    );
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(assessmentProvider(widget.assessmentId));
      ref.invalidate(assessmentsProvider);
      if (mounted) showAppSnack(context, done);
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
      maxWidth: 860,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go('/admin/assessments'),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('All assessments'),
            ),
          ),
          AsyncBody<Assessment?>(
            value: async,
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
    final attempts = ref.watch(attemptsProvider(a.id));
    final marked = attempts.value ?? const <AttemptRow>[];
    final done = marked.where((r) => r.result?.fullyMarked == true).toList();
    final passed = done.where((r) => r.result?.passed == true).length;
    final avg = done.isEmpty
        ? 0.0
        : done.map((r) => r.result!.percent).reduce((x, y) => x + y) / done.length;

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
          '${kindLabel(a.kind)}  ·  ${a.courseTitle}  ·  ${windowText(a)}',
          style: TextStyle(color: p.ink2, fontSize: 15, height: 1.4),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FigureBox(label: 'Attempts', value: '${marked.length}'),
            FigureBox(label: 'Marked', value: '${done.length}'),
            FigureBox(label: 'Passed', value: '$passed'),
            FigureBox(
              label: 'Average',
              value: done.isEmpty ? '-' : '${avg.toStringAsFixed(0)}%',
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (a.pendingReview) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.warnBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'The teacher finished marking. Check the figures below, then approve '
              'or send it back.${a.releaseAt != null ? ' The teacher wants it released ${formatDateTime(a.releaseAt!)}.' : ''}',
              style: TextStyle(color: p.warnInk, height: 1.45),
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            label: 'Approve and release',
            loading: _busy,
            onPressed: () => _approve(a),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Send back to the teacher',
            style: AppButtonStyle.outlined,
            onPressed: _busy ? null : () => _sendBack(a),
          ),
          const SizedBox(height: 22),
        ] else if (a.released)
          Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: Text(
              a.releaseAt != null && a.releaseAt!.isAfter(now)
                  ? 'Approved. Students see results on ${formatDateTime(a.releaseAt!)}.'
                  : 'Results are visible to students.',
              style: TextStyle(color: p.softInk, fontWeight: FontWeight.w700),
            ),
          ),
        Text('Results', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        AsyncBody<List<AttemptRow>>(
          value: attempts,
          onRetry: () => ref.invalidate(attemptsProvider(a.id)),
          builder: (rows) {
            if (rows.isEmpty) {
              return Text(
                'Nobody has taken it yet.',
                style: TextStyle(color: p.ink2, fontSize: 15),
              );
            }
            return Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SectionCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              r.attemptNo > 1
                                  ? '${r.studentLabel} (retake)'
                                  : r.studentLabel,
                              style: const TextStyle(fontWeight: FontWeight.w700),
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
                          ] else
                            const StatusChip('Writing', tone: ChipTone.warn),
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
