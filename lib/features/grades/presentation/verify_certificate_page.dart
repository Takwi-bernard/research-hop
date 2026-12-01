import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/brand.dart';
import '../application/grade_providers.dart';
import '../data/grade_models.dart';

/// Public page: anyone with a certificate number can check it is real.
class VerifyCertificatePage extends ConsumerStatefulWidget {
  const VerifyCertificatePage({super.key, this.code});

  final String? code;

  @override
  ConsumerState<VerifyCertificatePage> createState() => _VerifyCertificatePageState();
}

class _VerifyCertificatePageState extends ConsumerState<VerifyCertificatePage> {
  late final TextEditingController _input =
      TextEditingController(text: widget.code ?? '');

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _check() {
    final value = _input.text.trim().toUpperCase();
    if (value.isEmpty) return;
    context.go('/verify/$value');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final code = (widget.code ?? '').trim();
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  const Center(child: BrandLockup(size: 40)),
                  const SizedBox(height: 28),
                  Text(
                    'Check a certificate',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _input,
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _check(),
                    decoration: const InputDecoration(
                      labelText: 'Certificate number',
                      hintText: 'RH-XXXX-XXXX',
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppButton(label: 'Check', onPressed: _check),
                  const SizedBox(height: 24),
                  if (code.isNotEmpty) _result(code),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _result(String code) {
    final p = context.palette;
    final async = ref.watch(verifyProvider(code));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
      ),
      error: (e, _) => Text(
        friendlyError(e),
        textAlign: TextAlign.center,
        style: TextStyle(color: p.danger),
      ),
      data: (CertificateCheck c) {
        if (!c.valid) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: p.dangerBg,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Icon(Icons.cancel_rounded, color: p.danger, size: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'No valid certificate has this number. Check the number and try again.',
                    style: TextStyle(color: p.danger, height: 1.45, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        }
        return Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: p.softBg,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.verified_rounded, color: p.softInk, size: 30),
                  const SizedBox(width: 12),
                  Text(
                    'This certificate is genuine',
                    style: TextStyle(
                      color: p.softInk,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _row('Awarded to', c.studentName ?? ''),
              _row('Course', c.courseTitle ?? ''),
              _row(
                'Final grade',
                '${(c.percent ?? 0).toStringAsFixed(0)}%  (${c.level ?? ''})',
              ),
              if (c.issuedAt != null) _row('Issued', formatDate(c.issuedAt!)),
              _row('Issued by', c.orgName),
            ],
          ),
        );
      },
    );
  }

  Widget _row(String label, String value) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: TextStyle(color: p.softInk)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(color: p.softInk, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
