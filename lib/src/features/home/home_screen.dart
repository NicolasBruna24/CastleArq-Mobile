import 'package:castlearq_mobile/src/features/workstation/application/pairing_controller.dart';
import 'package:castlearq_mobile/src/features/workstation/application/availability.dart';
import 'package:material_ui/material_ui.dart';

import 'workstation_status.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.pairing, this.realChat = false});
  final PairingController pairing;
  final bool realChat;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PairingController get pairing => widget.pairing;

  @override
  void dispose() {
    pairing.leave();
    super.dispose();
  }

  Future<void> _unlink() async {
    final review = pairing.stage == PairingStage.review;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          review
              ? '¿Olvidar la credencial local?'
              : '¿Olvidar esta workstation?',
        ),
        content: const Text(
          'Se borrará la credencial de este teléfono. Para revocar el dispositivo en Core, el propietario debe retirarlo desde la workstation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Desvincular'),
          ),
        ],
      ),
    );
    if (mounted && accepted == true) await pairing.unlink();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) pairing.cancel();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Workstation')),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: pairing,
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: _content(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    final stage = pairing.stage;
    final endpoint = pairing.endpoint;
    final idle =
        stage == PairingStage.idle || stage == PairingStage.unsupported;
    final checking = stage == PairingStage.confirm;
    final scan =
        idle || (stage == PairingStage.identityError && endpoint == null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Semantics(
          liveRegion: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: theme.colorScheme.surfaceContainerHighest,
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    children: [
                      Icon(stage.icon, color: stage.color(theme.colorScheme)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          idle ? 'Workstation: Desconectado' : stage.label,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  if (pairing.version case final version?)
                    Text(
                      pairing.deviceId == null
                          ? 'Invitación LAN v$version'
                          : 'Vínculo LAN v$version',
                    ),
                  if (endpoint != null)
                    Text(
                      '${endpoint.ip}:${endpoint.port}',
                      style: theme.textTheme.titleMedium,
                    ),
                  Text(pairing.message ?? stage.description),
                ],
              ),
            ),
          ),
        ),
        if (scan) ...[
          if (stage != PairingStage.unsupported)
            const Text(
              'En la consola de Core, genera una invitación con INVITE V2 o usa INVITE para v1. Escanea el QR antes de que expire.',
            ),
          FilledButton.icon(
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Conectar una workstation'),
            onPressed: stage == PairingStage.unsupported || pairing.limited
                ? null
                : pairing.scan,
          ),
        ],
        if (pairing.comparisonCode case final code?) ...[
          Semantics(
            label: 'Código de comparación',
            child: Text(
              code,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
          ),
          if (pairing.spki case final spki?) ...[
            const Text(
              'Compara el código, la huella de la CA y la de la clave del teléfono con el propietario antes de aprobar en Core. Si difieren, cancela.',
            ),
            Text(
              'Clave del teléfono · SHA-256 SPKI',
              style: theme.textTheme.titleSmall,
            ),
            Text(
              spki,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ] else
            const Text(
              'El propietario debe comparar este código y la huella completa antes de aprobar en Core. Si no coinciden, cancela.',
            ),
        ],
        if (pairing.availability case final check?) _Permissions(check),
        if (pairing.canCancel && !checking)
          OutlinedButton(
            onPressed: pairing.cancel,
            child: const Text('Cancelar'),
          ),
        if (pairing.canReconnect ||
            (pairing.limited && pairing.deviceId != null))
          FilledButton.icon(
            icon: const Icon(Icons.refresh),
            onPressed: pairing.canReconnect ? pairing.reconnect : null,
            label: Text(switch (stage) {
              PairingStage.provisional => 'Reintentar activación',
              PairingStage.connected ||
              PairingStage.restricted => 'Actualizar estado',
              _ => 'Reintentar conexión',
            }),
          ),
        if (stage == PairingStage.locked)
          FilledButton(
            onPressed: pairing.restore,
            child: const Text('Volver a verificar'),
          ),
        if (endpoint != null) ...[
          if (checking)
            const Text(
              'Verifica la IP, el puerto y los 64 caracteres de la huella. Si algún dato difiere, cancela.',
            ),
          Text('Huella SHA-256', style: theme.textTheme.titleSmall),
          Text(
            endpoint.serverId,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
            ),
          ),
          if (pairing.deviceId case final id?) Text('Dispositivo\n$id'),
          if (checking) ...[
            FilledButton(
              onPressed: () => pairing.confirm(endpoint),
              child: const Text('Verifiqué la IP, el puerto y la huella'),
            ),
            OutlinedButton(
              onPressed: pairing.cancel,
              child: const Text('Cancelar'),
            ),
          ],
        ],
        if (pairing.canUnlink) ...[
          if (pairing.version == 1)
            const Text(
              'Para pasar a v2 revisa la baja con el propietario, desvincula y escanea una nueva invitación INVITE V2.',
            ),
          const Divider(),
          OutlinedButton.icon(
            onPressed: _unlink,
            icon: const Icon(Icons.link_off),
            label: const Text('Desvincular'),
          ),
          const Text(
            'Solo se elimina el vínculo de este teléfono. El propietario gestiona la revocación en Core.',
          ),
        ],
        Text(
          widget.realChat
              ? "Modo real. Los mensajes se envían a Core en una sesión abierta."
              : 'Modo demostración local. El chat genera respuestas simuladas y no envía mensajes a Core.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _Permissions extends StatelessWidget {
  const _Permissions(this.check);
  final Availability check;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final capabilities = check.capabilities;
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(check.checkedAt),
      alwaysUse24HourFormat: true,
    );
    Widget permission(String name, bool granted) => Row(
      children: [
        Icon(
          granted ? Icons.check_circle_outline : Icons.lock_outline,
          color: granted
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text('$name · ${granted ? "Autorizado" : "Sin permiso"}'),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(
          'Acceso verificado a las $time',
          style: theme.textTheme.titleMedium,
        ),
        permission('Estado (status.read)', check.statusAllowed),
        permission('Capacidades (capabilities.read)', capabilities != null),
        if (capabilities != null)
          Text(
            'Límite de ${capabilities.requestsPerMinute} solicitudes por minuto y ${capabilities.inFlight} simultáneas.',
            style: theme.textTheme.bodySmall,
          ),
      ],
    );
  }
}
