import 'package:castlearq_mobile/src/features/home/workstation_status.dart';
import 'package:castlearq_mobile/src/features/workstation/application/pairing_controller.dart';
import 'package:material_ui/material_ui.dart';

class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({
    super.key,
    required this.stage,
    required this.isDemonstrationMode,
    required this.onOpen,
  });

  final PairingStage stage;
  final bool isDemonstrationMode;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(stage.icon, size: 20, color: stage.color(scheme)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        'Workstation: ${stage.label}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 4),
              Text(stage.description, style: theme.textTheme.bodyMedium),
              if (isDemonstrationMode) ...[
                const SizedBox(height: 4),
                Text(
                  stage == PairingStage.idle ||
                          stage == PairingStage.unsupported
                      ? 'Modo demostración local — Respuestas simuladas, sin modelo ni conexión.'
                      : 'Modo demostración local — Respuestas simuladas. El chat no envía mensajes a la workstation.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
