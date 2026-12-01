double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

class StandingItem {
  const StandingItem({
    required this.assessmentId,
    required this.title,
    required this.kind,
    required this.weight,
    required this.taken,
    required this.percent,
    required this.passed,
  });

  factory StandingItem.fromJson(Map<String, dynamic> j) => StandingItem(
        assessmentId: j['assessment_id'] as String,
        title: (j['title'] as String?) ?? '',
        kind: (j['kind'] as String?) ?? 'quiz',
        weight: _d(j['weight']),
        taken: (j['taken'] as bool?) ?? false,
        percent: _d(j['percent']),
        passed: (j['passed'] as bool?) ?? false,
      );

  final String assessmentId;
  final String title;
  final String kind;
  final double weight;
  final bool taken;
  final double percent;
  final bool passed;
}

class TopicScore {
  const TopicScore({required this.topic, required this.percent});

  factory TopicScore.fromJson(Map<String, dynamic> j) =>
      TopicScore(topic: (j['topic'] as String?) ?? '', percent: _d(j['percent']));

  final String topic;
  final double percent;

  /// Strong from 70, developing from 50, otherwise needs work.
  String get band => percent >= 70 ? 'Strong' : (percent >= 50 ? 'Developing' : 'Needs work');
}

class Standing {
  const Standing({
    required this.percent,
    required this.level,
    required this.passPercent,
    required this.passed,
    required this.rank,
    required this.cohort,
    required this.items,
    required this.topics,
    required this.pending,
    required this.complete,
    required this.certificate,
  });

  factory Standing.fromJson(Map<String, dynamic> j) => Standing(
        percent: j['percent'] == null ? null : _d(j['percent']),
        level: j['level'] as String?,
        passPercent: (j['pass_percent'] as num?)?.toInt() ?? 50,
        passed: (j['passed'] as bool?) ?? false,
        rank: (j['rank'] as num?)?.toInt(),
        cohort: (j['cohort'] as num?)?.toInt(),
        items: [
          if (j['items'] is List)
            for (final i in j['items'] as List)
              StandingItem.fromJson(Map<String, dynamic>.from(i as Map)),
        ],
        topics: [
          if (j['topics'] is List)
            for (final t in j['topics'] as List)
              TopicScore.fromJson(Map<String, dynamic>.from(t as Map)),
        ],
        pending: (j['pending'] as num?)?.toInt() ?? 0,
        complete: (j['complete'] as bool?) ?? false,
        certificate: j['certificate'] as String?,
      );

  final double? percent;
  final String? level;
  final int passPercent;
  final bool passed;
  final int? rank;
  final int? cohort;
  final List<StandingItem> items;
  final List<TopicScore> topics;
  final int pending;
  final bool complete;
  final String? certificate;

  /// Short, practical advice built from the results.
  List<String> nextSteps() {
    final steps = <String>[];
    final weak = topics.where((t) => t.percent < 50).map((t) => t.topic).toList();
    final mid = topics
        .where((t) => t.percent >= 50 && t.percent < 70)
        .map((t) => t.topic)
        .toList();
    final strong = topics.where((t) => t.percent >= 70).map((t) => t.topic).toList();
    final missed = items.where((i) => !i.taken).map((i) => i.title).toList();

    if (missed.isNotEmpty) {
      steps.add(
        'You did not take ${missed.join(', ')}. Ask your teacher if a retake is possible.',
      );
    }
    if (weak.isNotEmpty) {
      steps.add('Revise these topics first: ${weak.join(', ')}. Re-read the course notes and ask your teacher in class.');
    }
    if (mid.isNotEmpty) {
      steps.add('Practise more on: ${mid.join(', ')}.');
    }
    if (strong.isNotEmpty && weak.isEmpty) {
      steps.add('Keep it up on: ${strong.join(', ')}.');
    }
    final p = percent;
    if (p != null) {
      if (passed && complete) {
        steps.add('You qualify for your certificate.');
      } else if (passed) {
        steps.add('You are on track. Your certificate is available once every assessment of the course is finished.');
      } else {
        steps.add('The pass mark is $passPercent%. You need ${(passPercent - p).clamp(0, 100).toStringAsFixed(0)} more points on your final grade.');
      }
    }
    return steps;
  }
}

class GradeRow {
  const GradeRow({
    required this.studentId,
    required this.name,
    required this.percent,
    required this.level,
    required this.certificate,
  });

  factory GradeRow.fromJson(Map<String, dynamic> j) => GradeRow(
        studentId: j['student_id'] as String,
        name: (j['name'] as String?) ?? 'Student',
        percent: j['percent'] == null ? null : _d(j['percent']),
        level: j['level'] as String?,
        certificate: (j['certificate'] as bool?) ?? false,
      );

  final String studentId;
  final String name;
  final double? percent;
  final String? level;
  final bool certificate;
}

class SiteSettings {
  const SiteSettings({
    required this.orgName,
    required this.adminName,
    required this.adminTitle,
    required this.stampUrl,
    required this.signatureUrl,
    required this.passPercent,
    required this.showRank,
  });

  factory SiteSettings.fromRow(Map<String, dynamic> r) => SiteSettings(
        orgName: (r['org_name'] as String?) ?? 'Research Hop',
        adminName: r['admin_name'] as String?,
        adminTitle: (r['admin_title'] as String?) ?? 'Administrator',
        stampUrl: r['stamp_url'] as String?,
        signatureUrl: r['signature_url'] as String?,
        passPercent: (r['pass_percent'] as num?)?.toInt() ?? 50,
        showRank: (r['show_rank'] as bool?) ?? true,
      );

  final String orgName;
  final String? adminName;
  final String adminTitle;
  final String? stampUrl;
  final String? signatureUrl;
  final int passPercent;
  final bool showRank;
}

class CertificateRecord {
  const CertificateRecord({
    required this.id,
    required this.code,
    required this.studentName,
    required this.courseTitle,
    required this.percent,
    required this.level,
    required this.issuedAt,
    required this.revoked,
  });

  factory CertificateRecord.fromRow(Map<String, dynamic> r) => CertificateRecord(
        id: r['id'] as String,
        code: r['code'] as String,
        studentName: (r['student_name'] as String?) ?? '',
        courseTitle: (r['course_title'] as String?) ?? '',
        percent: _d(r['percent']),
        level: (r['level'] as String?) ?? '',
        issuedAt: DateTime.parse(r['issued_at'] as String),
        revoked: (r['revoked'] as bool?) ?? false,
      );

  final String id;
  final String code;
  final String studentName;
  final String courseTitle;
  final double percent;
  final String level;
  final DateTime issuedAt;
  final bool revoked;
}

class CertificateCheck {
  const CertificateCheck({
    required this.valid,
    required this.orgName,
    this.studentName,
    this.courseTitle,
    this.percent,
    this.level,
    this.issuedAt,
  });

  factory CertificateCheck.fromJson(Map<String, dynamic> j) => CertificateCheck(
        valid: (j['valid'] as bool?) ?? false,
        orgName: (j['org_name'] as String?) ?? 'Research Hop',
        studentName: j['student_name'] as String?,
        courseTitle: j['course_title'] as String?,
        percent: j['percent'] == null ? null : _d(j['percent']),
        level: j['level'] as String?,
        issuedAt:
            j['issued_at'] == null ? null : DateTime.tryParse(j['issued_at'] as String),
      );

  final bool valid;
  final String orgName;
  final String? studentName;
  final String? courseTitle;
  final double? percent;
  final String? level;
  final DateTime? issuedAt;
}
