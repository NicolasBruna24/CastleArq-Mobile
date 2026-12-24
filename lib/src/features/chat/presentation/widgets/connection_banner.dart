import 'package:castlearq_mobile/src/features/home/workstation_status.dart';
import 'package:material_ui/material_ui.dart';

/// Banner de estado: reutiliza la presentación de [WorkstationStatus]
/// y añade el aviso permanente del modo demostración.
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({
    super.key,
    required this.status,
    required this.isDemonstrationMode,
  });

  final WorkstationStatus status;
  final bool isDemonstrationMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.circle, size: 12, color: status.indicatorColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Workstation: ${status.label}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(status.message, style: theme.textTheme.bodyMedium),
            if (isDemonstrationMode) ...[
              const SizedBox(height: 4),
              Text(
                'Modo demostración local — Respuestas simuladas, sin '
                'modelo ni conexión.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
