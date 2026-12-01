import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/env.dart';
import '../../../core/utils/upload_exception.dart';
import '../../../core/utils/web_files.dart';
import 'grade_models.dart';

class GradeRepository {
  GradeRepository(this._client);

  final SupabaseClient _client;

  Future<Standing> standing(String courseId) async {
    final res = await _client.rpc('course_standing', params: {'p_course': courseId});
    return Standing.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<List<GradeRow>> gradebook(String courseId) async {
    final res = await _client.rpc('course_gradebook', params: {'p_course': courseId});
    return [
      if (res is List)
        for (final r in res) GradeRow.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
  }

  Future<String> issueCertificate(String courseId) async {
    final res = await _client.rpc('issue_certificate', params: {'p_course': courseId});
    return res as String;
  }

  Future<CertificateRecord?> certificateByCode(String code) async {
    final row = await _client
        .from('certificates')
        .select()
        .eq('code', code)
        .maybeSingle();
    return row == null
        ? null
        : CertificateRecord.fromRow(Map<String, dynamic>.from(row));
  }

  Future<List<CertificateRecord>> allCertificates() async {
    final rows = await _client
        .from('certificates')
        .select()
        .order('issued_at', ascending: false)
        .limit(300);
    return [
      for (final r in rows as List)
        CertificateRecord.fromRow(Map<String, dynamic>.from(r as Map)),
    ];
  }

  Future<void> setRevoked(String id, bool revoked) => _client
      .rpc('set_certificate_revoked', params: {'p_id': id, 'p_revoked': revoked});

  Future<SiteSettings> settings() async {
    final row = await _client.from('site_settings').select().eq('id', 1).single();
    return SiteSettings.fromRow(Map<String, dynamic>.from(row));
  }

  Future<void> saveSettings({
    required String orgName,
    required String adminName,
    required String adminTitle,
    required String? stampUrl,
    required String? signatureUrl,
    required int passPercent,
    required bool showRank,
  }) =>
      _client.rpc('save_site_settings', params: {
        'p_org': orgName,
        'p_admin_name': adminName,
        'p_admin_title': adminTitle,
        'p_stamp': stampUrl,
        'p_signature': signatureUrl,
        'p_pass': passPercent,
        'p_show_rank': showRank,
      });

  /// Uploads a stamp or signature picture and returns its public address.
  Future<String> uploadBrandImage({
    required String kind,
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
    final path = '$kind-${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    await uploadWithProgress(
      url: '${Env.supabaseUrl}/storage/v1/object/brand/$path',
      headers: {
        'Authorization': 'Bearer ${auth.accessToken}',
        'apikey': Env.supabaseAnonKey,
        'Content-Type': mimeType,
        'x-upsert': 'false',
        'cache-control': 'max-age=31536000',
      },
      bytes: bytes,
      onProgress: (sent, total) => onProgress(total == 0 ? 0 : sent / total),
    );
    return _client.storage.from('brand').getPublicUrl(path);
  }

  Future<CertificateCheck> verify(String code) async {
    final res = await _client.rpc('verify_certificate', params: {'p_code': code});
    return CertificateCheck.fromJson(Map<String, dynamic>.from(res as Map));
  }
}
