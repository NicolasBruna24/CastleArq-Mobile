import 'package:material_ui/material_ui.dart';

enum WorkstationStatus { disconnected }

extension WorkstationStatusPresentation on WorkstationStatus {
  String get label => switch (this) {
    WorkstationStatus.disconnected => 'Desconectado',
  };

  String get message => switch (this) {
    WorkstationStatus.disconnected =>
      'Todavía no existe una workstation vinculada.',
  };

  Color get indicatorColor => switch (this) {
    WorkstationStatus.disconnected => Colors.grey,
  };
}
