import 'package:drift/drift.dart';

part 'catalog_database.g.dart';

/// Banco do catálogo (schema em `schema.drift`, documentado em
/// `docs/schema-v1.md`). Pragmas, checagem de versão e backup antes de
/// migração ficam em `catalog.dart`, antes de o drift abrir a conexão.
@DriftDatabase(include: {'schema.drift'})
class CatalogDatabase extends _$CatalogDatabase {
  CatalogDatabase(super.e);

  static const int currentSchemaVersion = 12;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    // Cada passo vN→vN+1 roda dentro da transação de migração do drift: se
    // falhar, nada muda. Só mudanças aditivas (docs/schema-v1.md §3).
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(fileInstances, fileInstances.hashError);
        await m.createTable(savedScopes);
      }
      if (from < 3) {
        await m.addColumn(sources, sources.deviceSerial);
        await m.addColumn(sources, sources.devicePlatform);
        await m.addColumn(fileInstances, fileInstances.deviceObjectId);
      }
      if (from < 4) {
        await m.createTable(moments);
        await m.createIndex(ixMomentsStart);
        await m.createTable(momentEdits);
        await m.createTable(clockCorrections);
        for (final c in [
          mediaMetadata.bodySerial,
          mediaMetadata.metaStatus,
          mediaMetadata.metaError,
          mediaMetadata.effUtcMs,
          mediaMetadata.effLocal,
          mediaMetadata.effOffsetMin,
          mediaMetadata.effSource,
          mediaMetadata.effConfidence,
          mediaMetadata.clockCorrectionId,
          mediaMetadata.effYear,
          mediaMetadata.effMonth,
          mediaMetadata.effDay,
          mediaMetadata.effMinute,
          mediaMetadata.effWeekday,
          mediaMetadata.momentId,
        ]) {
          await m.addColumn(mediaMetadata, c);
        }
        await m.createIndex(ixMmEff);
        await m.createIndex(ixMmYm);
        await m.createIndex(ixMmMoment);
      }
      if (from < 5) {
        await m.addColumn(operationItems, operationItems.expectedMtime);
        await m.addColumn(operationItems, operationItems.undoOfItemId);
      }
      if (from < 6) {
        await m.createTable(integrityRuns);
        await m.createTable(integrityRunItems);
        await m.addColumn(integrityChecks, integrityChecks.runId);
        await m.addColumn(integrityChecks, integrityChecks.expectedContentId);
        await m.addColumn(integrityChecks, integrityChecks.reason);
        await m.createIndex(ixIcRun);
      }
      if (from < 7) {
        await m.addColumn(fileInstances, fileInstances.integrityResolvedAt);
      }
      if (from < 8) {
        await m.createTable(visualHashes);
        await m.createTable(visualDismissals);
      }
      if (from < 9) {
        await m.addColumn(mediaMetadata, mediaMetadata.contentIdentifier);
        await m.createTable(mediaItems);
        await m.createTable(mediaItemMembers);
        await m.createIndex(ixMimContent);
      }
      if (from < 10) {
        await m.createTable(takeoutJson);
        // Única exceção às mudanças aditivas (ADR 0025): o CHECK de date_source
        // ganha 'takeout'. O SQLite não muda CHECK no lugar, então a tabela é
        // refeita com os mesmos dados, na mesma transação (e com o backup
        // pre-migracao feito antes). Nenhuma outra tabela aponta para ela.
        await m.alterTable(TableMigration(mediaMetadata));
      }
      if (from < 11) {
        // Segunda exceção (ADR 0027, aprovada pelo usuário): o CHECK de
        // operations.kind ganha 'dedupe_trash' ("Limpar repetidos"). A tabela é
        // refeita com os mesmos dados; operation_items, operation_events,
        // integrity_checks e o próprio undo_of apontam para ela pelo nome, que
        // não muda. O alterTable desliga as chaves estrangeiras só durante a
        // troca; a conferência abaixo garante que nenhuma referência quebrou.
        await m.alterTable(TableMigration(operations));
        final broken = await customSelect('PRAGMA foreign_key_check').get();
        if (broken.isNotEmpty) {
          throw StateError('Migração v11: ${broken.length} referência(s) quebrada(s) depois de refazer operations.');
        }
      }
      if (from < 12) {
        // Saúde do backup (ADR 0030): só uma coluna nova, com padrão "em casa".
        await m.addColumn(sources, sources.place);
      }
    },
    beforeOpen: (details) async {
      // O alterTable pode ter desligado as chaves estrangeiras nesta conexão.
      if (details.hadUpgrade) await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
