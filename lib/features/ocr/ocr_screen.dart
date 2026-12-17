
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/modules.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../widgets/common.dart';
import '../solver/solver_screen.dart';
import 'ocr_engine.dart';
import 'ocr_text.dart';

/// Scanner : photo d'un exercice → expression éditable → calcul, tracé, résolution.
class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key});

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  final _picker = ImagePicker();
  final _text = TextEditingController();
  Uint8List? _image;
  bool _busy = false;
  bool _showLoader = false;
  String? _error;
  String? _raw;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final fr = isFr(context);
    setState(() {
      _error = null;
    });
    XFile? file;
    try {
      file = await _picker.pickImage(source: source, maxWidth: 2400, maxHeight: 2400, imageQuality: 95);
    } catch (e) {
      setState(() => _error = fr
          ? 'Impossible d\'ouvrir ${source == ImageSource.camera ? 'la caméra' : 'la galerie'}. Vérifiez l\'autorisation dans les réglages du téléphone.'
          : 'Could not open the ${source == ImageSource.camera ? 'camera' : 'gallery'}. Check the permission in your phone settings.');
      return;
    }
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _image = bytes;
      _busy = true;
      _showLoader = false;
    });
    // Indicateur seulement si l'attente dépasse 300 ms
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted && _busy) setState(() => _showLoader = true);
    });
    try {
      final raw = await recognizeText(bytes, kIsWeb ? null : file.path);
      final clean = normalizeOcrText(raw);
      setState(() {
        _raw = raw;
        _text.text = clean;
        if (clean.isEmpty) {
          _error = fr ? 'Aucun texte reconnu. Reprenez la photo de plus près, bien éclairée, une seule ligne.' : 'No text found. Retake the photo closer, well lit, one line.';
        }
      });
    } on UnsupportedError {
      setState(() => _error = fr
          ? 'La reconnaissance n\'est pas disponible ici (Android, iOS et navigateur uniquement). Saisissez l\'expression ci-dessous.'
          : 'Recognition is not available here (Android, iOS and browser only). Type the expression below.');
    } catch (e) {
      setState(() => _error = fr ? 'La reconnaissance a échoué. Réessayez avec une image plus nette.' : 'Recognition failed. Try a sharper image.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _showLoader = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final txt = _text.text.trim();
    final hasEq = txt.contains('=');
    final expr = txt.isEmpty ? null : tryParse(hasEq ? txt.split('=').last : txt);
    final lhs = hasEq ? tryParse(txt.split('=').first) : null;
    return ModuleScaffold(
      title: fr ? 'Scanner' : 'Scan',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  fr
                      ? 'Photographiez une expression imprimée ou écrite proprement. La reconnaissance se fait sur l\'appareil : l\'image n\'est envoyée à aucun serveur.'
                      : 'Take a photo of a printed or neatly written expression. Recognition runs on the device: the image is not sent to any server.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(fr ? 'Prendre une photo' : 'Take a photo'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.image_outlined),
                    label: Text(fr ? 'Choisir une image' : 'Pick an image'),
                  ),
                ]),
                if (_image != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 240),
                      child: Image.memory(_image!, fit: BoxFit.contain),
                    ),
                  ),
                ],
                if (_showLoader) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                    const SizedBox(width: 12),
                    Text(fr ? 'Lecture de l\'image…' : 'Reading image…'),
                  ]),
                ],
              ],
            ),
          ),
          if (_error != null) ErrorNote(_error!),
          SectionCard(
            title: fr ? 'Expression reconnue (modifiable)' : 'Recognized expression (editable)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _text,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: 'x^2 - 5x + 6 = 0',
                    helperText: _raw != null && _raw!.trim() != txt ? '${fr ? 'Texte brut' : 'Raw text'} : ${_raw!.trim().replaceAll('\n', ' ')}' : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                if (txt.isNotEmpty)
                  (expr != null && (!hasEq || lhs != null))
                      ? Center(child: MathView(hasEq ? '${toTex(lhs!)} = ${toTex(expr)}' : toTex(expr), fontSize: 22))
                      : Text(
                          fr ? 'Expression incomplète ou mal lue : corrigez-la ci-dessus.' : 'Incomplete or misread expression: fix it above.',
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.tonalIcon(
                    onPressed: expr == null || hasEq ? null : () => Navigator.pushNamed(context, Routes.calculator, arguments: txt),
                    icon: const Icon(Icons.calculate_outlined),
                    label: Text(fr ? 'Calculer' : 'Compute'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: expr == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => SolverScreen(initial: txt))),
                    icon: const Icon(Icons.rule),
                    label: Text(fr ? 'Résoudre' : 'Solve'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: expr == null ? null : () => openInGraph(context, [hasEq && !txt.startsWith('y') ? txt : (hasEq ? txt : 'y = $txt')]),
                    icon: const Icon(Icons.show_chart),
                    label: Text(fr ? 'Tracer' : 'Plot'),
                  ),
                  if (txt.isNotEmpty) CopyButton(text: txt),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
