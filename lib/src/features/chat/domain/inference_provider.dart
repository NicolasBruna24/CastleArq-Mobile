import 'package:castlearq_mobile/src/features/chat/domain/message.dart';

/// Fallo esperado de un proveedor de inferencia. El controlador lo
/// traduce a un mensaje de error genérico para la presentación.
class InferenceException implements Exception {
  const InferenceException(this.message);

  final String message;

  @override
  String toString() => 'InferenceException: $message';
}

/// Contrato de alto nivel de inferencia. Solo texto, sin streaming,
/// sin cancelación y sin parámetros de modelo.
abstract class InferenceProvider {
  /// Verdadero solo para proveedores simulados.
  bool get isSimulated;

  Future<String> generateReply({
    required String prompt,
    required List<Message> history,
  });
}
