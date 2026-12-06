import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'roteiro_fase10.dart' as roteiro_fase10;
import 'roteiro_fase10b.dart' as roteiro_fase10b;
import 'roteiro_fase10c.dart' as roteiro_fase10c;
import 'roteiro_fase10d.dart' as roteiro_fase10d;
import 'roteiro_fase10e.dart' as roteiro_fase10e;
import 'roteiro_fase10f.dart' as roteiro_fase10f;
import 'roteiro_j.dart' as roteiro_j;

/// Um arquivo só: o app é compilado e aberto uma vez (no Windows, abrir de novo
/// para um segundo arquivo às vezes não conecta). Cada roteiro fica no seu.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('roteiro da Fase 9, item j', roteiro_j.main);
  group('roteiro da Fase 10, item a', roteiro_fase10.main);
  group('roteiro da Fase 10, item b', roteiro_fase10b.main);
  group('roteiro da Fase 10, item c', roteiro_fase10c.main);
  group('roteiro da Fase 10, item d', roteiro_fase10d.main);
  group('roteiro da Fase 10, item e', roteiro_fase10e.main);
  group('roteiro da Fase 10, item f', roteiro_fase10f.main);
}
