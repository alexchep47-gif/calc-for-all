import 'dart:typed_data';

/// Moteur OCR indisponible sur cette plateforme.
const bool ocrAvailable = false;

Future<String> recognizeText(Uint8List bytes, String? path) async =>
    throw UnsupportedError('OCR indisponible sur cette plateforme');
