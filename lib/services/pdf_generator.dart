// PDF generator: builds a single-page A4 cover sheet based on user input.
// This file uses the `pdf` package (pw.* widgets) to layout content.
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';
import 'package:printing/printing.dart';
import 'package:flutter/services.dart' show rootBundle; // For loading assets (fonts/logo)
import 'package:image/image.dart' as img; // For flattening transparent images onto white

class PdfGenerator {
  // All user-entered fields keyed by simple names, e.g. 'courseTitle', 'studentName', etc.
  final Map<String, String> data;
  // Optional university branding used in the header
  final String? universityName;
  final Uint8List? universityLogoBytes; // User-picked logo bytes
  // Document kind selector which drives the banner label: 'Assignment' or 'Lab Report'
  final String? documentType; // Assignment or Lab Report

  PdfGenerator({
    required this.data,
    this.universityName,
    this.universityLogoBytes,
    this.documentType,
  });

  // Main entry: builds the PDF document and saves/opens it on the platform.
  Future<void> generateAndSavePdf() async {
    final pdf = pw.Document();

  // Try to load Poppins fonts from assets (falls back to default font if missing)
    pw.Font? poppinsRegular;
    pw.Font? poppinsBold;
    try {
      final regularData = await rootBundle.load('assets/fonts/Poppins-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Poppins-Bold.ttf');
      poppinsRegular = pw.Font.ttf(regularData);
      poppinsBold = pw.Font.ttf(boldData);
    } catch (_) {
      // Ignore and use default fonts
    }

  // Load a logo image: prefer provided bytes; else try bundled asset as a fallback.
    pw.MemoryImage? logoImage;
    if (universityLogoBytes != null) {
      final cleaned = _cleanupCheckerboardWhite(_flattenToWhite(universityLogoBytes!));
      logoImage = pw.MemoryImage(cleaned);
    } else {
      try {
        final logoData = await rootBundle.load('assets/images/seulogo.png');
        final cleaned = _cleanupCheckerboardWhite(_flattenToWhite(logoData.buffer.asUint8List()));
        logoImage = pw.MemoryImage(cleaned);
      } catch (_) {}
    }

    // Small helper to build text styles with optional bold and size.
    pw.TextStyle s({double? size, bool bold = false}) => pw.TextStyle(
          font: bold ? (poppinsBold ?? poppinsRegular) : poppinsRegular,
          fontSize: size,
          fontWeight: poppinsRegular == null ? (bold ? pw.FontWeight.bold : null) : null,
        );

    // Theme for this template (purple primary + amber accent similar to the sample design)
  final PdfColor primary = PdfColors.purple800;
  final PdfColor primaryDark = PdfColors.purple900;

    // Pill builder used for labeled chips (e.g., Course Title/Code and Date label)
    pw.Widget pill(String text,
        {PdfColor bg = PdfColors.white,
        PdfColor color = PdfColors.black,
        double radius = 20,
        pw.EdgeInsets padding = const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8)}) {
      return pw.Container(
        padding: padding,
        decoration: pw.BoxDecoration(
          color: bg,
          borderRadius: pw.BorderRadius.circular(radius),
        ),
        child: pw.Text(text, style: s(size: 12).copyWith(color: color)),
      );
    }

  // Corner ribbons removed as per request; no stripe helper needed.

    // Decide banner title based on the selected document type.
    final String docType = (documentType ?? 'Assignment').trim();
    final bool isLab = docType.toLowerCase().contains('lab');
    final String bannerTitle = isLab ? 'Lab Report on:' : 'Assignment on:';

  // Print intent
  final double mm = PdfPageFormat.mm; // convenience
  // Using flush-to-edge positioning; bleed variable not needed as shapes touch edges.
  final double safe = 12 * mm; // keep all important text at least 10–12 mm from the trim

  // Add a single A4 page containing:
    //  - header with university title + logo
    //  - course title/code row
    //  - centered banner with dynamic label (Assignment/Lab Report)
    //  - submitted-by/to sections
  //  - date of submission on the left
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Stack(children: [
            // Foreground content only (corner ribbons removed)
            pw.Padding(
              // Safe text area (keep important content away from the edges)
              padding: pw.EdgeInsets.all(safe),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                // Header: logo to the LEFT of the university name, centered as a group
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (logoImage != null)
                      pw.Container(
                        decoration: pw.BoxDecoration(
                          color: PdfColors.white, // match page background
                          borderRadius: pw.BorderRadius.circular(6),
                        ),
                        padding: pw.EdgeInsets.all(2 * mm),
                        child: pw.Image(
                          logoImage,
                          height: 25 * mm - 4 * mm, // account for padding
                        ),
                      ),
                    if (logoImage != null) pw.SizedBox(width: 10 * mm), // 8–12 mm gap
                    // Make the university name occupy remaining width and scale down if too long
                    pw.Expanded(
                      child: pw.Center(
                        child: pw.FittedBox(
                          fit: pw.BoxFit.scaleDown,
                          child: pw.Text(
                            (universityName != null && universityName!.trim().isNotEmpty)
                                ? universityName!.trim()
                                : 'Southeast University',
                            style: s(size: 45,bold: true).copyWith(color: primary),
                            textAlign: pw.TextAlign.center,
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ),
                    // Right-side transparent placeholder (same width as the logo) to keep the title truly centered
                    if (logoImage != null) pw.SizedBox(width: 10 * mm),
                    if (logoImage != null)
                      pw.Opacity(
                        opacity: 0,
                        child: pw.Container(
                          decoration: pw.BoxDecoration(
                            color: PdfColors.white,
                            borderRadius: pw.BorderRadius.circular(6),
                          ),
                          padding: pw.EdgeInsets.all(2 * mm),
                          child: pw.Image(
                            logoImage,
                            height: 25 * mm - 4 * mm,
                          ),
                        ),
                      ),
                  ],
                ),
                pw.SizedBox(height: 16),

    // Course Title / Course Code row with pills; aligned to top with extra spacing between
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Course Title', style: s(size: 16, bold: true)),
                          pw.SizedBox(height: 6),
                          pill(data['courseTitle'] ?? '', bg: primaryDark, color: PdfColors.white,
                              padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 10)),
                        ],
                      ),
                    ),
                    pw.Spacer(),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Course Code', style: s(size: 16, bold: true)),
                        pw.SizedBox(height: 6),
                        pill(
                          data['courseCode'] ?? '',
                          bg: primaryDark,
                          color: PdfColors.white,
                          padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 20),
    // Center the banner in the remaining vertical space of the page
                pw.Expanded(
                  child: pw.Center(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 6),
                      child: pw.Stack(children: [
                        pw.Container(
                          height: 96,
                          decoration: pw.BoxDecoration(color: primaryDark, borderRadius: pw.BorderRadius.circular(8)),
                        ),
      // White "notches" on each side similar to the sample design
                        pw.Positioned(
                          left: -14,
                          top: 96 / 2 - 13,
                          child: pw.Container(width: 54, height: 26, decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(20))),
                        ),
                        pw.Positioned(
                          right: -14,
                          top: 96 / 2 - 13,
                          child: pw.Container(width: 54, height: 26, decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(20))),
                        ),
                        pw.Container(
                          height: 96,
                          alignment: pw.Alignment.center,
                          child: pw.Column(
                            mainAxisSize: pw.MainAxisSize.min,
                            children: [
                              pw.Text(bannerTitle, style: s(size: 16, bold: true).copyWith(color: PdfColors.white)),
                              pw.SizedBox(height: 6),
                              pw.Text(data['assignmentTitle'] ?? '', style: s(size: 16, bold: true).copyWith(color: PdfColors.white)),
                            ],
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),

    // Two columns: Submitted by (left) and Submitted to (right)
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Submitted by', style: s(size: 16, bold: true).copyWith(color: primary)),
                          pw.SizedBox(height: 6),
                          pw.Text(data['studentName'] ?? '', style: s()),
                          pw.Text('Dept. of ${data['department'] ?? ''}', style: s()),
                          pw.Text('Batch: ${data['batch'] ?? ''}', style: s()),
                          pw.Text('ID: ${data['id'] ?? ''}', style: s()),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 24),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Submitted to', style: s(size: 16, bold: true).copyWith(color: primary)),
                          pw.SizedBox(height: 6),
                          pw.Text(data['facultyName'] ?? '', style: s()),
                          pw.Text(data['designation'] ?? '', style: s()),
                          pw.Text(data['workPlace'] ?? '', style: s()),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 28),

    // Footer: right-aligned block with date centered under pill
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pill('Date of Submission', bg: primary, color: PdfColors.white),
                      pw.SizedBox(height: 6),
                      pw.Text(
                        data['submissionDate'] ?? '',
                        style: s(),
                        textAlign: pw.TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ]);
        },
      ),
    );

    final fileName = 'cover_page_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final bytes = await pdf.save();

  // Web: trigger a share/download; avoid dart:io and path_provider on web.
    if (kIsWeb) {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
      return;
    }

  // Save the PDF to the device (app-specific folder; no special permission required)
    Directory baseDir;
    if (Platform.isAndroid) {
      final ext = await getExternalStorageDirectory();
      if (ext == null) throw Exception('Could not access external storage');
      baseDir = Directory('${ext.path}/CoverPages');
    } else {
      final docs = await getApplicationDocumentsDirectory();
      baseDir = Directory('${docs.path}/CoverPages');
    }

    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }

    final file = File('${baseDir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);

    // Try to open the generated PDF; fall back to share dialog if opening fails.
    try {
      await OpenFile.open(file.path);
    } catch (_) {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    }

    print('PDF saved to: ${file.path}');
  }


  // Convert any transparent image bytes into an opaque image with a white background.
  Uint8List _flattenToWhite(Uint8List rawBytes) {
    try {
      final img.Image? src = img.decodeImage(rawBytes);
      if (src == null) return rawBytes;
      final img.Image bg = img.Image(width: src.width, height: src.height);
  img.fill(bg, color: img.ColorRgb8(255, 255, 255));
      img.compositeImage(bg, src);
      // Encode as PNG so edges stay crisp
      final bytes = img.encodePng(bg);
      return Uint8List.fromList(bytes);
    } catch (_) {
      return rawBytes; // fallback: use original
    }
  }

  // Heuristic: replace near-neutral light/dark gray pixels (typical checkerboard) with pure white.
  Uint8List _cleanupCheckerboardWhite(Uint8List rawBytes) {
    try {
      final img.Image? src = img.decodeImage(rawBytes);
      if (src == null) return rawBytes;
      final bytes = src.getBytes(order: img.ChannelOrder.rgba);
      for (int i = 0; i + 3 < bytes.length; i += 4) {
        final r = bytes[i];
        final g = bytes[i + 1];
        final b = bytes[i + 2];
        final a = bytes[i + 3];
        // Detect neutral-ish grays (checkerboard) and brighten to white
        final int maxc = r > g ? (r > b ? r : b) : (g > b ? g : b);
        final int minc = r < g ? (r < b ? r : b) : (g < b ? g : b);
        final bool lowSat = (maxc - minc) <= 14;
        final double bright = (r + g + b) / 3.0;
        if (lowSat && bright >= 170) {
          bytes[i] = 255;
          bytes[i + 1] = 255;
          bytes[i + 2] = 255;
          bytes[i + 3] = 255; // ensure opaque
        } else if (a < 255) {
          // Any residual transparency -> blend over white
          final double alpha = a / 255.0;
          bytes[i] = (255 - ((255 - r) * alpha)).round().clamp(0, 255);
          bytes[i + 1] = (255 - ((255 - g) * alpha)).round().clamp(0, 255);
          bytes[i + 2] = (255 - ((255 - b) * alpha)).round().clamp(0, 255);
          bytes[i + 3] = 255;
        }
      }
      final out = img.Image.fromBytes(
        width: src.width,
        height: src.height,
        bytes: bytes.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
      return Uint8List.fromList(img.encodePng(out));
    } catch (_) {
      return rawBytes;
    }
  }
}