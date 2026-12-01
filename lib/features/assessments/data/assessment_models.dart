Map<String, dynamic>? _map(Object? raw) {
  if (raw is Map) return Map<String, dynamic>.from(raw);
  if (raw is List && raw.isNotEmpty && raw.first is Map) {
    return Map<String, dynamic>.from(raw.first as Map);
  }
  return null;
}

double _num(Object? raw) => (raw as num?)?.toDouble() ?? 0;

/// "5" instead of "5.0", "2.5" stays.
String marks(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  return value.toStringAsFixed(1);
}

enum AssessmentPhase { draft, upcoming, open, closed }

const Map<String, String> assessmentKinds = {
  'quiz': 'Quiz',
  'test': 'Test',
  'exam': 'Exam',
  'assignment': 'Assignment',
};

String kindLabel(String kind) => assessmentKinds[kind] ?? 'Assessment';

class Assessment {
  const Assessment({
    required this.id,
    required this.courseId,
    required this.courseTitle,
    required this.title,
    required this.kind,
    required this.instructions,
    required this.opensAt,
    required this.endsAt,
    required this.durationMinutes,
    required this.passPercent,
    required this.weight,
    required this.shuffle,
    required this.published,
    required this.requiresReview,
    required this.resultState,
    required this.releaseAt,
    required this.reviewNote,
    required this.totalPoints,
    required this.questionCount,
  });

  factory Assessment.fromRow(Map<String, dynamic> row) {
    final course = _map(row['courses']);
    return Assessment(
      id: row['id'] as String,
      courseId: row['course_id'] as String,
      courseTitle: (course?['title'] as String?) ?? '',
      title: (row['title'] as String?) ?? '',
      kind: (row['kind'] as String?) ?? 'quiz',
      instructions: (row['instructions'] as String?) ?? '',
      opensAt: DateTime.parse(row['opens_at'] as String),
      endsAt: DateTime.parse(row['ends_at'] as String),
      durationMinutes: (row['duration_minutes'] as num?)?.toInt() ?? 30,
      passPercent: (row['pass_percent'] as num?)?.toInt() ?? 50,
      weight: _num(row['weight']),
      shuffle: (row['shuffle'] as bool?) ?? true,
      published: (row['published'] as bool?) ?? false,
      requiresReview: (row['requires_review'] as bool?) ?? true,
      resultState: (row['result_state'] as String?) ?? 'hidden',
      releaseAt: row['release_at'] == null
          ? null
          : DateTime.parse(row['release_at'] as String),
      reviewNote: row['review_note'] as String?,
      totalPoints: _num(row['total_points']),
      questionCount: (row['question_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String courseId;
  final String courseTitle;
  final String title;
  final String kind;
  final String instructions;
  final DateTime opensAt;
  final DateTime endsAt;
  final int durationMinutes;
  final int passPercent;
  final double weight;
  final bool shuffle;
  final bool published;
  final bool requiresReview;
  final String resultState; // hidden | pending_review | released
  final DateTime? releaseAt;
  final String? reviewNote;
  final double totalPoints;
  final int questionCount;

  AssessmentPhase phase(DateTime now) {
    if (!published) return AssessmentPhase.draft;
    if (now.isBefore(opensAt)) return AssessmentPhase.upcoming;
    if (now.isBefore(endsAt)) return AssessmentPhase.open;
    return AssessmentPhase.closed;
  }

  bool get released => resultState == 'released';
  bool get pendingReview => resultState == 'pending_review';

  /// Students may see results only once released and the release time passed.
  bool resultsVisible(DateTime now) =>
      released && releaseAt != null && !releaseAt!.isAfter(now);
}

class QOption {
  const QOption({
    required this.id,
    required this.position,
    required this.label,
    required this.isCorrect,
  });

  factory QOption.fromRow(Map<String, dynamic> row) => QOption(
        id: row['id'] as String,
        position: (row['position'] as num?)?.toInt() ?? 0,
        label: (row['label'] as String?) ?? '',
        isCorrect: (row['is_correct'] as bool?) ?? false,
      );

  final String id;
  final int position;
  final String label;
  final bool isCorrect;
}

const Map<String, String> questionKinds = {
  'mcq': 'Choice',
  'short': 'Short answer',
  'structured': 'Structured',
  'file': 'File upload',
};

class AQuestion {
  const AQuestion({
    required this.id,
    required this.assessmentId,
    required this.position,
    required this.kind,
    required this.body,
    required this.points,
    required this.topic,
    required this.modelAnswer,
    required this.options,
  });

  factory AQuestion.fromRow(Map<String, dynamic> row) {
    final raw = row['question_options'];
    final options = <QOption>[
      if (raw is List)
        for (final o in raw) QOption.fromRow(Map<String, dynamic>.from(o as Map)),
    ]..sort((a, b) => a.position.compareTo(b.position));
    return AQuestion(
      id: row['id'] as String,
      assessmentId: row['assessment_id'] as String,
      position: (row['position'] as num?)?.toInt() ?? 0,
      kind: (row['kind'] as String?) ?? 'mcq',
      body: (row['body'] as String?) ?? '',
      points: _num(row['points']),
      topic: row['topic'] as String?,
      modelAnswer: row['model_answer'] as String?,
      options: options,
    );
  }

  final String id;
  final String assessmentId;
  final int position;
  final String kind;
  final String body;
  final double points;
  final String? topic;
  final String? modelAnswer;
  final List<QOption> options;

  bool get isChoice => kind == 'mcq';
}

class ResultSummary {
  const ResultSummary({
    required this.maxPoints,
    required this.score,
    required this.pendingManual,
    required this.fullyMarked,
    required this.passed,
  });

  static ResultSummary? fromRaw(Object? raw) {
    final row = _map(raw);
    if (row == null) return null;
    return ResultSummary(
      maxPoints: _num(row['max_points']),
      score: _num(row['score']),
      pendingManual: (row['pending_manual'] as num?)?.toInt() ?? 0,
      fullyMarked: (row['fully_marked'] as bool?) ?? false,
      passed: row['passed'] as bool?,
    );
  }

  final double maxPoints;
  final double score;
  final int pendingManual;
  final bool fullyMarked;
  final bool? passed;

  double get percent => maxPoints <= 0 ? 0 : score * 100 / maxPoints;
}

class AttemptRow {
  const AttemptRow({
    required this.id,
    required this.assessmentId,
    required this.studentId,
    required this.studentLabel,
    required this.attemptNo,
    required this.startedAt,
    required this.deadlineAt,
    required this.submittedAt,
    required this.result,
  });

  factory AttemptRow.fromRow(Map<String, dynamic> row) => AttemptRow(
        id: row['id'] as String,
        assessmentId: row['assessment_id'] as String,
        studentId: row['student_id'] as String,
        studentLabel: (row['student_label'] as String?) ?? 'Student',
        attemptNo: (row['attempt_no'] as num?)?.toInt() ?? 1,
        startedAt: DateTime.parse(row['started_at'] as String),
        deadlineAt: DateTime.parse(row['deadline_at'] as String),
        submittedAt: row['submitted_at'] == null
            ? null
            : DateTime.parse(row['submitted_at'] as String),
        result: ResultSummary.fromRaw(row['attempt_results']),
      );

  final String id;
  final String assessmentId;
  final String studentId;
  final String studentLabel;
  final int attemptNo;
  final DateTime startedAt;
  final DateTime deadlineAt;
  final DateTime? submittedAt;
  final ResultSummary? result;

  bool get submitted => submittedAt != null;
}

class Grant {
  const Grant({
    required this.id,
    required this.assessmentId,
    required this.studentId,
    required this.opensAt,
    required this.endsAt,
    required this.used,
  });

  factory Grant.fromRow(Map<String, dynamic> row) => Grant(
        id: row['id'] as String,
        assessmentId: row['assessment_id'] as String,
        studentId: row['student_id'] as String,
        opensAt: DateTime.parse(row['opens_at'] as String),
        endsAt: DateTime.parse(row['ends_at'] as String),
        used: row['used_attempt_id'] != null,
      );

  final String id;
  final String assessmentId;
  final String studentId;
  final DateTime opensAt;
  final DateTime endsAt;
  final bool used;

  bool usable(DateTime now) => !used && now.isBefore(endsAt);
}

class RetakeRequest {
  const RetakeRequest({
    required this.id,
    required this.assessmentId,
    required this.studentId,
    required this.studentLabel,
    required this.reason,
    required this.status,
    required this.teacherReply,
    required this.createdAt,
  });

  factory RetakeRequest.fromRow(Map<String, dynamic> row) => RetakeRequest(
        id: row['id'] as String,
        assessmentId: row['assessment_id'] as String,
        studentId: row['student_id'] as String,
        studentLabel: (row['student_label'] as String?) ?? 'Student',
        reason: (row['reason'] as String?) ?? '',
        status: (row['status'] as String?) ?? 'open',
        teacherReply: row['teacher_reply'] as String?,
        createdAt: DateTime.parse(row['created_at'] as String),
      );

  final String id;
  final String assessmentId;
  final String studentId;
  final String studentLabel;
  final String reason;
  final String status; // open | approved | declined
  final String? teacherReply;
  final DateTime createdAt;

  bool get open => status == 'open';
}

/// One question as a student sees it during the assessment.
class TakeQuestion {
  const TakeQuestion({
    required this.position,
    required this.total,
    required this.id,
    required this.kind,
    required this.body,
    required this.points,
    required this.multiple,
    required this.options,
    required this.text,
    required this.selected,
    required this.fileName,
    required this.deadline,
    required this.serverNow,
  });

  factory TakeQuestion.fromJson(Map<String, dynamic> json) {
    final answer = _map(json['answer']) ?? const <String, dynamic>{};
    return TakeQuestion(
      position: (json['position'] as num).toInt(),
      total: (json['total'] as num).toInt(),
      id: json['id'] as String,
      kind: json['kind'] as String,
      body: (json['body'] as String?) ?? '',
      points: _num(json['points']),
      multiple: (json['multiple'] as bool?) ?? false,
      options: [
        if (json['options'] is List)
          for (final o in json['options'] as List)
            (id: (o as Map)['id'] as String, label: o['label'] as String),
      ],
      text: answer['text'] as String?,
      selected: {
        if (answer['selected'] is List)
          for (final s in answer['selected'] as List) s as String,
      },
      fileName: answer['file_name'] as String?,
      deadline: DateTime.parse(json['deadline_at'] as String),
      serverNow: DateTime.parse(json['now'] as String),
    );
  }

  final int position;
  final int total;
  final String id;
  final String kind;
  final String body;
  final double points;
  final bool multiple;
  final List<({String id, String label})> options;
  final String? text;
  final Set<String> selected;
  final String? fileName;
  final DateTime deadline;
  final DateTime serverNow;
}

/// Answers a student can review after results are released.
class ReviewItem {
  const ReviewItem({
    required this.position,
    required this.kind,
    required this.body,
    required this.points,
    required this.awarded,
    required this.comment,
    required this.yourText,
    required this.yourFile,
    required this.yourChoices,
    required this.correctChoices,
  });

  factory ReviewItem.fromJson(Map<String, dynamic> j) => ReviewItem(
        position: (j['position'] as num).toInt(),
        kind: (j['kind'] as String?) ?? 'mcq',
        body: (j['body'] as String?) ?? '',
        points: _num(j['points']),
        awarded: j['awarded'] == null ? null : _num(j['awarded']),
        comment: j['comment'] as String?,
        yourText: j['your_text'] as String?,
        yourFile: j['your_file'] as String?,
        yourChoices: [
          if (j['your_choices'] is List)
            for (final c in j['your_choices'] as List) '$c',
        ],
        correctChoices: [
          if (j['correct_choices'] is List)
            for (final c in j['correct_choices'] as List) '$c',
        ],
      );

  final int position;
  final String kind;
  final String body;
  final double points;
  final double? awarded;
  final String? comment;
  final String? yourText;
  final String? yourFile;
  final List<String> yourChoices;
  final List<String> correctChoices;
}

class StudentResult {
  const StudentResult({
    required this.title,
    required this.attemptNo,
    required this.score,
    required this.maxPoints,
    required this.passed,
    required this.passPercent,
    required this.items,
  });

  factory StudentResult.fromJson(Map<String, dynamic> j) => StudentResult(
        title: (j['title'] as String?) ?? '',
        attemptNo: (j['attempt_no'] as num?)?.toInt() ?? 1,
        score: _num(j['score']),
        maxPoints: _num(j['max_points']),
        passed: j['passed'] as bool?,
        passPercent: (j['pass_percent'] as num?)?.toInt() ?? 50,
        items: [
          if (j['items'] is List)
            for (final i in j['items'] as List)
              ReviewItem.fromJson(Map<String, dynamic>.from(i as Map)),
        ],
      );

  final String title;
  final int attemptNo;
  final double score;
  final double maxPoints;
  final bool? passed;
  final int passPercent;
  final List<ReviewItem> items;

  double get percent => maxPoints <= 0 ? 0 : score * 100 / maxPoints;
}

/// A teacher's view of one student's answer to one question.
class MarkItem {
  const MarkItem({
    required this.question,
    required this.text,
    required this.selected,
    required this.filePath,
    required this.fileName,
    required this.points,
    required this.auto,
    required this.comment,
  });

  final AQuestion question;
  final String? text;
  final Set<String> selected;
  final String? filePath;
  final String? fileName;
  final double? points;
  final bool auto;
  final String? comment;

  bool get answered =>
      (text ?? '').trim().isNotEmpty || selected.isNotEmpty || filePath != null;
}
