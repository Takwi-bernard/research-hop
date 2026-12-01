import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/web_files.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/async_body.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snack.dart';
import '../../../shared/widgets/status_chip.dart';
import '../../shell/page_frame.dart';
import '../application/grade_providers.dart';
import '../data/grade_models.dart';
import 'certificate_print.dart';

const _imageTypes = <String, String>{
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
};

/// Administrator: name, stamp and signature for certificates, the pass mark,
/// and the list of certificates already issued.
class CertificateSettingsPage extends ConsumerStatefulWidget {
  const CertificateSettingsPage({super.key});

  @override
  ConsumerState<CertificateSettingsPage> createState() =>
      _CertificateSettingsPageState();
}

class _CertificateSettingsPageState extends ConsumerState<CertificateSettingsPage> {
  final _org = TextEditingController();
  final _admin = TextEditingController();
  final _title = TextEditingController();
  final _pass = TextEditingController();
  String? _stamp;
  String? _signature;
  bool _showRank = true;
  bool _loaded = false;
  bool _busy = false;
  String? _uploading;
  double _fraction = 0;

  @override
  void dispose() {
    _org.dispose();
    _admin.dispose();
    _title.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _fill(SiteSettings s) {
    if (_loaded) return;
    _loaded = true;
    _org.text = s.orgName;
    _admin.text = s.adminName ?? '';
    _title.text = s.adminTitle;
    _pass.text = '${s.passPercent}';
    _stamp = s.stampUrl;
    _signature = s.signatureUrl;
    _showRank = s.showRank;
  }

  Future<void> _upload(String kind) async {
    try {
      final file = await pickFile(extensions: _imageTypes.keys.toList());
      if (file == null) return;
      final mime = _imageTypes[file.extension];
      if (mime == null) {
        if (mounted) showAppSnack(context, 'Choose a PNG, JPG or WebP picture.', error: true);
        return;
      }
      if (file.bytes.length > 3 * 1024 * 1024) {
        if (mounted) showAppSnack(context, 'The picture can be up to 3 MB.', error: true);
        return;
      }
      setState(() {
        _uploading = kind;
        _fraction = 0;
      });
      final url = await ref.read(gradeRepositoryProvider).uploadBrandImage(
            kind: kind,
            bytes: file.bytes,
            mimeType: mime,
            extension: file.extension,
            onProgress: (f) {
              if (mounted) setState(() => _fraction = f);
            },
          );
      if (!mounted) return;
      setState(() {
        if (kind == 'stamp') {
          _stamp = url;
        } else {
          _signature = url;
        }
        _uploading = null;
      });
      showAppSnack(context, 'Uploaded. Press Save to keep it.');
    } catch (error) {
      if (mounted) {
        setState(() => _uploading = null);
        showAppSnack(context, friendlyError(error), error: true);
      }
    }
  }

  Future<void> _save() async {
    final pass = int.tryParse(_pass.text.trim());
    if (pass == null || pass < 0 || pass > 100) {
      showAppSnack(context, 'The pass mark must be between 0 and 100.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(gradeRepositoryProvider).saveSettings(
            orgName: _org.text,
            adminName: _admin.text,
            adminTitle: _title.text,
            stampUrl: _stamp,
            signatureUrl: _signature,
            passPercent: pass,
            showRank: _showRank,
          );
      ref.invalidate(siteSettingsProvider);
      if (mounted) showAppSnack(context, 'Saved');
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _preview() {
    final pass = int.tryParse(_pass.text.trim()) ?? 50;
    openCertificate(
      cert: CertificateRecord(
        id: 'preview',
        code: 'RH-SAMPLE-0000',
        studentName: 'Student Name',
        courseTitle: 'Course Title',
        percent: 78,
        level: 'Very good',
        issuedAt: DateTime.now(),
        revoked: false,
      ),
      settings: SiteSettings(
        orgName: _org.text.trim().isEmpty ? 'Research Hop' : _org.text.trim(),
        adminName: _admin.text.trim(),
        adminTitle: _title.text.trim().isEmpty ? 'Administrator' : _title.text.trim(),
        stampUrl: _stamp,
        signatureUrl: _signature,
        passPercent: pass,
        showRank: _showRank,
      ),
    );
  }

  Future<void> _toggleRevoke(CertificateRecord c) async {
    try {
      await ref.read(gradeRepositoryProvider).setRevoked(c.id, !c.revoked);
      ref.invalidate(allCertificatesProvider);
    } catch (error) {
      if (mounted) showAppSnack(context, friendlyError(error), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(siteSettingsProvider);
    return PageFrame(
      maxWidth: 760,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.go('/admin/assessments'),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Assessments'),
            ),
          ),
          Text('Certificates and grading', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 18),
          AsyncBody<SiteSettings>(
            value: async,
            onRetry: () => ref.invalidate(siteSettingsProvider),
            builder: (s) {
              _fill(s);
              return _form();
            },
          ),
          const SizedBox(height: 28),
          Text('Issued certificates', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          _issued(),
        ],
      ),
    );
  }

  Widget _form() {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('On the certificate', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _org,
                decoration: const InputDecoration(labelText: 'Organisation name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _admin,
                decoration: const InputDecoration(labelText: 'Administrator\'s name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title under the signature'),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _imageBox('Signature', 'signature', _signature, () => setState(() => _signature = null)),
                  _imageBox('Stamp', 'stamp', _stamp, () => setState(() => _stamp = null)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Use a clear picture on a white or transparent background (PNG is best).',
                style: TextStyle(color: p.ink2, fontSize: 13.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Grading', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: _pass,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Pass mark for a certificate (%)',
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show students their position in the class'),
                value: _showRank,
                onChanged: (v) => setState(() => _showRank = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppButton(label: 'Save', loading: _busy, onPressed: _save),
        const SizedBox(height: 10),
        AppButton(
          label: 'Preview a certificate',
          style: AppButtonStyle.outlined,
          leading: const Icon(Icons.visibility_outlined, size: 20),
          onPressed: _preview,
        ),
      ],
    );
  }

  Widget _imageBox(String label, String kind, String? url, VoidCallback onClear) {
    final p = context.palette;
    final uploading = _uploading == kind;
    return SizedBox(
      width: 220,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            height: 96,
            width: 220,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.line),
            ),
            child: uploading
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: LinearProgressIndicator(value: _fraction),
                  )
                : url == null
                    ? Text('None yet', style: TextStyle(color: p.ink2))
                    : Padding(
                        padding: const EdgeInsets.all(6),
                        child: Image.network(url, fit: BoxFit.contain),
                      ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: uploading ? null : () => _upload(kind),
                child: Text(url == null ? 'Upload' : 'Replace'),
              ),
              if (url != null)
                TextButton(onPressed: onClear, child: const Text('Remove')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _issued() {
    final p = context.palette;
    final async = ref.watch(allCertificatesProvider);
    return AsyncBody<List<CertificateRecord>>(
      value: async,
      onRetry: () => ref.invalidate(allCertificatesProvider),
      builder: (rows) {
        if (rows.isEmpty) {
          return Text('No certificate issued yet.', style: TextStyle(color: p.ink2));
        }
        return Column(
          children: [
            for (final c in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SectionCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.studentName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${c.courseTitle}  ·  ${c.code}  ·  ${formatDate(c.issuedAt)}',
                              style: TextStyle(color: p.ink2, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      if (c.revoked)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: StatusChip('Withdrawn', tone: ChipTone.bad),
                        ),
                      TextButton(
                        onPressed: () => _toggleRevoke(c),
                        child: Text(c.revoked ? 'Restore' : 'Withdraw'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
