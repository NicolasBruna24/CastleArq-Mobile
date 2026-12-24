import 'package:castlearq_mobile/src/features/home/workstation_status.dart';
import 'package:material_ui/material_ui.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.status = WorkstationStatus.disconnected});

  final WorkstationStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('CastleArq Mobile')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 12,
                        color: status.indicatorColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Workstation: ${status.label}',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(status.message, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    icon: const Icon(Icons.link_off),
                    label: const Text('Conectar una workstation'),
                    onPressed: null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Funcionalidad pendiente. Todavía no es posible vincular '
                    'una workstation en esta fase.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
