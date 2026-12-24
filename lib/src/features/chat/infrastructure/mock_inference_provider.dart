import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/message.dart';

/// Proveedor simulado de demostración. Sin red, sin modelos y sin
/// inspección del contenido del prompt: las respuestas son textos
/// fijos en español elegidos por rotación según el historial.
class MockInferenceProvider implements InferenceProvider {
  MockInferenceProvider({
    this.delay = const Duration(milliseconds: 500),
    this.failuresBeforeSuccess = 0,
  });

  static const List<String> _responses = [
    'Respuesta simulada: este es un texto de demostración local, no es '
        'una respuesta de un modelo.',
    'Respuesta simulada: el modo demostración no ejecuta ningún modelo '
        'ni envía datos a ningún dispositivo.',
    'Respuesta simulada: escribe otro mensaje para ver otra respuesta '
        'de demostración.',
  ];

  final Duration delay;
  final int failuresBeforeSuccess;

  int _callCount = 0;

  @override
  bool get isSimulated => true;

  @override
  Future<String> generateReply({
    required String prompt,
    required List<Message> history,
  }) async {
    _callCount++;
    await Future<void>.delayed(delay);
    if (_callCount <= failuresBeforeSuccess) {
      throw const InferenceException('Fallo simulado de demostración.');
    }
    final assistantCount = history
        .where((message) => message.role == MessageRole.assistant)
        .length;
    return _responses[assistantCount % _responses.length];
  }
}
