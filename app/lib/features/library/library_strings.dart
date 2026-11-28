import 'package:flutter/material.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../../l10n/format.dart';

/// De onde veio a hora, em português simples.
String dateSourceLabel(DateSource s) => switch (s) {
  DateSource.manual => 'definida por você',
  DateSource.exifOriginal => 'da câmera (dados da foto)',
  DateSource.videoInternal => 'gravada no vídeo',
  DateSource.takeout => 'do Google Fotos (.json do Takeout)',
  DateSource.filename => 'do nome do arquivo',
  DateSource.filesystem => 'data do arquivo no disco',
  DateSource.none => 'sem data',
};

String confidenceLabel(DateConfidence c) => switch (c) {
  DateConfidence.high => 'Hora confiável',
  DateConfidence.medium => 'Hora provável',
  DateConfidence.low => 'Hora incerta',
  DateConfidence.none => 'Sem data',
};

IconData confidenceIcon(DateConfidence c) => switch (c) {
  DateConfidence.high => Icons.verified_outlined,
  DateConfidence.medium => Icons.schedule,
  DateConfidence.low => Icons.help_outline,
  DateConfidence.none => Icons.event_busy_outlined,
};

const weekdayShort = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
const weekdayLong = ['Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado', 'Domingo'];

String mediaTypeLabel(String t) => switch (t) {
  'photo' => 'Fotos',
  'raw' => 'RAW',
  'video' => 'Vídeos',
  _ => 'Outros',
};

/// "Canon EOS X" a partir de 'fabricante\u0001modelo'.
String cameraLabel(String key) {
  final parts = key.split('\u0001');
  final make = parts[0], model = parts.length > 1 ? parts[1] : '';
  if (model.isEmpty) return make.isEmpty ? 'Desconhecido' : make;
  return make.isEmpty || model.toLowerCase().startsWith(make.toLowerCase()) ? model : '$make $model';
}

/// "14:02–17:10", ou só "09:00" quando começa e termina no mesmo minuto.
String momentTimeRange(MomentView m) {
  final s = m.startLocal, e = m.endLocal;
  if (s == null) return '';
  if (e == null ||
      (e.year == s.year && e.month == s.month && e.day == s.day && e.hour == s.hour && e.minute == s.minute)) {
    return formatClock(s, seconds: false);
  }
  return '${formatClock(s, seconds: false)}–${formatClock(e, seconds: false)}';
}

const _weekdayName = ['Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado', 'Domingo'];

String _part(DateTime w) => switch (w.hour) {
  < 6 => 'de madrugada',
  < 12 => 'de manhã',
  < 18 => 'à tarde',
  _ => 'à noite',
};

/// Nome descritivo de um momento sem nome: "Sábado de manhã", "Sábado, da
/// manhã à tarde", "Sábado à noite até domingo".
String momentAutoName(MomentView m) {
  final s = m.startLocal, e = m.endLocal;
  if (s == null) return 'Momento';
  final day = _weekdayName[s.weekday - 1];
  if (e == null || _part(e) == _part(s) && e.day == s.day) return '$day ${_part(s)}';
  if (e.day != s.day || e.month != s.month || e.year != s.year) {
    return '$day ${_part(s)} até ${_weekdayName[e.weekday - 1].toLowerCase()}';
  }
  String bare(String p) => p.replaceFirst(RegExp(r'^(de |à )'), '');
  return '$day, da ${bare(_part(s))} à ${bare(_part(e))}'
      .replaceAll('da madrugada', 'de madrugada')
      .replaceAll('à madrugada', 'de madrugada');
}

/// Nome do momento: o dado pelo usuário, ou o descritivo com o dia
/// ("Sábado de manhã · 4 de maio de 2024") — para listas sem o cabeçalho do dia.
String momentTitle(MomentView m) {
  final name = m.name;
  if (name != null && name.isNotEmpty) return name;
  final s = m.startLocal;
  if (s == null) return 'Momento';
  return '${momentAutoName(m)} · ${s.day} de ${monthName(s.month)} de ${s.year}';
}

/// "4 itens · 14:02–17:10" (ou "1 item · 09:00"). Com um filtro deixando só
/// [visible] itens do momento: "1 de 4 itens · 14:02–17:10".
String momentSubtitle(MomentView m, {int? visible}) {
  final range = momentTimeRange(m);
  final total = plural(m.itemCount, 'item', 'itens');
  final count = visible != null && visible < m.itemCount ? '${formatInt(visible)} de $total' : total;
  return range.isEmpty ? count : '$count · $range';
}

/// Selo curto de um item agrupado.
String groupKindShort(MediaItemKind? kind) => switch (kind) {
  MediaItemKind.rawJpeg => 'RAW+JPEG',
  MediaItemKind.livePhoto => 'Live',
  _ => 'Agrupado',
};

/// Explicação do selo: quantos arquivos e o que acontece ao copiar.
String groupTooltip(MediaItemKind? kind, int files) =>
    '${switch (kind) {
      MediaItemKind.rawJpeg => 'Foto e RAW tirados juntos',
      MediaItemKind.livePhoto => 'Live Photo: a foto e o vídeo curto',
      _ => 'Agrupado por você',
    }} ($files arquivos). Copiar ou reorganizar leva todos juntos.';

/// Papel de um arquivo dentro do item agrupado.
String groupRoleLabel(String role) => switch (role) {
  'raw' => 'RAW',
  'video' => 'vídeo',
  _ => 'foto',
};

/// Quantos há de um tipo, com o nome certo ("2 arquivos RAW", "2 vídeos").
String mediaTypeCount(String t, int n) => switch (t) {
  'photo' => plural(n, 'foto', 'fotos'),
  'raw' => plural(n, 'arquivo RAW', 'arquivos RAW'),
  'video' => plural(n, 'vídeo', 'vídeos'),
  _ => plural(n, 'outro arquivo', 'outros arquivos'),
};

/// Quantos há num dispositivo. Durante o escaneamento o número ainda vai
/// subir: aparece "escaneando…" no lugar do 0.
String sourceCountLabel(int n, {required bool scanning}) {
  final count = plural(n, 'foto ou vídeo', 'fotos e vídeos');
  if (!scanning) return count;
  return n == 0 ? 'escaneando…' : '$count · escaneando…';
}
