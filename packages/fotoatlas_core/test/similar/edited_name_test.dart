import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:test/test.dart';

void main() {
  test('nome de cópia editada × original da câmera', () {
    for (final edited in [
      'IMG_0101_editada.jpg',
      'IMG_0101-editado.JPG',
      'IMG_0101-edited.jpg',
      'IMG_0101 (editada).jpg',
      'IMG_0101 - edited.jpeg',
      'IMG_0101-editada(1).jpg',
      'IMG_E0101.JPG',
      'foto-bearbeitet.png',
    ]) {
      expect(looksEdited(edited), isTrue, reason: edited);
    }
    for (final original in [
      'IMG_0101.jpg',
      'IMG_0101(1).jpg',
      'DSC_0042.NEF',
      'editada.jpg', // a palavra sozinha é o nome escolhido, não um sufixo
      'IMG_EDIT.jpg',
      'Pedra Selada.jpg',
      'IMG_20240712_editais.jpg',
    ]) {
      expect(looksEdited(original), isFalse, reason: original);
    }
  });
}
