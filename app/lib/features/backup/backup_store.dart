import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

/// Onde o assistente "Fazer backup" parou (para continuar depois de pausar ou
/// de fechar o app). Só o catálogo; nenhum arquivo.
///
/// Vale para qualquer origem (celular, HD, pendrive, cartão ou pasta do PC) e
/// para mais de uma ao mesmo tempo; o destino é sempre um HD.
class BackupSession {
  const BackupSession({
    required this.originIds,
    required this.hdId,
    this.step = 0,
    this.folders = const {},
    this.template = '{original}',
    this.copyOperationIds = const [],
    this.mirror = false,
  });

  /// "Copiar um HD para outro HD (2ª cópia)" (Fase 10.2, ADR 0031).
  final bool mirror;

  /// As origens escolhidas, na ordem do passo 1.
  final List<String> originIds;
  final String hdId;

  /// Passo atual (0 = escolher … 5 = prévia e cópia).
  final int step;

  /// Pasta no HD de cada origem (id da origem → pasta).
  final Map<String, String> folders;
  final String template;

  /// Cópias começadas (uma por origem com algo a copiar).
  final List<String> copyOperationIds;

  Map<String, Object?> toJson() => {
    'originIds': originIds,
    'hdId': hdId,
    'step': step,
    'folders': folders,
    'template': template,
    'copyOperationIds': copyOperationIds,
    if (mirror) 'mirror': true,
  };

  /// Lê também a sessão da versão anterior (só celular: `phoneId`, `folder`
  /// e `copyOperationId`), para continuar um backup começado na beta.7.
  static BackupSession? fromJson(Object? j) {
    if (j is! Map) return null;
    final hd = j['hdId'];
    if (hd is! String) return null;
    final legacyPhone = j['phoneId'];
    final origins = j['originIds'] is List
        ? [for (final o in j['originIds'] as List) ?(o is String ? o : null)]
        : [?(legacyPhone is String ? legacyPhone : null)];
    if (origins.isEmpty) return null;
    final folders = <String, String>{
      if (j['folders'] is Map)
        for (final MapEntry(:key, :value) in (j['folders'] as Map).entries)
          if (key is String && value is String) key: value,
      if (legacyPhone is String && j['folder'] is String) legacyPhone: j['folder'] as String,
    };
    final legacyOp = j['copyOperationId'];
    return BackupSession(
      originIds: origins,
      hdId: hd,
      step: (j['step'] as num?)?.toInt() ?? 0,
      folders: folders,
      template: (j['template'] as String?) ?? '{original}',
      copyOperationIds: j['copyOperationIds'] is List
          ? [for (final o in j['copyOperationIds'] as List) ?(o is String ? o : null)]
          : [?(legacyOp is String ? legacyOp : null)],
      mirror: j['mirror'] == true,
    );
  }
}

/// Guarda a sessão do assistente.
abstract interface class BackupStore {
  Future<BackupSession?> load();
  Future<void> save(BackupSession? session);
}

/// Na memória (testes e padrão sem catálogo).
class MemoryBackupStore implements BackupStore {
  BackupSession? _session;

  @override
  Future<BackupSession?> load() async => _session;

  @override
  Future<void> save(BackupSession? session) async => _session = session;
}

/// No catálogo (tabela `settings`), para sobreviver a fechar o app. A chave é
/// a mesma da versão só de celular, para continuar um backup já começado.
class CatalogBackupStore implements BackupStore {
  CatalogBackupStore(this.settings);
  final SettingsStore settings;
  static const key = 'phoneBackup.session';

  @override
  Future<BackupSession?> load() async {
    final v = await settings.get(key);
    return BackupSession.fromJson(v is String ? jsonDecode(v) : v);
  }

  @override
  Future<void> save(BackupSession? session) => settings.set(key, session?.toJson());
}

final backupStoreProvider = Provider<BackupStore>((ref) => MemoryBackupStore());

/// Sessão salva (recarregada com `ref.invalidate`).
final backupSessionProvider = FutureProvider<BackupSession?>((ref) => ref.watch(backupStoreProvider).load());
