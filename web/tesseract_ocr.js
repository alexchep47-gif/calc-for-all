/* OCR Web pour Calc for all : Tesseract.js hébergé avec l'application.
 * L'image est analysée dans le navigateur et n'est envoyée à aucun serveur.
 * Seuls le moteur WebAssembly et le modèle de langue sont téléchargés
 * (versions figées), puis mis en cache par le navigateur. */
(function () {
  var worker = null;
  async function getWorker() {
    if (worker) return worker;
    worker = await Tesseract.createWorker('eng', 1, {
      workerPath: new URL('vendor/tesseract/worker.min.js', document.baseURI).href,
      corePath: 'https://cdn.jsdelivr.net/npm/tesseract.js-core@5.1.1',
      logger: function () {}
    });
    await worker.setParameters({
      tessedit_char_whitelist: '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ+-*/=^()[]{}.,<>|!√π²³ ×÷−:',
      preserve_interword_spaces: '1'
    });
    return worker;
  }
  window.calcForAllOcr = async function (bytes) {
    if (!window.Tesseract) throw new Error('Tesseract.js non chargé');
    if (!(bytes instanceof Uint8Array) || bytes.length > 15 * 1024 * 1024) {
      throw new Error('Image invalide ou trop lourde (15 Mo max)');
    }
    var w = await getWorker();
    var result = await w.recognize(new Blob([bytes]));
    return result && result.data ? result.data.text || '' : '';
  };
})();
