import 'package:drift/drift.dart' show Variable;
import 'package:fotoatlas_core/fotoatlas_core.dart';
import 'package:test/test.dart';

import '../support/test_core.dart';

/// Lembretes de backup e rodízio do HD fora de casa (Fase 10.4, ADR 0033).
void main() {
  List<int> bytes(int seed) => List.generate(300, (i) => (seed * 31 + i) % 251);
  const day = Duration(days: 1);

  late TestEnv env;
  late String origin;
  late String hd;
  late String opId;
  late DateTime finished;

  ReminderService reminders() => env.core.reminders;

  Future<Map<String, Reminder>> due(DateTime at) async => {
    for (final r in await reminders().due(now: at)) r.sourceId: r,
  };

  setUp(() async {
    env = await TestEnv.open();
    final hd2 = env.addVolume('HD2');
    env
      ..write('Celular/a.jpg', bytes(1))
      ..write('Celular/b.jpg', bytes(2));
    origin = await env.addFolder('Celular');
    hd = await env.addFolder('Backup', volume: hd2);
    await env.scan(origin);
    await env.scan(hd);
    await env.hashAll();
    // Um backup de verdade (cópia conferida) da origem para o HD.
    final ids = await env.core.compare.missingContentIds(Scope([ScopeEntry(origin)]), Scope([ScopeEntry(hd)]));
    opId = await env.core.copies.start(
      await env.core.copies.preview(CopyRequest(contentIds: ids, destSourceId: hd, preferSourceIds: [origin])),
    );
    await env.core.copies.waitIdle();
    final row = await env.db
        .customSelect('SELECT finished_at FROM operations WHERE id = ?', variables: [Variable.withString(opId)])
        .getSingle();
    finished = DateTime.fromMillisecondsSinceEpoch(row.read<int>('finished_at'), isUtc: true);
  });

  test('backup atrasado: aparece no dia 30 (não no 29), diz o HD; concluído com erros conta, cancelado não', () async {
    expect(await due(finished.add(day * 29)), isEmpty);
    var r = (await due(finished.add(day * 30)))[origin]!;
    expect((r.kind, r.days, r.limitDays, r.destName, r.failedLast), (ReminderKind.backupOverdue, 30, 30, 'Backup', 0));
    expect((await due(finished.add(day * 31)))[origin]!.days, 31);

    // Concluída com erros: conta como backup, e o aviso diz quantos ficaram de fora.
    await env.db.customStatement("UPDATE operations SET status = 'completed_with_errors' WHERE id = ?", [opId]);
    await env.db.customStatement(
      "UPDATE operation_items SET state = 'failed' WHERE id = (SELECT MIN(id) FROM operation_items WHERE operation_id = ?)",
      [opId],
    );
    r = (await due(finished.add(day * 30)))[origin]!;
    expect((r.kind, r.failedLast), (ReminderKind.backupOverdue, 1));

    // Cancelada: não conta (uma pasta sem backup não ganha lembrete).
    await env.db.customStatement("UPDATE operations SET status = 'cancelled' WHERE id = ?", [opId]);
    expect(await due(finished.add(day * 60)), isEmpty);
  });

  test('celular não lido há tempo; nunca lido não ganha lembrete; um aviso por dispositivo', () async {
    await env.db.customStatement("UPDATE operations SET status = 'cancelled' WHERE id = ?", [opId]);
    await env.db.customStatement("UPDATE sources SET kind = 'phone' WHERE id = ?", [origin]);
    final read =
        (await env.db
                .customSelect(
                  "SELECT MAX(finished_at) AS at FROM scans WHERE source_id = ? AND status = 'completed'",
                  variables: [Variable.withString(origin)],
                )
                .getSingle())
            .read<int>('at');
    final readAt = DateTime.fromMillisecondsSinceEpoch(read, isUtc: true);
    expect(await due(readAt.add(day * 29)), isEmpty);
    final r = (await due(readAt.add(day * 30)))[origin]!;
    expect((r.kind, r.days), (ReminderKind.notRead, 30));

    // Com backup, o aviso é o do backup (nunca dois para o mesmo dispositivo).
    await env.db.customStatement("UPDATE operations SET status = 'completed' WHERE id = ?", [opId]);
    final both = await reminders().due(now: readAt.add(day * 40));
    expect(both.where((x) => x.sourceId == origin).map((x) => x.kind), [ReminderKind.backupOverdue]);

    // Nunca lido: sem lembrete (a Saúde do backup já mostra "nunca escaneado").
    await env.db.customStatement("UPDATE operations SET status = 'cancelled' WHERE id = ?", [opId]);
    await env.db.customStatement("UPDATE scans SET status = 'cancelled' WHERE source_id = ?", [origin]);
    expect((await due(readAt.add(day * 400))).containsKey(origin), isFalse);
  });

  test('rodízio: HD fora de casa sem receber cópias há 90 dias, com quantas fotos não estão nele', () async {
    await env.core.sources.setPlace(hd, SourcePlace.offsite);
    // Uma foto nova chega na origem (e não está no HD).
    env.write('Celular/c.jpg', bytes(3));
    await env.scan(origin);
    await env.hashAll();
    final last =
        (await env.db
                .customSelect(
                  "SELECT MAX(finished_at) AS at FROM scans WHERE source_id = ? AND status = 'completed'",
                  variables: [Variable.withString(hd)],
                )
                .getSingle())
            .read<int>('at');
    final base = DateTime.fromMillisecondsSinceEpoch(last, isUtc: true).isAfter(finished)
        ? DateTime.fromMillisecondsSinceEpoch(last, isUtc: true)
        : finished;
    expect((await due(base.add(day * 89))).containsKey(hd), isFalse, reason: 'prazo do HD fora de casa: 90 dias');
    final r = (await due(base.add(day * 90)))[hd]!;
    expect((r.kind, r.missing), (ReminderKind.offsiteRotation, 1));
  });

  test('"Lembrar em 7 dias", prazo próprio, desligar o dispositivo e todos', () async {
    final at = finished.add(day * 40);
    await reminders().snooze(origin, now: at);
    expect(await due(at), isEmpty);
    expect(await due(at.add(day * 6)), isEmpty);
    expect((await due(at.add(day * 8))).containsKey(origin), isTrue);

    await reminders().setDays(origin, 60);
    expect((await due(at.add(day * 8))).containsKey(origin), isFalse, reason: '48 dias < 60');
    expect((await due(finished.add(day * 61)))[origin]!.limitDays, 60);
    await reminders().setDays(origin, null);

    await reminders().setDeviceEnabled(origin, false);
    expect(await due(finished.add(day * 61)), isEmpty);
    await reminders().setDeviceEnabled(origin, true);
    await reminders().setEnabled(false);
    expect(await due(finished.add(day * 61)), isEmpty);
    expect((await reminders().settings()).enabled, isFalse);
  });
}
