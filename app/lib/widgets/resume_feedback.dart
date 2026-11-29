import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fotoatlas_core/fotoatlas_core.dart';

import '../app/providers.dart';
import '../l10n/format.dart';
import 'task_notice.dart';

/// Texto do resultado de "Continuar" uma cópia ([now] para os testes).
String resumeOutcomeMessage(ResumeOutcome o, {DateTime? now}) {
  final at = formatClock(now ?? DateTime.now());
  return switch (o.result) {
    ResumeResult.running => 'A cópia continuou ($at).',
    ResumeResult.queued => 'A cópia está na fila: começa quando a outra terminar.',
    ResumeResult.finished => 'A cópia terminou.',
    ResumeResult.pausedAgain => 'Tentei de novo às $at e não deu para continuar: ${o.view?.pauseReason ?? 'pausada.'}',
    ResumeResult.gone => 'Essa tarefa não existe mais.',
  };
}

/// "Continuar" que sempre responde na tela: o aviso diz se a cópia voltou a
/// andar, está na fila ou pausou de novo (com o motivo). Antes, quando ela
/// pausava de novo pelo mesmo motivo, nada mudava e parecia que o botão não
/// fazia nada (1.3.0-beta.8).
Future<void> resumeCopyWithFeedback(BuildContext context, WidgetRef ref, String operationId) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(
        key: ValueKey('resume-trying'),
        content: Text('Tentando continuar a cópia…'),
        duration: Duration(seconds: 3),
      ),
    );
  ResumeOutcome outcome;
  try {
    outcome = await ref.read(backendProvider).resumeCopyAndReport(operationId);
  } on Object catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('resume-result'),
          content: Text('Não deu para continuar: $e'),
          duration: taskNoticeDuration,
        ),
      );
    return;
  }
  final paused = outcome.result == ResumeResult.pausedAgain;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('resume-result'),
        content: Text(resumeOutcomeMessage(outcome)),
        // O motivo de uma pausa precisa de tempo para ser lido.
        duration: paused ? const Duration(seconds: 12) : taskNoticeDuration,
        showCloseIcon: paused,
      ),
    );
}
