import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/providers.dart';
import '../data/assessment_models.dart';
import '../data/assessment_repository.dart';

final assessmentRepositoryProvider = Provider<AssessmentRepository>(
  (ref) => AssessmentRepository(ref.watch(supabaseClientProvider)),
);

/// Ticks whenever an assessment, a result, a retake request or a grant changes.
final assessmentLiveProvider = StreamProvider.autoDispose<int>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final controller = StreamController<int>();
  var ticks = 0;
  final channel = client.channel('assessments-live');
  void bump(PostgresChangePayload payload) {
    if (!controller.isClosed) controller.add(++ticks);
  }

  for (final table in const [
    'assessments',
    'attempt_results',
    'retake_requests',
    'assessment_grants',
  ]) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: bump,
    );
  }
  channel.subscribe();
  ref.onDispose(() {
    client.removeChannel(channel);
    controller.close();
  });
  return controller.stream;
});

final assessmentsProvider = FutureProvider.autoDispose<List<Assessment>>((ref) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(assessmentRepositoryProvider).all();
});

final assessmentProvider =
    FutureProvider.autoDispose.family<Assessment?, String>((ref, id) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(assessmentRepositoryProvider).one(id);
});

final questionsProvider =
    FutureProvider.autoDispose.family<List<AQuestion>, String>((ref, id) {
  return ref.watch(assessmentRepositoryProvider).questions(id);
});

final attemptsProvider =
    FutureProvider.autoDispose.family<List<AttemptRow>, String>((ref, id) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(assessmentRepositoryProvider).attempts(id);
});

final retakeRequestsProvider = FutureProvider.autoDispose
    .family<List<RetakeRequest>, String>((ref, assessmentId) {
  ref.watch(assessmentLiveProvider);
  return ref
      .watch(assessmentRepositoryProvider)
      .retakeRequests(assessmentId: assessmentId);
});

final myAttemptsProvider = FutureProvider.autoDispose<List<AttemptRow>>((ref) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(assessmentRepositoryProvider).myAttempts();
});

final myRetakesProvider = FutureProvider.autoDispose<List<RetakeRequest>>((ref) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(assessmentRepositoryProvider).retakeRequests();
});

final myGrantsProvider = FutureProvider.autoDispose<List<Grant>>((ref) {
  ref.watch(assessmentLiveProvider);
  return ref.watch(assessmentRepositoryProvider).grants();
});

final myResultProvider =
    FutureProvider.autoDispose.family<StudentResult, String>((ref, attemptId) {
  return ref.watch(assessmentRepositoryProvider).myResult(attemptId);
});
