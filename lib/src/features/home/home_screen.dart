import 'package:castlearq_mobile/src/features/workstation/application/pairing_controller.dart';
import 'package:material_ui/material_ui.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.pairing});
  final PairingController pairing;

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
              ? '¿Confirmaste la baja en Core?'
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
            child: Text(review ? 'Baja confirmada. Borrar' : 'Desvincular'),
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
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: ListenableBuilder(
                  listenable: pairing,
                  builder: (context, _) {
                    final theme = Theme.of(context);
                    final endpoint = pairing.endpoint;
                    final stage = pairing.stage;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 16,
                      children: [
                        Text(switch (stage) {
                          PairingStage.idle || PairingStage.unsupported =>
                            'Workstation: Desconectado',
                          PairingStage.loading => 'Verificando credencial…',
                          PairingStage.scanning => 'Leyendo invitación…',
                          PairingStage.confirm => 'Verifica la workstation',
                          PairingStage.approval => 'Esperando aprobación',
                          PairingStage.saving => 'Actualizando credencial…',
                          PairingStage.activating => 'Activando acceso…',
                          PairingStage.linked => 'Workstation vinculada',
                          PairingStage.provisional =>
                            'Activación sin confirmar',
                          PairingStage.review => 'Revisa la vinculación',
                          PairingStage.locked => 'Almacenamiento no disponible',
                        }, style: theme.textTheme.titleLarge),
                        if (pairing.message case final message?)
                          Text(message, style: theme.textTheme.bodyLarge),
                        if (stage == PairingStage.confirm)
                          const Text(
                            'Compara la IP, el puerto y los 64 caracteres de la huella con la consola de Core. Si algún dato difiere, cancela.',
                          ),
                        if (endpoint != null) ...[
                          Text(
                            '${endpoint.ip}:${endpoint.port}',
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            'SHA-256\n${endpoint.serverId}',
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                        ],
                        if (pairing.deviceId case final id?)
                          Text('Dispositivo\n$id'),
                        if (stage == PairingStage.idle ||
                            stage == PairingStage.unsupported) ...[
                          if (stage == PairingStage.idle)
                            const Text(
                              'En la consola de Core, genera una invitación con INVITE. Escanea el QR antes de que expire.',
                            ),
                          FilledButton.icon(
                            icon: const Icon(Icons.qr_code_scanner),
                            label: const Text('Conectar una workstation'),
                            onPressed:
                                stage == PairingStage.idle && !pairing.limited
                                ? pairing.scan
                                : null,
                          ),
                        ],
                        if (stage == PairingStage.confirm && endpoint != null)
                          FilledButton(
                            onPressed: () => pairing.confirm(endpoint),
                            child: const Text(
                              'Verifiqué la IP, el puerto y la huella',
                            ),
                          ),
                        if (pairing.comparisonCode case final code?) ...[
                          Text(
                            code,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineMedium,
                          ),
                          const Text(
                            'El propietario debe comparar este código y la huella completa antes de aprobar en Core. Si no coinciden, cancela.',
                          ),
                        ],
                        if (stage == PairingStage.provisional)
                          const Text(
                            'Reintenta con la misma credencial. La primera activación dispone de 60 segundos desde el alta.',
                          ),
                        if (stage == PairingStage.review)
                          const Text(
                            'Core rechazó la credencial. Un 401 no confirma la revocación. Consulta al propietario antes de confirmar la baja.',
                          ),
                        if (stage == PairingStage.linked)
                          Text(
                            pairing.hasAccess
                                ? 'Acceso temporal activo. El chat sigue en modo demostración.'
                                : 'La credencial se conserva en este teléfono. Puedes solicitar un nuevo acceso temporal.',
                          ),
                        if (stage == PairingStage.locked)
                          FilledButton(
                            onPressed: pairing.restore,
                            child: const Text('Volver a verificar'),
                          ),
                        if (stage == PairingStage.provisional ||
                            (stage == PairingStage.linked &&
                                !pairing.hasAccess))
                          FilledButton(
                            onPressed: pairing.limited
                                ? null
                                : pairing.reconnect,
                            child: Text(
                              stage == PairingStage.linked
                                  ? 'Obtener acceso'
                                  : 'Reintentar activación',
                            ),
                          ),
                        if ({
                          PairingStage.linked,
                          PairingStage.provisional,
                          PairingStage.review,
                          PairingStage.locked,
                        }.contains(stage))
                          OutlinedButton(
                            onPressed: _unlink,
                            child: Text(
                              stage == PairingStage.review
                                  ? 'Confirmar baja en Core'
                                  : 'Desvincular',
                            ),
                          ),
                        if (pairing.canCancel)
                          OutlinedButton(
                            onPressed: pairing.cancel,
                            child: const Text('Cancelar'),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
