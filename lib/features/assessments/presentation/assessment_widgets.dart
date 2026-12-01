import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/status_chip.dart';
import '../data/assessment_models.dart';

/// Rebuilds its child every second with the current time (for countdowns).
class NowBuilder extends StatefulWidget {
  const NowBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<NowBuilder> createState() => _NowBuilderState();
}

class _NowBuilderState extends State<NowBuilder> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

/// "2 d 4 h", "3 h 05 min", "12 min 08 s", "45 s".
String countdownText(Duration d) {
  if (d.isNegative) return '0 s';
  final days = d.inDays;
  final hours = d.inHours % 24;
  final minutes = d.inMinutes % 60;
  final seconds = d.inSeconds % 60;
  if (days > 0) return '$days d $hours h';
  if (d.inHours > 0) return '${d.inHours} h ${minutes.toString().padLeft(2, '0')} min';
  if (d.inMinutes > 0) {
    return '$minutes min ${seconds.toString().padLeft(2, '0')} s';
  }
  return '$seconds s';
}

/// "12:05" style clock for the exam timer.
String clockText(Duration d) {
  final total = d.isNegative ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

String windowText(Assessment a) =>
    '${formatDateTime(a.opensAt)}  ·  ${a.durationMinutes} min';

/// Chip for the teacher and admin lists.
Widget staffStatusChip(Assessment a, DateTime now) {
  switch (a.phase(now)) {
    case AssessmentPhase.draft:
      return const StatusChip('Draft');
    case AssessmentPhase.upcoming:
      return const StatusChip('Scheduled', tone: ChipTone.warn);
    case AssessmentPhase.open:
      return const StatusChip('Open now', tone: ChipTone.good);
    case AssessmentPhase.closed:
      if (a.pendingReview) {
        return const StatusChip('Waiting for review', tone: ChipTone.warn);
      }
      if (a.released) return const StatusChip('Results sent', tone: ChipTone.good);
      return const StatusChip('Closed');
  }
}

/// Picks a date and then a time. Returns null when closed.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  DateTime? initial,
  DateTime? first,
}) async {
  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(days: 1));
  final date = await showDatePicker(
    context: context,
    initialDate: start.isBefore(now) ? now : start,
    firstDate: first ?? now,
    lastDate: now.add(const Duration(days: 730)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Asks when results should become visible. Returns null when cancelled.
Future<DateTime?> chooseReleaseTime(BuildContext context) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('When should students see results?'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'now'),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('As soon as the administrator approves'),
          ),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, 'pick'),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('Choose a day and time'),
          ),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return null;
  if (choice == 'now') return DateTime.now();
  return pickDateTime(context);
}

class AssessmentTile extends StatelessWidget {
  const AssessmentTile({
    super.key,
    required this.assessment,
    required this.status,
    required this.onTap,
    this.showCourse = false,
    this.trailingNote,
  });

  final Assessment assessment;
  final Widget status;
  final VoidCallback onTap;
  final bool showCourse;
  final String? trailingNote;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = assessment;
    return SectionCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: p.softBg, shape: BoxShape.circle),
            child: Icon(_iconFor(a.kind), color: p.softInk, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  [
                    kindLabel(a.kind),
                    if (showCourse && a.courseTitle.isNotEmpty) a.courseTitle,
                    windowText(a),
                  ].join('  ·  '),
                  style: TextStyle(color: p.ink2, fontSize: 13.5, height: 1.35),
                ),
                if (trailingNote != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    trailingNote!,
                    style: TextStyle(
                      color: p.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          status,
        ],
      ),
    );
  }
}

IconData _iconFor(String kind) {
  switch (kind) {
    case 'exam':
      return Icons.workspace_premium_outlined;
    case 'test':
      return Icons.fact_check_outlined;
    case 'assignment':
      return Icons.assignment_outlined;
    default:
      return Icons.quiz_outlined;
  }
}

/// A small labelled number, used in result summaries.
class FigureBox extends StatelessWidget {
  const FigureBox({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: p.ink2, fontSize: 13)),
        ],
      ),
    );
  }
}
