import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/providers.dart';
import '../../assessments/application/assessment_providers.dart';
import '../data/grade_models.dart';
import '../data/grade_repository.dart';

final gradeRepositoryProvider = Provider<GradeRepository>(
  (ref) => GradeRepository(ref.watch(supabaseClientProvider)),
);

final standingProvider =
    FutureProvider.autoDispose.family<Standing, String>((ref, courseId) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(gradeRepositoryProvider).standing(courseId);
});

final gradebookProvider =
    FutureProvider.autoDispose.family<List<GradeRow>, String>((ref, courseId) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(gradeRepositoryProvider).gradebook(courseId);
});

final siteSettingsProvider = FutureProvider.autoDispose<SiteSettings>((ref) {
  return ref.watch(gradeRepositoryProvider).settings();
});

final certificateProvider = FutureProvider.autoDispose
    .family<CertificateRecord?, String>((ref, code) {
  return ref.watch(gradeRepositoryProvider).certificateByCode(code);
});

final allCertificatesProvider =
    FutureProvider.autoDispose<List<CertificateRecord>>((ref) {
  return ref.watch(gradeRepositoryProvider).allCertificates();
});

final verifyProvider =
    FutureProvider.autoDispose.family<CertificateCheck, String>((ref, code) {
  return ref.watch(gradeRepositoryProvider).verify(code);
});
