import 'dart:io';

import 'package:fotoatlas_fixtures/fotoatlas_fixtures.dart';
import 'package:path/path.dart' as p;

/// Gera a demonstração da "Saúde do backup" (ver [generateHealthDemo]).
///
/// Uso: `dart run bin/gen_health_demo.dart --out PASTA` (no temp do sistema).
void main(List<String> args) {
  final i = args.indexOf('--out');
  if (i < 0 || i + 1 >= args.length) {
    stdout.writeln('Uso: dart run bin/gen_health_demo.dart --out <pasta vazia no temp>');
    exit(64);
  }
  final out = args[i + 1];
  generateHealthDemo(out);
  stdout
    ..writeln('Demonstração da saúde do backup gerada em: ${p.canonicalize(out)}')
    ..writeln(r'Cadastre PC\Fotos, HD de backup e OneDrive, escaneie e abra Saúde.');
}
