import 'package:castlearq_mobile/src/features/workstation/application/pairing_controller.dart';
import 'package:material_ui/material_ui.dart';

/// La pantalla y el banner proyectan la misma etapa del controlador.
extension WorkstationStatusPresentation on PairingStage {
  String get label => switch (this) {
    PairingStage.loading => 'Recuperando vinculación',
    PairingStage.idle || PairingStage.unsupported => 'Desconectado',
    PairingStage.scanning => 'Leyendo invitación',
    PairingStage.generating => 'Generando identidad de dispositivo',
    PairingStage.expired => 'Credencial vencida',
    PairingStage.confirm => 'Verifica la workstation',
    PairingStage.approval => 'Esperando aprobación',
    PairingStage.saving => 'Guardando credencial',
    PairingStage.activating => 'Activando acceso',
    PairingStage.provisional => 'Activación pendiente',
    PairingStage.linked => 'Vinculada sin verificar',
    PairingStage.connecting => 'Comprobando conexión',
    PairingStage.connected => 'Conectada',
    PairingStage.restricted => 'Permisos insuficientes',
    PairingStage.throttled => 'Límite de solicitudes',
    PairingStage.unavailable => 'No disponible',
    PairingStage.identityError => 'Identidad sin verificar',
    PairingStage.review => 'Autenticación requerida',
    PairingStage.locked => 'Almacenamiento seguro no disponible',
    PairingStage.unlinking => 'Eliminando credencial local',
  };

  String get description => switch (this) {
    PairingStage.expired => 'Revisa el vínculo en Core, desvincula este teléfono y solicita un QR nuevo.',
    PairingStage.throttled =>
      'Espera a que termine la pausa antes de volver a conectar.',
    PairingStage.idle ||
    PairingStage.unsupported => 'Todavía no existe una workstation vinculada.',
    PairingStage.connected =>
      'Core confirmó el estado y los permisos de este dispositivo.',
    PairingStage.restricted => 'Core autenticó el dispositivo. Pide al propietario los permisos que faltan.',
    PairingStage.unavailable =>
      'Revisa la red local y comprueba que Core tenga la LAN activa.',
    PairingStage.identityError => 'Verifica el reloj y la huella en la consola de Core antes de reintentar.',
    PairingStage.review => 'Core rechazó la autenticación. Consulta al propietario antes de confirmar una baja.',
    PairingStage.locked =>
      'Desbloquea el teléfono y vuelve a verificar la credencial.',
    PairingStage.linked =>
      'Hay una credencial guardada. Falta comprobar la conexión.',
    PairingStage.provisional =>
      'Reintenta la activación con la misma credencial.',
    PairingStage.confirm =>
      'Compara los datos con la consola de Core por un canal independiente.',
    PairingStage.approval =>
      'Compara el código con el propietario en la workstation.',
    PairingStage.connecting =>
      'Verificando el acceso y los permisos en la red local.',
    _ => 'Gestionando la vinculación de este teléfono.',
  };

  IconData get icon => switch (this) {
    PairingStage.connected => Icons.verified_outlined,
    PairingStage.restricted || PairingStage.review => Icons.lock_outline,
    PairingStage.expired ||
    PairingStage.identityError ||
    PairingStage.locked => Icons.warning_amber_rounded,
    PairingStage.unavailable => Icons.wifi_off,
    PairingStage.idle || PairingStage.unsupported => Icons.link_off,
    PairingStage.scanning => Icons.qr_code_scanner,
    _ => Icons.desktop_windows_outlined,
  };

  Color color(ColorScheme scheme) => switch (this) {
    PairingStage.expired ||
    PairingStage.identityError ||
    PairingStage.locked ||
    PairingStage.unavailable => scheme.error,
    PairingStage.idle || PairingStage.unsupported => scheme.onSurfaceVariant,
    _ => scheme.primary,
  };
}
