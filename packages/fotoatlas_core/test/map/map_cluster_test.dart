import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:test/test.dart';

MapPoints points(List<(int, double, double)> list) => MapPoints(
  Int64List.fromList([for (final e in list) e.$1]),
  Float64List.fromList([for (final e in list) e.$2]),
  Float64List.fromList([for (final e in list) e.$3]),
);

/// Nenhuma bolha encosta em outra (medindo pelo lado mais curto do globo).
void expectNoOverlap(List<MapCluster> clusters, double worldPx) {
  for (var i = 0; i < clusters.length; i++) {
    for (var j = i + 1; j < clusters.length; j++) {
      final a = clusters[i], b = clusters[j];
      var dx = b.x - a.x;
      dx -= dx.roundToDouble();
      final dist = math.sqrt(dx * dx + (b.y - a.y) * (b.y - a.y)) * worldPx;
      expect(
        dist,
        greaterThanOrEqualTo(mapBubbleRadius(a.count) + mapBubbleRadius(b.count)),
        reason: 'grupos ${a.firstId} e ${b.firstId} se sobrepõem num mundo de $worldPx px',
      );
    }
  }
}

void main() {
  test('pontos na divisa de duas células da grade viram um grupo só', () {
    // Mundo de 56 × 64 px: a divisa da célula 32 fica em x = 0,5 (longitude 0).
    final pts = points([(1, 10, -0.01), (2, 10, 0.01)]);
    final c = clusterMapPoints(pts, worldPx: 56.0 * 64);
    expect(c, hasLength(1), reason: 'antes: um ponto em cada célula, desenhados um em cima do outro');
    expect(c.single.count, 2);
  });

  test('Fiji: um ponto de cada lado da linha de data vira um grupo, perto da borda', () {
    final pts = points([(1, -16.78, 179.33), (2, -16.98, -179.88)]);
    for (final world in [256.0, 1024.0, 4096.0]) {
      final c = clusterMapPoints(pts, worldPx: world);
      expect(c, hasLength(1), reason: 'mundo de $world px');
      final g = c.single;
      expect(g.count, 2);
      expect(math.min(g.x, 1 - g.x), lessThan(0.01), reason: 'centro na linha de data, não no meio do mapa');
      expect(g.west, closeTo(179.33, 1e-6));
      expect(g.east, closeTo(-179.88, 1e-6), reason: 'oeste > leste: a caixa atravessa a linha de data');
    }
    // Bem perto, cada um fica sozinho.
    expect(clusterMapPoints(pts, worldPx: 256.0 * (1 << 12)), hasLength(2));
  });

  test('em qualquer aproximação nenhuma bolha se sobrepõe a outra e nenhum ponto some', () {
    final rnd = math.Random(7);
    final list = <(int, double, double)>[
      for (var i = 0; i < 1500; i++)
        // Pontos concentrados (cidades) e espalhados, inclusive na linha de data.
        switch (i % 3) {
          0 => (i, -22.9 + rnd.nextDouble() * 0.6, -43.2 + rnd.nextDouble() * 3),
          1 => (i, -17 + rnd.nextDouble(), 179 + rnd.nextDouble() * 2),
          _ => (i, -80 + rnd.nextDouble() * 160, -180 + rnd.nextDouble() * 360),
        },
    ];
    final pts = points(list);
    for (var z = 0; z <= 16; z++) {
      final world = 256.0 * (1 << z) * (1 + z % 3 * 0.37);
      final c = clusterMapPoints(pts, worldPx: world);
      expect(c.fold<int>(0, (s, g) => s + g.count), list.length, reason: 'zoom $z');
      expectNoOverlap(c, world);
    }
  });

  test('Brasil: o 5 se divide em Rio 3 e São Paulo 2 ao aproximar', () {
    final pts = points([
      (1, -22.9519, -43.2105),
      (2, -22.9522, -43.2110),
      (3, -22.9711, -43.1822),
      (4, -23.5614, -46.6559),
      (5, -23.5630, -46.6543),
    ]);
    expect(clusterMapPoints(pts, worldPx: 1024).single.count, 5);
    List<int>? split;
    for (var world = 1024.0; world < 256.0 * (1 << 14); world *= 1.25) {
      final counts = clusterMapPoints(pts, worldPx: world).map((c) => c.count).toList()..sort();
      if (counts.length > 1) {
        split = counts;
        break;
      }
    }
    expect(split, [2, 3], reason: 'a primeira divisão é por cidade, não um ponto solto');
  });
}
