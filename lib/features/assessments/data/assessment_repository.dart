import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/utils/upload_exception.dart';
import '../../../core/utils/web_files.dart';
import 'assessment_models.dart';

List<Map<String, dynamic>> _list(Object? raw) {
  if (raw is! List) return const [];
  return [for (final item in raw) Map<String, dynamic>.from(item as Map)];
}

class AssessmentRepository {
  AssessmentRepository(this._client);

  final SupabaseClient _client;

  String get myId => _client.auth.currentUser?.id ?? '';

  static const _cols =
      'id, course_id, title, kind, instructions, opens_at, ends_at, duration_minutes, '
      'pass_percent, weight, shuffle, published, requires_review, result_state, '
      'release_at, review_note, total_points, question_count, courses(title)';

  // ---- lists ----

  /// Everything the signed-in person may see (the rules decide: a teacher sees
  /// their courses, a student their enrolled and published ones, an admin all).
  Future<List<Assessment>> all() async {
    final rows = await _client
        .from('assessments')
        .select(_cols)
        .order('opens_at', ascending: false)
        .limit(300);
    return [for (final r in _list(rows)) Assessment.fromRow(r)];
  }

  Future<Assessment?> one(String id) async {
    final row =
        await _client.from('assessments').select(_cols).eq('id', id).maybeSingle();
    return row == null ? null : Assessment.fromRow(Map<String, dynamic>.from(row));
  }

  // ---- teacher: setup ----

  Future<String> create({
    required String courseId,
    required String title,
    required String kind,
    required String instructions,
    required DateTime opensAt,
    required int durationMinutes,
    required int passPercent,
    required double weight,
  }) async {
    final row = await _client
        .from('assessments')
        .insert({
          'course_id': courseId,
          'title': title,
          'kind': kind,
          'instructions': instructions,
          'opens_at': opensAt.toUtc().toIso8601String(),
          'duration_minutes': durationMinutes,
          'pass_percent': passPercent,
          'weight': weight,
          'created_by': myId,
        })
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<void> updateSettings(
    String id, {
    required String title,
    required String kind,
    required String instructions,
    required DateTime opensAt,
    required int durationMinutes,
    required int passPercent,
    required double weight,
    required bool shuffle,
    required bool requiresReview,
  }) async {
    await _client.from('assessments').update({
      'title': title,
      'kind': kind,
      'instructions': instructions,
      'opens_at': opensAt.toUtc().toIso8601String(),
      'duration_minutes': durationMinutes,
      'pass_percent': passPercent,
      'weight': weight,
      'shuffle': shuffle,
      'requires_review': requiresReview,
    }).eq('id', id);
  }

  Future<void> setPublished(String id, bool published) async {
    await _client.from('assessments').update({'published': published}).eq('id', id);
  }

  Future<void> delete(String id) async {
    await _client.from('assessments').delete().eq('id', id);
  }

  Future<List<AQuestion>> questions(String assessmentId) async {
    final rows = await _client
        .from('assessment_questions')
        .select(
          'id, assessment_id, position, kind, body, points, topic, model_answer, '
          'question_options(id, position, label, is_correct)',
        )
        .eq('assessment_id', assessmentId)
        .order('position')
        .order('created_at');
    return [for (final r in _list(rows)) AQuestion.fromRow(r)];
  }

  /// Adds or replaces a question together with its choices.
  Future<void> saveQuestion({
    String? id,
    required String assessmentId,
    required int position,
    required String kind,
    required String body,
    required double points,
    String? topic,
    String? modelAnswer,
    List<({String label, bool correct})> options = const [],
  }) async {
    final data = {
      'assessment_id': assessmentId,
      'position': position,
      'kind': kind,
      'body': body,
      'points': points,
      'topic': (topic ?? '').trim().isEmpty ? null : topic!.trim(),
      'model_answer':
          (modelAnswer ?? '').trim().isEmpty ? null : modelAnswer!.trim(),
    };
    String qid;
    if (id == null) {
      final row = await _client
          .from('assessment_questions')
          .insert(data)
          .select('id')
          .single();
      qid = row['id'] as String;
    } else {
      await _client.from('assessment_questions').update(data).eq('id', id);
      qid = id;
      await _client.from('question_options').delete().eq('question_id', qid);
    }
    if (kind == 'mcq' && options.isNotEmpty) {
      await _client.from('question_options').insert([
        for (var i = 0; i < options.length; i++)
          {
            'question_id': qid,
            'position': i,
            'label': options[i].label,
            'is_correct': options[i].correct,
          },
      ]);
    }
  }

  Future<void> deleteQuestion(String id) async {
    await _client.from('assessment_questions').delete().eq('id', id);
  }

  // ---- teacher / admin: attempts and marking ----

  Future<List<AttemptRow>> attempts(String assessmentId) async {
    final rows = await _client
        .from('assessment_attempts')
        .select(
          'id, assessment_id, student_id, student_label, attempt_no, started_at, '
          'deadline_at, submitted_at, '
          'attempt_results(max_points, score, pending_manual, fully_marked, passed)',
        )
        .eq('assessment_id', assessmentId)
        .order('student_label')
        .order('attempt_no');
    return [for (final r in _list(rows)) AttemptRow.fromRow(r)];
  }

  Future<void> finalizeExpired(String assessmentId) =>
      _client.rpc('finalize_expired', params: {'p_assessment': assessmentId});

  Future<List<MarkItem>> markItems(AttemptRow attempt) async {
    final questions = await this.questions(attempt.assessmentId);
    final answers = await _client
        .from('attempt_answers')
        .select('question_id, answer_text, selected_option_ids, file_path, file_name')
        .eq('attempt_id', attempt.id);
    final marksRows = await _client
        .from('attempt_marks')
        .select('question_id, points, auto, comment')
        .eq('attempt_id', attempt.id);
    final ans = {for (final a in _list(answers)) a['question_id'] as String: a};
    final mk = {for (final m in _list(marksRows)) m['question_id'] as String: m};
    final byId = {for (final q in questions) q.id: q};

    final orderRow = await _client
        .from('assessment_attempts')
        .select('question_order')
        .eq('id', attempt.id)
        .single();
    final order = [
      for (final x in (orderRow['question_order'] as List? ?? const [])) '$x',
    ];

    final items = <MarkItem>[];
    for (final qid in order) {
      final q = byId[qid];
      if (q == null) continue;
      final a = ans[qid];
      final m = mk[qid];
      items.add(
        MarkItem(
          question: q,
          text: a?['answer_text'] as String?,
          selected: {
            if (a?['selected_option_ids'] is List)
              for (final s in a!['selected_option_ids'] as List) '$s',
          },
          filePath: a?['file_path'] as String?,
          fileName: a?['file_name'] as String?,
          points: m == null ? null : (m['points'] as num).toDouble(),
          auto: (m?['auto'] as bool?) ?? false,
          comment: m?['comment'] as String?,
        ),
      );
    }
    return items;
  }

  Future<void> markAnswer(
    String attemptId,
    String questionId,
    double points,
    String comment,
  ) =>
      _client.rpc('mark_answer', params: {
        'p_attempt': attemptId,
        'p_question': questionId,
        'p_points': points,
        'p_comment': comment,
      });

  Future<void> finishMarking(String assessmentId, DateTime releaseAt) =>
      _client.rpc('finish_marking', params: {
        'p_assessment': assessmentId,
        'p_release_at': releaseAt.toUtc().toIso8601String(),
      });

  Future<void> reviewResults(
    String assessmentId, {
    required bool approve,
    DateTime? releaseAt,
    String? note,
  }) =>
      _client.rpc('review_results', params: {
        'p_assessment': assessmentId,
        'p_approve': approve,
        'p_release_at': releaseAt?.toUtc().toIso8601String(),
        'p_note': note,
      });

  Future<String> answerFileUrl(String path) =>
      _client.storage.from('assessment-files').createSignedUrl(path, 1800);

  // ---- retakes ----

  Future<List<RetakeRequest>> retakeRequests({String? assessmentId}) async {
    var query = _client.from('retake_requests').select();
    if (assessmentId != null) query = query.eq('assessment_id', assessmentId);
    final rows = await query.order('created_at', ascending: false).limit(200);
    return [for (final r in _list(rows)) RetakeRequest.fromRow(r)];
  }

  Future<void> requestRetake(String assessmentId, String reason) => _client
      .rpc('request_retake', params: {'p_assessment': assessmentId, 'p_reason': reason});

  Future<void> answerRetake(
    String requestId, {
    required bool approve,
    DateTime? opensAt,
    String? reply,
  }) =>
      _client.rpc('answer_retake', params: {
        'p_request': requestId,
        'p_approve': approve,
        'p_opens_at': opensAt?.toUtc().toIso8601String(),
        'p_reply': reply,
      });

  Future<List<Grant>> grants({String? assessmentId}) async {
    var query = _client.from('assessment_grants').select();
    if (assessmentId != null) query = query.eq('assessment_id', assessmentId);
    final rows = await query.order('created_at', ascending: false).limit(200);
    return [for (final r in _list(rows)) Grant.fromRow(r)];
  }

  // ---- student ----

  Future<List<AttemptRow>> myAttempts() async {
    final rows = await _client
        .from('assessment_attempts')
        .select(
          'id, assessment_id, student_id, student_label, attempt_no, started_at, '
          'deadline_at, submitted_at, '
          'attempt_results(max_points, score, pending_manual, fully_marked, passed)',
        )
        .eq('student_id', myId)
        .order('attempt_no');
    return [for (final r in _list(rows)) AttemptRow.fromRow(r)];
  }

  /// Returns the attempt id, or null when the time is already over.
  Future<String?> startAttempt(String assessmentId) async {
    final res = await _client
        .rpc('start_attempt', params: {'p_assessment': assessmentId});
    final map = Map<String, dynamic>.from(res as Map);
    return map['attempt_id'] as String?;
  }

  /// Returns null when the attempt is over (submitted or out of time).
  Future<TakeQuestion?> question(String attemptId, int position) async {
    final res = await _client.rpc(
      'attempt_question',
      params: {'p_attempt': attemptId, 'p_pos': position},
    );
    final map = Map<String, dynamic>.from(res as Map);
    if (map['expired'] == true || map['submitted'] == true) return null;
    return TakeQuestion.fromJson(map);
  }

  /// Which questions have an answer. Null when the attempt is over.
  Future<({List<bool> answered, DateTime deadline, DateTime serverNow})?>
      overview(String attemptId) async {
    final res =
        await _client.rpc('attempt_overview', params: {'p_attempt': attemptId});
    final map = Map<String, dynamic>.from(res as Map);
    if (map['expired'] == true || map['submitted'] == true) return null;
    return (
      answered: [
        for (final a in (map['answered'] as List? ?? const [])) a == true,
      ],
      deadline: DateTime.parse(map['deadline_at'] as String),
      serverNow: DateTime.parse(map['now'] as String),
    );
  }

  Future<bool> saveAnswer(
    String attemptId,
    String questionId, {
    String? text,
    List<String>? selected,
  }) async {
    final res = await _client.rpc('save_answer', params: {
      'p_attempt': attemptId,
      'p_question': questionId,
      'p_text': text,
      'p_selected': selected ?? <String>[],
    });
    return res == true;
  }

  Future<bool> saveFileAnswer(
    String attemptId,
    String questionId,
    String path,
    String name,
  ) async {
    final res = await _client.rpc('save_file_answer', params: {
      'p_attempt': attemptId,
      'p_question': questionId,
      'p_path': path,
      'p_name': name,
    });
    return res == true;
  }

  Future<String> uploadAnswerFile({
    required String assessmentId,
    required Uint8List bytes,
    required String mimeType,
    required String extension,
    required void Function(double fraction) onProgress,
  }) async {
    var auth = _client.auth.currentSession;
    if (auth == null) throw const UploadException('Please sign in again.');
    if (auth.isExpired) {
      final refreshed = await _client.auth.refreshSession();
      auth = refreshed.session ?? auth;
    }
    final safeExt = extension.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final path =
        '$assessmentId/$myId/${DateTime.now().microsecondsSinceEpoch}.$safeExt';
    await uploadWithProgress(
      url: '${Env.supabaseUrl}/storage/v1/object/assessment-files/$path',
      headers: {
        'Authorization': 'Bearer ${auth.accessToken}',
        'apikey': Env.supabaseAnonKey,
        'Content-Type': mimeType,
        'x-upsert': 'false',
      },
      bytes: bytes,
      onProgress: (sent, total) => onProgress(total == 0 ? 0 : sent / total),
    );
    return path;
  }

  Future<void> submit(String attemptId) =>
      _client.rpc('submit_attempt', params: {'p_attempt': attemptId});

  Future<StudentResult> myResult(String attemptId) async {
    final res =
        await _client.rpc('student_result', params: {'p_attempt': attemptId});
    return StudentResult.fromJson(Map<String, dynamic>.from(res as Map));
  }
}
