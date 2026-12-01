import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/web_files.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/dialogs.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/snack.dart';
import '../../shell/page_frame.dart';
import '../application/assessment_providers.dart';
import '../data/assessment_models.dart';
import '../data/assessment_repository.dart';
import 'assessment_widgets.dart';

const _answerFileTypes = <String, String>{
  'pdf': 'application/pdf',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'xls': 'application/vnd.ms-excel',
  'csv': 'text/csv',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};

/// The exam room: one question at a time, a server-checked countdown, and
/// answers saved as the student works.
class TakeAssessmentPage extends ConsumerStatefulWidget {
  const TakeAssessmentPage({super.key, required this.assessmentId});

  final String assessmentId;

  @override
  ConsumerState<TakeAssessmentPage> createState() => _TakeAssessmentPageState();
}

class _TakeAssessmentPageState extends ConsumerState<TakeAssessmentPage> {
  String? _attemptId;
  String _title = '';
  Object? _error;
  bool _loading = true;
  bool _submitting = false;
  bool _ended = false;

  List<bool> _answered = const [];
  TakeQuestion? _q;
  int _pos = 1;
  final Set<String> _selected = {};
  final TextEditingController _text = TextEditingController();
  String? _fileName;
  double? _uploadFraction;

  DateTime? _deadline;
  Duration _offset = Duration.zero; // server time minus this device's time
  Timer? _tick;
  Timer? _debounce;
  Duration _left = Duration.zero;
  String _saveNote = '';

  @override
  void initState() {
    super.initState();
    _begin();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  AssessmentRepository get _repo => ref.read(assessmentRepositoryProvider);

  Future<void> _begin() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final id = await _repo.startAttempt(widget.assessmentId);
      if (id == null) return _leave('Time is over for this attempt.');
      _attemptId = id;
      final ov = await _repo.overview(id);
      if (ov == null) return _leave('This attempt is finished.');
      _answered = ov.answered;
      _sync(ov.deadline, ov.serverNow);
      final a = await ref.read(assessmentProvider(widget.assessmentId).future);
      _title = a?.title ?? '';
      await _show(1);
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _sync(DateTime deadline, DateTime serverNow) {
    _deadline = deadline;
    _offset = serverNow.difference(DateTime.now());
    _left = deadline.difference(DateTime.now().add(_offset));
  }

  void _onTick() {
    final d = _deadline;
    if (d == null || _ended || !mounted) return;
    final left = d.difference(DateTime.now().add(_offset));
    setState(() => _left = left);
    if (left <= Duration.zero && !_submitting) _finish(auto: true);
  }

  Future<void> _show(int pos) async {
    final id = _attemptId;
    if (id == null) return;
    final q = await _repo.question(id, pos);
    if (q == null) return _leave('Time is over for this attempt.');
    _sync(q.deadline, q.serverNow);
    if (!mounted) return;
    setState(() {
      _q = q;
      _pos = pos;
      _selected
        ..clear()
        ..addAll(q.selected);
      _text.text = q.text ?? '';
      _fileName = q.fileName;
      _uploadFraction = null;
      _saveNote = '';
    });
  }

  void _leave(String message) {
    if (_ended) return;
    _ended = true;
    _tick?.cancel();
    if (!mounted) return;
    ref.invalidate(myAttemptsProvider);
    showAppSnack(context, message);
    context.go('/student/assessments/${widget.assessmentId}');
  }

  void _markAnswered(bool value) {
    final i = _pos - 1;
    if (i >= 0 && i < _answered.length && _answered[i] != value) {
      setState(() {
        _answered = [..._answered]..[i] = value;
      });
    }
  }

  Future<void> _save() async {
    final q = _q;
    final id = _attemptId;
    if (q == null || id == null || q.kind == 'file') return;
    setState(() => _saveNote = 'Saving...');
    try {
      final ok = await _repo.saveAnswer(
        id,
        q.id,
        text: q.kind == 'mcq' ? null : _text.text,
        selected: q.kind == 'mcq' ? _selected.toList() : null,
      );
      if (!ok) return _leave('Time is over. Your answers were saved.');
      if (mounted) setState(() => _saveNote = 'Saved');
    } catch (e) {
      if (mounted) {
        setState(() => _saveNote = 'Not saved - check your connection');
      }
    }
  }

  Future<void> _flush() async {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      await _save();
    }
  }

  void _onText(String value) {
    _markAnswered(value.trim().isNotEmpty);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _save);
    setState(() => _saveNote = '');
  }

  void _toggle(String optionId) {
    final q = _q;
    if (q == null) return;
    setState(() {
      if (q.multiple) {
        if (!_selected.remove(optionId)) _selected.add(optionId);
      } else {
        _selected
          ..clear()
          ..add(optionId);
      }
    });
    _markAnswered(_selected.isNotEmpty);
    _save();
  }

  Future<void> _pickAnswerFile() async {
    final q = _q;
    final id = _attemptId;
    if (q == null || id == null) return;
    try {
      final file = await pickFile(extensions: _answerFileTypes.keys.toList());
      if (file == null) return;
      final mime = _answerFileTypes[file.extension];
      if (mime == null) {
        if (mounted) {
          showAppSnack(context, 'Choose a PDF, Word, Excel, CSV or picture.', error: true);
        }
        return;
      }
      if (file.bytes.length > 20 * 1024 * 1024) {
        if (mounted) showAppSnack(context, 'Files can be up to 20 MB.', error: true);
        return;
      }
      setState(() => _uploadFraction = 0);
      final path = await _repo.uploadAnswerFile(
        assessmentId: widget.assessmentId,
        bytes: file.bytes,
        mimeType: mime,
        extension: file.extension,
        onProgress: (f) {
          if (mounted) setState(() => _uploadFraction = f);
        },
      );
      final ok = await _repo.saveFileAnswer(id, q.id, path, file.name);
      if (!ok) return _leave('Time is over.');
      if (mounted) {
        setState(() {
          _fileName = file.name;
          _uploadFraction = null;
        });
        _markAnswered(true);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _uploadFraction = null);
        showAppSnack(context, friendlyError(error), error: true);
      }
    }
  }

  Future<void> _go(int pos) async {
    final total = _q?.total ?? 0;
    if (pos < 1 || pos > total || pos == _pos) return;
    try {
      await _flush();
      await _show(pos);
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    }
  }

  Future<void> _confirmSubmit() async {
    final missing = _answered.where((a) => !a).length;
    final ok = await confirmDialog(
      context,
      title: 'Submit your answers?',
      message: missing > 0
          ? 'You have $missing question${missing == 1 ? '' : 's'} without an answer. '
              'You cannot change anything after you submit.'
          : 'You cannot change anything after you submit.',
      confirmLabel: 'Submit',
    );
    if (ok) await _finish(auto: false);
  }

  Future<void> _finish({required bool auto}) async {
    if (_submitting || _ended) return;
    final id = _attemptId;
    if (id == null) return;
    setState(() => _submitting = true);
    try {
      await _flush();
      await _repo.submit(id);
      _leave(auto ? 'Time is up. Your answers were submitted.' : 'Submitted. Well done!');
    } catch (error) {
      if (mounted) {
        setState(() => _submitting = false);
        showAppSnack(context, friendlyError(error), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _q;

    Widget content;
    if (_loading) {
      content = const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
      );
    } else if (_error != null || q == null) {
      content = EmptyState(
        icon: Icons.lock_clock_outlined,
        title: 'Cannot start now',
        message: _error == null ? 'Please try again.' : friendlyError(_error!),
        action: AppButton(
          label: 'Back',
          expand: false,
          style: AppButtonStyle.outlined,
          onPressed: () => context.go('/student/assessments/${widget.assessmentId}'),
        ),
      );
    } else {
      content = _exam(p, q);
    }

    return PageFrame(maxWidth: 720, child: content);
  }

  Widget _exam(AppPalette p, TakeQuestion q) {
    final urgent = _left < const Duration(minutes: 5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: urgent ? p.dangerBg : p.softBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.timer_outlined,
                    size: 18,
                    color: urgent ? p.danger : p.softInk,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    clockText(_left),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: urgent ? p.danger : p.softInk,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: _answered.isEmpty
                ? 0
                : _answered.where((a) => a).length / _answered.length,
            minHeight: 6,
            backgroundColor: p.line,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < q.total; i++)
              _numberChip(p, i + 1, i < _answered.length && _answered[i]),
          ],
        ),
        const SizedBox(height: 22),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Container(
            key: ValueKey(q.id),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Question ${q.position} of ${q.total}  ·  ${marks(q.points)} mark${q.points == 1 ? '' : 's'}',
                  style: TextStyle(color: p.ink2, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                SelectableText(q.body, style: const TextStyle(fontSize: 17, height: 1.5)),
                const SizedBox(height: 18),
                _answerArea(p, q),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 20,
          child: Text(_saveNote, style: TextStyle(color: p.ink2, fontSize: 13)),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Previous',
                style: AppButtonStyle.outlined,
                onPressed: _pos > 1 && !_submitting ? () => _go(_pos - 1) : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _pos < q.total
                  ? AppButton(
                      label: 'Next',
                      onPressed: _submitting ? null : () => _go(_pos + 1),
                    )
                  : AppButton(
                      label: 'Submit',
                      loading: _submitting,
                      onPressed: _confirmSubmit,
                    ),
            ),
          ],
        ),
        if (_pos < q.total) ...[
          const SizedBox(height: 10),
          AppButton(
            label: 'Submit now',
            style: AppButtonStyle.text,
            onPressed: _submitting ? null : _confirmSubmit,
          ),
        ],
      ],
    );
  }

  Widget _numberChip(AppPalette p, int n, bool answered) {
    final current = n == _pos;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _go(n),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: answered ? p.softBg : p.surface2,
          border: Border.all(
            color: current ? p.accent : Colors.transparent,
            width: 2,
          ),
        ),
        child: Text(
          '$n',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: answered ? p.softInk : p.ink2,
          ),
        ),
      ),
    );
  }

  Widget _answerArea(AppPalette p, TakeQuestion q) {
    if (q.kind == 'mcq') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (q.multiple)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Choose all that apply.',
                style: TextStyle(color: p.ink2, fontSize: 14),
              ),
            ),
          for (final o in q.options)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _toggle(o.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: _selected.contains(o.id) ? p.softBg : p.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _selected.contains(o.id) ? p.accent : p.line,
                      width: _selected.contains(o.id) ? 1.8 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        q.multiple
                            ? (_selected.contains(o.id)
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded)
                            : (_selected.contains(o.id)
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded),
                        color: _selected.contains(o.id) ? p.accent : p.ink2,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(o.label, style: const TextStyle(fontSize: 16, height: 1.35)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }
    if (q.kind == 'file') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_fileName != null)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: p.softBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: p.softInk),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _fileName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.softInk, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          if (_uploadFraction != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(value: _uploadFraction),
            ),
          AppButton(
            label: _fileName == null ? 'Choose a file' : 'Replace the file',
            style: AppButtonStyle.outlined,
            leading: const Icon(Icons.upload_file_rounded, size: 20),
            onPressed: _uploadFraction != null ? null : _pickAnswerFile,
          ),
          const SizedBox(height: 8),
          Text(
            'PDF, Word, Excel, CSV or a picture, up to 20 MB.',
            style: TextStyle(color: p.ink2, fontSize: 13),
          ),
        ],
      );
    }
    return TextField(
      controller: _text,
      onChanged: _onText,
      minLines: q.kind == 'short' ? 3 : 8,
      maxLines: q.kind == 'short' ? 6 : 20,
      maxLength: 8000,
      decoration: InputDecoration(
        hintText: q.kind == 'short' ? 'Type your answer' : 'Write your full answer here',
      ),
    );
  }
}
