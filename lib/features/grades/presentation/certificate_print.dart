// Builds the certificate as a small web page that the browser can print or
// save as a PDF. No extra packages are needed and the text stays sharp.
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

import '../data/grade_models.dart';

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String _longDate(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${_months[l.month - 1]} ${l.year}';
}

String buildCertificateHtml({
  required CertificateRecord cert,
  required SiteSettings settings,
  required String origin,
}) {
  final logo = '$origin/assets/assets/brand/logo_mark.png';
  final verify = '$origin/verify/${cert.code}';
  final signature = settings.signatureUrl == null
      ? '<div class="sigline"></div>'
      : '<img class="sig" src="${_esc(settings.signatureUrl!)}" alt="">';
  final stamp = settings.stampUrl == null
      ? ''
      : '<img class="stamp" src="${_esc(settings.stampUrl!)}" alt="">';
  final adminName = (settings.adminName ?? '').trim();

  return '''<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Certificate - ${_esc(cert.studentName)}</title>
<style>
  @page { size: A4 landscape; margin: 0; }
  * { box-sizing: border-box; }
  html, body { margin: 0; background: #e9ece8; font-family: Georgia, 'Times New Roman', serif; color: #1c2a24; }
  .bar { text-align: center; padding: 14px; font-family: system-ui, sans-serif; }
  .bar button { font-size: 16px; padding: 10px 22px; border-radius: 10px; border: 0; background: #016e3a; color: #fff; cursor: pointer; }
  .bar span { display: block; margin-top: 6px; font-size: 13px; color: #55645c; }
  .sheet { width: 297mm; height: 210mm; margin: 0 auto 24px; background: #fff; position: relative; padding: 12mm; }
  .frame { height: 100%; border: 2.2mm solid #016e3a; padding: 3mm; }
  .inner { height: 100%; border: 0.6mm solid #d99a1e; padding: 9mm 16mm; text-align: center; position: relative; display: flex; flex-direction: column; align-items: center; }
  .logo { height: 20mm; margin-top: 2mm; }
  .org { font-size: 6.2mm; letter-spacing: 1.2mm; text-transform: uppercase; margin-top: 3mm; color: #016e3a; }
  h1 { font-size: 13mm; font-weight: normal; margin: 6mm 0 2mm; letter-spacing: 0.6mm; }
  .small { font-size: 4.4mm; color: #55645c; margin: 1.5mm 0; }
  .name { font-size: 12mm; font-style: italic; margin: 3mm 0; padding: 0 12mm 1.5mm; border-bottom: 0.4mm solid #d99a1e; }
  .course { font-size: 7.6mm; font-weight: bold; margin: 3mm 0 2mm; }
  .grade { font-size: 5mm; margin-top: 2mm; }
  .foot { position: absolute; left: 16mm; right: 16mm; bottom: 9mm; display: flex; justify-content: space-between; align-items: flex-end; }
  .col { width: 62mm; text-align: center; font-size: 4mm; }
  .sig { height: 16mm; max-width: 56mm; object-fit: contain; display: block; margin: 0 auto 1mm; }
  .sigline { height: 16mm; }
  .col .line { border-top: 0.3mm solid #1c2a24; padding-top: 1.5mm; }
  .stamp { height: 28mm; max-width: 40mm; object-fit: contain; opacity: .92; }
  .code { font-size: 3.4mm; color: #55645c; text-align: center; font-family: system-ui, sans-serif; }
  @media print { html, body { background: #fff; } .bar { display: none; } .sheet { margin: 0; } }
</style></head><body>
<div class="bar"><button onclick="window.print()">Print or save as PDF</button>
<span>In the print window, choose "Save as PDF". Landscape A4 is already set.</span></div>
<div class="sheet"><div class="frame"><div class="inner">
  <img class="logo" src="$logo" alt="">
  <div class="org">${_esc(settings.orgName)}</div>
  <h1>Certificate of Achievement</h1>
  <div class="small">This is to certify that</div>
  <div class="name">${_esc(cert.studentName)}</div>
  <div class="small">has successfully completed the course</div>
  <div class="course">${_esc(cert.courseTitle)}</div>
  <div class="grade">with a final grade of <b>${cert.percent.toStringAsFixed(0)}%</b> (${_esc(cert.level)})</div>
  <div class="foot">
    <div class="col">$signature<div class="line"><b>${_esc(adminName.isEmpty ? settings.adminTitle : adminName)}</b><br>${_esc(settings.adminTitle)}</div></div>
    <div class="code">Issued ${_longDate(cert.issuedAt)}<br>Certificate no. <b>${_esc(cert.code)}</b><br>Check it at ${_esc(verify)}</div>
    <div class="col">$stamp</div>
  </div>
</div></div></div>
</body></html>''';
}

/// Opens the certificate in a new tab, ready to print or save as PDF.
void openCertificate({
  required CertificateRecord cert,
  required SiteSettings settings,
}) {
  final page = buildCertificateHtml(
    cert: cert,
    settings: settings,
    origin: html.window.location.origin,
  );
  final blob = html.Blob([page], 'text/html');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..target = '_blank'
    ..rel = 'noopener'
    ..click();
}
