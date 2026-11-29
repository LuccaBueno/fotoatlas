import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../library/library_service.dart';

/// Latitude máxima da projeção de Mercator (o mapa é um quadrado).
const mercatorMaxLat = 85.05112878;

/// Longitude → 0..1 (oeste → leste), projeção de Mercator da web.
double mercatorX(double lon) => (lon + 180) / 360;

/// Latitude → 0..1 (norte → sul).
double mercatorY(double lat) {
  final l = lat.clamp(-mercatorMaxLat, mercatorMaxLat) * math.pi / 180;
  return (1 - math.log(math.tan(l) + 1 / math.cos(l)) / math.pi) / 2;
}

/// 0..1 → longitude (fora de 0..1 dá voltas no globo; normalize depois).
double mercatorLon(double x) => x * 360 - 180;

/// 0..1 → latitude.
double mercatorLat(double y) {
  final n = math.pi * (1 - 2 * y);
  return math.atan((math.exp(n) - math.exp(-n)) / 2) * 180 / math.pi;
}

/// Longitude em -180..180.
double normalizeLon(double lon) {
  final l = (lon + 180) % 360;
  return (l < 0 ? l + 360 : l) - 180;
}

/// Área do mapa no formato do filtro [sul, norte, oeste, leste]: oeste >
/// leste atravessa a linha de data; uma janela com mais de uma volta vira o
/// globo todo.
List<double> mapAreaValues({required double west, required double east, required double south, required double north}) {
  final s = south.clamp(-90.0, 90.0), n = north.clamp(-90.0, 90.0);
  if (east - west >= 360) return [s, n, -180, 180];
  return [s, n, normalizeLon(west), normalizeLon(east)];
}

/// Contorno de um país ou estado: anéis em coordenadas 0..1 de Mercator
/// (x, y intercalados) e a caixa que os contém.
class MapShape {
  MapShape(this.name, this.code, this.rings) : bounds = _bounds(rings);
  final String name;

  /// Código do país (ISO de duas letras), quando há.
  final String code;
  final List<Float32List> rings;

  /// [xMin, yMin, xMax, yMax] em 0..1.
  final Float32List bounds;

  static Float32List _bounds(List<Float32List> rings) {
    var x0 = 1.0, y0 = 1.0, x1 = 0.0, y1 = 0.0;
    for (final r in rings) {
      for (var i = 0; i < r.length; i += 2) {
        x0 = math.min(x0, r[i]);
        x1 = math.max(x1, r[i]);
        y0 = math.min(y0, r[i + 1]);
        y1 = math.max(y1, r[i + 1]);
      }
    }
    return Float32List.fromList([x0, y0, x1, y1]);
  }
}

/// Contornos embutidos (Natural Earth, domínio público): países e estados.
/// Gerados por `tools\fixtures\bin\build_map_data.dart`.
class MapContours {
  MapContours(this.countries, this.states, this.source);
  final List<MapShape> countries;
  final List<MapShape> states;
  final String source;

  /// Lê o `contornos.json` (centésimos de grau; anel = primeiro ponto
  /// absoluto e os outros como diferença do anterior).
  factory MapContours.decode(String json) {
    final j = jsonDecode(json) as Map<String, Object?>;
    final scale = (j['escala'] as num?)?.toDouble() ?? 100;
    List<Float32List> rings(List<Object?> list) => [
      for (final ring in list.cast<List<Object?>>())
        () {
          final out = Float32List(ring.length);
          var lon = 0, lat = 0;
          for (var i = 0; i + 1 < ring.length; i += 2) {
            lon += ring[i]! as int;
            lat += ring[i + 1]! as int;
            out[i] = mercatorX(lon / scale);
            out[i + 1] = mercatorY(lat / scale);
          }
          return out;
        }(),
    ];
    return MapContours(
      [
        for (final c in (j['paises']! as List).cast<List<Object?>>())
          MapShape(c[0]! as String, c[1]! as String, rings(c[2]! as List<Object?>)),
      ],
      [
        for (final s in (j['estados']! as List).cast<List<Object?>>())
          MapShape(s[1]! as String, s[0]! as String, rings(s[2]! as List<Object?>)),
      ],
      j['fonte'] as String? ?? '',
    );
  }
}

/// Um grupo de pontos próximos no nível de aproximação atual.
class MapCluster {
  MapCluster({
    required this.x,
    required this.y,
    required this.count,
    required this.firstId,
    required this.west,
    required this.east,
    required this.south,
    required this.north,
  });

  /// Centro (média) em 0..1 de Mercator.
  final double x, y;
  final int count;

  /// Um dos conteúdos (o único, quando [count] é 1).
  final int firstId;

  /// Caixa dos pontos, em graus. [west] > [east] atravessa a linha de data.
  final double west, east, south, north;
}

/// Raio, em pixels, da bolha de um grupo com [count] itens.
double mapBubbleRadius(int count) => 13 + 4 * math.log(math.max(1, count)) / math.ln10;

/// Folga, em pixels, de cada lado do mundo no zoom mínimo: a maior bolha (um
/// milhão de itens) mais um respiro. O mundo fica um pouco mais estreito que
/// a área do mapa, então nenhuma bolha é cortada na borda (nem a da linha de
/// data, como Fiji), e mesmo assim aparece uma vez só.
final double mapEdgeMargin = mapBubbleRadius(1000000) + 4;

/// Faixa de x (0..1 de Mercator; o fim pode passar de 1, dando a volta) que
/// cobre todos os [xs] pelo caminho mais curto: o mundo "abre" no maior vão
/// sem pontos. Japão + Fiji → a faixa do Pacífico, não a volta pela Europa.
(double, double) mapSpanX(List<double> xs) {
  if (xs.isEmpty) return (0, 1);
  final s = [for (final x in xs) x - x.floorToDouble()]..sort();
  // Vão entre o último e o primeiro, dando a volta pela linha de data.
  var gap = s.first + 1 - s.last;
  var span = (s.first, s.last);
  for (var i = 0; i + 1 < s.length; i++) {
    final g = s[i + 1] - s[i];
    if (g > gap) {
      gap = g;
      span = (s[i + 1], s[i] + 1);
    }
  }
  return span;
}

/// Agrupa os pontos quando o mundo inteiro mede [worldPx] pixels: primeiro
/// numa grade de [cellPx] pixels e depois juntando as bolhas que ainda se
/// sobrepõem (de células vizinhas, inclusive dos dois lados da linha de
/// data), até nenhuma encostar em outra. Quase linear no número de pontos.
List<MapCluster> clusterMapPoints(MapPoints points, {required double worldPx, double cellPx = 56}) {
  final cells = math.max(1, (worldPx / cellPx).floor());
  final acc = <int, _Acc>{};
  for (var i = 0; i < points.length; i++) {
    final lat = points.lat[i], lon = points.lon[i];
    final x = mercatorX(normalizeLon(lon)), y = mercatorY(lat);
    final cx = math.min(cells - 1, (x * cells).floor());
    final cy = math.min(cells - 1, math.max(0, (y * cells).floor()));
    (acc[cy * cells + cx] ??= _Acc(points.ids[i])).add(x, y, lat);
  }
  return [
    for (final a in _mergeOverlapping(acc.values.toList(), worldPx, points.length))
      MapCluster(
        x: a.cx - a.cx.floorToDouble(),
        y: a.cy,
        count: a.n,
        firstId: a.firstId,
        west: normalizeLon(mercatorLon(a.x0)),
        east: a.x1 - a.x0 >= 1 ? 180 : normalizeLon(mercatorLon(a.x1)),
        south: a.s,
        north: a.nn,
      ),
  ];
}

/// Junta os grupos cujas bolhas se sobrepõem. Quem cresceu é conferido de
/// novo (o centro andou e a bolha aumentou), até nenhuma encostar em outra.
List<_Acc> _mergeOverlapping(List<_Acc> groups, double worldPx, int total) {
  // Duas bolhas que se tocam estão a menos de 2 raios máximos: basta olhar as
  // caixas vizinhas de uma grade com esse lado (as colunas dão a volta).
  final bin = 2 * mapBubbleRadius(total);
  final cols = math.max(1, (worldPx / bin).floor());
  final grid = <int, List<_Acc>>{};
  int keyOf(_Acc a) => (a.cy * worldPx / bin).floor() * cols + ((a.cx - a.cx.floorToDouble()) * cols).floor() % cols;
  for (final a in groups) {
    (grid[a.key = keyOf(a)] ??= []).add(a);
  }
  // Os maiores absorvem os menores primeiro (pilha: o maior sai antes).
  final pending = groups.toList()..sort((a, b) => a.n.compareTo(b.n));
  final columns = cols >= 3 ? const [-1, 0, 1] : [for (var c = 0; c < cols; c++) c];
  while (pending.isNotEmpty) {
    final a = pending.removeLast();
    if (a.dead) continue;
    final row = a.key ~/ cols, col = a.key % cols;
    var grew = false;
    for (var dr = -1; dr <= 1; dr++) {
      for (final dc in columns) {
        final list = grid[(row + dr) * cols + (cols >= 3 ? (col + dc) % cols : dc)];
        if (list == null) continue;
        for (var i = list.length - 1; i >= 0; i--) {
          final b = list[i];
          if (identical(a, b)) continue;
          var dx = b.cx - a.cx;
          dx -= dx.roundToDouble();
          final dy = b.cy - a.cy;
          if (math.sqrt(dx * dx + dy * dy) * worldPx < mapBubbleRadius(a.n) + mapBubbleRadius(b.n)) {
            a.absorb(b);
            list.removeAt(i);
            grew = true;
          }
        }
      }
    }
    if (!grew) continue;
    final key = keyOf(a);
    if (key != a.key) {
      grid[a.key]!.remove(a);
      (grid[a.key = key] ??= []).add(a);
    }
    pending.add(a);
  }
  return [for (final list in grid.values) ...list];
}

class _Acc {
  _Acc(this.firstId);
  final int firstId;
  int n = 0;
  bool dead = false;
  int key = 0;

  // x sem dar a volta: depois de juntar pela linha de data pode sair de 0..1.
  double sx = 0, sy = 0;
  double x0 = double.infinity, x1 = double.negativeInfinity;
  double s = double.infinity, nn = double.negativeInfinity;

  double get cx => sx / n;
  double get cy => sy / n;

  void add(double x, double y, double lat) {
    n++;
    sx += x;
    sy += y;
    x0 = math.min(x0, x);
    x1 = math.max(x1, x);
    s = math.min(s, lat);
    nn = math.max(nn, lat);
  }

  /// Traz os pontos de [b] para este grupo, pelo lado mais curto do globo.
  void absorb(_Acc b) {
    final shift = (cx - b.cx).roundToDouble();
    sx += b.sx + shift * b.n;
    sy += b.sy;
    n += b.n;
    x0 = math.min(x0, b.x0 + shift);
    x1 = math.max(x1, b.x1 + shift);
    s = math.min(s, b.s);
    nn = math.max(nn, b.nn);
    b.dead = true;
  }
}
