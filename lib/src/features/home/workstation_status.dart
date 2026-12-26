import 'package:material_ui/material_ui.dart';

enum WorkstationStatus { disconnected, linked, pending }

extension WorkstationStatusPresentation on WorkstationStatus {
  String get label => switch (this) {
    WorkstationStatus.disconnected => 'Desconectado',
    WorkstationStatus.linked => 'Vinculada',
    WorkstationStatus.pending => 'Pendiente',
  };

  String get message => switch (this) {
    WorkstationStatus.disconnected =>
      'Todavía no existe una workstation vinculada.',
    WorkstationStatus.linked =>
      'Vinculación guardada. El chat sigue en modo local.',
    WorkstationStatus.pending => 'Revisa la vinculación en Workstation.',
  };

  Color get indicatorColor => switch (this) {
    WorkstationStatus.disconnected => Colors.grey,
    WorkstationStatus.linked => Colors.teal,
    WorkstationStatus.pending => Colors.orange,
  };
}
