import '../takeout/takeout_match.dart' show editedSuffixes;

/// Pelo nome, [name] parece uma cópia editada, não a original da câmera:
/// `IMG_0101_editada.jpg`, `IMG_0101-edited.jpg`, `IMG_0101 (editada).jpg`
/// (Google Fotos e programas de edição) ou `IMG_E0101.JPG` (iPhone).
///
/// Só serve para escolher o selo "Maior qualidade" no empate de resolução:
/// nada é alterado nem escondido por causa disso.
bool looksEdited(String name) {
  final dot = name.lastIndexOf('.');
  final stem = (dot <= 0 ? name : name.substring(0, dot)).toLowerCase().trim();
  if (RegExp(r'^img_e\d').hasMatch(stem)) return true;
  final words = editedSuffixes.map((s) => s.substring(1));
  for (final w in words) {
    for (final sep in ['-', '_', ' ', ' - ']) {
      if (stem.endsWith('$sep$w')) return true;
    }
    if (stem.endsWith('($w)')) return true;
    // Com número depois: `IMG_1-editada(1)`, `IMG_1_editada_2`.
    if (RegExp('[-_ ]${RegExp.escape(w)}[-_ ]?\\(?\\d+\\)?\$').hasMatch(stem)) return true;
  }
  return false;
}
