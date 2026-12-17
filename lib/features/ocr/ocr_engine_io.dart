import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// ML Kit : reconnaissance hors ligne sur Android et iOS uniquement.
bool get ocrAvailable => Platform.isAndroid || Platform.isIOS;

Future<String> recognizeText(Uint8List bytes, String? path) async {
  if (!ocrAvailable || path == null || path.isEmpty) {
    throw UnsupportedError('OCR disponible sur Android, iOS et le Web');
  }
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    final lines = <String>[
      for (final b in result.blocks)
        for (final l in b.lines)
          if (l.text.trim().isNotEmpty) l.text.trim(),
    ];
    return lines.isNotEmpty ? lines.join('\n') : result.text;
  } finally {
    await recognizer.close();
  }
}
