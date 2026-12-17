import 'dart:js_interop';
import 'dart:typed_data';

@JS('calcForAllOcr')
external JSFunction? get _ocrFn;

@JS('calcForAllOcr')
external JSPromise<JSString> _ocr(JSUint8Array bytes);

/// Tesseract.js (chargé par web/index.html) : reconnaissance dans le navigateur,
/// l'image ne quitte pas l'appareil.
bool get ocrAvailable => _ocrFn != null;

Future<String> recognizeText(Uint8List bytes, String? path) async {
  if (!ocrAvailable) {
    throw UnsupportedError('Le moteur OCR du navigateur n\'est pas chargé');
  }
  final r = await _ocr(bytes.toJS).toDart;
  return r.toDart;
}
