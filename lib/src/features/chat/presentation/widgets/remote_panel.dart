import 'package:material_ui/material_ui.dart';

import '../../../home/workstation_status.dart';
import '../../../workstation/application/pairing_controller.dart';
import '../../application/chat_controller.dart';
import '../../domain/remote_inference.dart';

/// Estado y acciones del mismo proveedor que utiliza el compositor.
class RemotePanel extends StatelessWidget {
  const RemotePanel({
    super.key,
    required this.chat,
    required this.pairing,
    required this.openWorkstation,
  });
  final ChatController chat;
  final PairingController pairing;
  final VoidCallback openWorkstation;

  String _status(RemoteStage stage) => switch (stage) {
    RemoteStage.idle => 'Sin sesión. Consulta los modelos de Core.',
    RemoteStage.discovering => 'Consultando modelos…',
    RemoteStage.available => 'Modelos disponibles',
    RemoteStage.empty =>
      'Core no tiene modelos publicados para este dispositivo.',
    RemoteStage.incompatible => 'LAN v1 solo permite conectividad. Vincula mediante LAN v2 para conversar.',
    RemoteStage.unauthorized =>
      'Chat sin autorización. Revisa el acceso en la workstation.',
    RemoteStage.disabled => 'La inferencia está deshabilitada en Core.',
    RemoteStage.insufficientPermissions =>
      'Permisos insuficientes para conversar.',
    RemoteStage.unauthorizedOrUnpublished =>
      'Chat no autorizado o sin publicación.',
    RemoteStage.unavailable => 'Workstation no disponible.',
    RemoteStage.preparing =>
      'Abriendo sesión… Preparar el modelo puede tardar más de medio minuto.',
    RemoteStage.ready =>
      'Sesión lista · ${pairing.remote.turnCount} de ${pairing.remote.limits!.maxTurns} turnos',
    RemoteStage.waiting =>
      'Esperando respuesta… El primer texto puede tardar más de medio minuto.',
    RemoteStage.generating => 'Generando respuesta provisional…',
    RemoteStage.requestingCancel => 'Detención solicitada…',
    RemoteStage.cancelling =>
      'Detención pendiente. Core aún no confirma la liberación.',
    RemoteStage.reconciling => 'Comprobando la sesión en Core…',
    RemoteStage.interrupted =>
      'Conexión interrumpida. Resultado incierto hasta comprobar la sesión.',
    RemoteStage.closing => 'Cerrando sesión…',
    RemoteStage.closed =>
      'Sesión cerrada. La siguiente empezará sin contexto previo.',
    RemoteStage.cancelled => 'Detención confirmada. La sesión se cerró.',
    RemoteStage.lost =>
      'Sesión perdida. El contexto anterior ya no está disponible.',
    RemoteStage.expired =>
      'Sesión caducada. Inicia otra sin el contexto anterior.',
    RemoteStage.openingUnconfirmed => 'Apertura sin confirmar. Puede quedar una reserva. Revisa Core o sustituye el acceso.',
    RemoteStage.closeUnconfirmed =>
      'Cierre sin confirmar. Comprueba la liberación en Core.',
    RemoteStage.cleanupUnconfirmed => 'Liberación sin confirmar. Revisa el motor en la workstation antes de continuar.',
  };

  String? get _warning => switch (chat.problem) {
    null => null,
    RemoteProblem.missingReply => 'Core confirmó un turno cuyo texto no se pudo recuperar. La respuesta se perdió.',
    RemoteProblem.accessReplaced =>
      'El acceso cambió. Se perdió el contexto anterior.',
    RemoteProblem.identity =>
      'No se pudo verificar la identidad. Comprueba el vínculo.',
    RemoteProblem.invalidInput =>
      'Revisa el tamaño del mensaje y el máximo de generación.',
    RemoteProblem.authorization =>
      'Core retiró el acceso, el permiso o la publicación.',
    RemoteProblem.admissionDenied =>
      'Core rechazó la apertura. Revisa la admisión local.',
    RemoteProblem.staleOffer => 'La oferta cambió. Actualiza el catálogo.',
    RemoteProblem.busy =>
      'Core está ocupado. Espera antes de intentarlo de nuevo.',
    RemoteProblem.rateLimited =>
      'Límite de solicitudes. Espera ${chat.retryAfter?.inSeconds ?? 60} s antes de reintentar.',
    RemoteProblem.budget => 'Presupuesto insuficiente. Revisa el mensaje, los tokens o el tiempo restante de sesión.',
    RemoteProblem.cancelUnconfirmed => 'Detención sin confirmar.',
    RemoteProblem.inconsistent =>
      'El estado de Core no coincide con este turno. Se perdió el contexto.',
    RemoteProblem.expired => 'El plazo venció. Comprueba el acceso.',
    RemoteProblem.cleanup => 'El motor puede seguir reservado.',
    RemoteProblem.unavailable => 'El recurso de Core ya no está disponible.',
    RemoteProblem.timeout => 'Se agotó el plazo. No se repitió la solicitud.',
    RemoteProblem.execution => 'Core interrumpió la respuesta.',
    RemoteProblem.network || RemoteProblem.protocol =>
      'Respuesta interrumpida. No se guardó el borrador.',
  };

  Future<void> _budget(BuildContext context) async {
    final limits = pairing.remote.limits!;
    final result = await showDialog<int>(
      context: context,
      builder: (_) => _TokenDialog(limits, chat.tokens),
    );
    if (result != null &&
        context.mounted &&
        identical(limits, pairing.remote.limits)) {
      chat.setTokens(result);
    }
  }

  Future<void> _renew(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('¿Sustituir el acceso?'),
        content: const Text(
          'Se perderá el contexto remoto. Debes volver a seleccionar un modelo. Esto no confirma la liberación del motor.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Sustituir acceso'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) await pairing.replaceAccess();
  }

  @override
  Widget build(BuildContext context) {
    final remote = pairing.remote;
    final stage = remote.stage;
    final connected =
        pairing.stage == PairingStage.connected ||
        pairing.stage == PairingStage.restricted;
    final ready = stage == RemoteStage.ready;
    final theme = Theme.of(context);
    final status = pairing.version == 1
        ? _status(RemoteStage.incompatible)
        : !connected &&
              !remote.holdsAccess &&
              !{
                RemoteStage.lost,
                RemoteStage.expired,
                RemoteStage.unauthorized,
              }.contains(stage)
        ? 'Workstation: ${pairing.stage.label}'
        : _status(stage);
    final canDiscover =
        connected &&
        !remote.busy &&
        !remote.holdsAccess &&
        !chat.isSending &&
        !{
          RemoteStage.cleanupUnconfirmed,
          RemoteStage.incompatible,
          RemoteStage.insufficientPermissions,
          RemoteStage.unauthorized,
        }.contains(stage);
    final selected = remote.limits != null || stage == RemoteStage.preparing;
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (selected && chat.model != null)
              Text(chat.model!.name, style: theme.textTheme.titleMedium),
            Semantics(
              liveRegion: true,
              child: Text(status, style: theme.textTheme.bodyMedium),
            ),
            if (_warning case final warning?)
              Semantics(
                liveRegion: true,
                child: Text(
                  warning,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            if (canDiscover && stage == RemoteStage.available)
              for (final model in remote.models)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(model.name, style: theme.textTheme.titleMedium),
                        Text(
                          'Contexto de ${model.limits.contextTokens} tokens · Hasta ${model.limits.maxTokens} por respuesta',
                        ),
                        Text(
                          '${model.limits.maxMessageBytes} bytes por mensaje · ${model.limits.maxTurns} turnos',
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: () => chat.open(model),
                          child: const Text('Abrir sesión'),
                        ),
                      ],
                    ),
                  ),
                ),
            Wrap(
              spacing: 8,
              children: [
                if (!connected || stage == RemoteStage.incompatible)
                  TextButton(
                    onPressed: openWorkstation,
                    child: const Text('Ver workstation'),
                  ),
                if (!connected && pairing.canReconnect)
                  TextButton(
                    onPressed: pairing.reconnect,
                    child: const Text('Reconectar'),
                  ),
                if (canDiscover)
                  TextButton.icon(
                    onPressed: chat.discover,
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      stage == RemoteStage.available
                          ? 'Actualizar modelos'
                          : chat.conversation.isEmpty
                          ? 'Buscar modelos'
                          : 'Nueva conversación',
                    ),
                  ),
                if (ready && !chat.isSending) ...[
                  TextButton(
                    onPressed: () => _budget(context),
                    child: Text('Máx. ${chat.tokens} tokens'),
                  ),
                  TextButton(
                    onPressed: remote.close,
                    child: const Text('Cerrar sesión'),
                  ),
                ],
                if (stage == RemoteStage.closeUnconfirmed)
                  TextButton(
                    onPressed: remote.close,
                    child: const Text('Reintentar cierre'),
                  ),
                if (connected &&
                    {
                      RemoteStage.interrupted,
                      RemoteStage.cancelling,
                    }.contains(stage))
                  TextButton(
                    onPressed: remote.reconcile,
                    child: const Text('Comprobar estado'),
                  ),
                if (stage == RemoteStage.openingUnconfirmed ||
                    (!remote.holdsAccess &&
                        chat.problem == RemoteProblem.budget))
                  TextButton(
                    onPressed: () => _renew(context),
                    child: const Text('Renovar acceso'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TokenDialog extends StatefulWidget {
  const _TokenDialog(this.limits, this.initial);
  final ModelLimits limits;
  final int initial;
  @override
  State<_TokenDialog> createState() => _TokenDialogState();
}

class _TokenDialogState extends State<_TokenDialog> {
  late final _input = TextEditingController(text: widget.initial.toString());
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = int.tryParse(_input.text, radix: 10);
    final valid =
        value != null && value >= 1 && value <= widget.limits.maxTokens;
    return AlertDialog(
      scrollable: true,
      title: const Text('Máximo de generación'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'La ventana de contexto de ${widget.limits.contextTokens} tokens incluye el historial, el mensaje y la respuesta.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Tokens por respuesta',
              helperText: 'De 1 a ${widget.limits.maxTokens}',
              errorText: valid ? null : 'Valor fuera del intervalo',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Volver'),
        ),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, value) : null,
          child: const Text('Aplicar'),
        ),
      ],
    );
  }
}
