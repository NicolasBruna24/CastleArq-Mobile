import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/message.dart';
import 'package:castlearq_mobile/src/features/chat/infrastructure/mock_inference_provider.dart';
import 'package:flutter_test/flutter_test.dart';

Message _assistant(int id) {
  return Message(
    id: id,
    role: MessageRole.assistant,
    text: 'previo',
    sentAt: DateTime(2026, 12, 22),
    status: MessageStatus.accepted,
  );
}

void main() {
  test('isSimulated is true and the provider is a demonstration provider', () {
    expect(MockInferenceProvider().isSimulated, isTrue);
  });

  test('first reply is deterministic and in Spanish', () async {
    final provider = MockInferenceProvider(delay: Duration.zero);
    final reply = await provider.generateReply(prompt: 'Hola', history: []);
    expect(
      reply,
      'Respuesta simulada: este es un texto de demostración local, no es '
      'una respuesta de un modelo.',
    );
  });

  test('prompt does not change the reply for the same history', () async {
    final provider = MockInferenceProvider(delay: Duration.zero);
    final first = await provider.generateReply(prompt: 'Hola', history: []);
    final second = await provider.generateReply(
      prompt: 'Otra cosa',
      history: [],
    );
    expect(first, second);
  });

  test('reply rotates according to the assistant history', () async {
    final provider = MockInferenceProvider(delay: Duration.zero);
    expect(
      await provider.generateReply(prompt: 'x', history: []),
      startsWith('Respuesta simulada: este es un texto'),
    );
    expect(
      await provider.generateReply(prompt: 'x', history: [_assistant(1)]),
      startsWith('Respuesta simulada: el modo demostración'),
    );
    expect(
      await provider.generateReply(
        prompt: 'x',
        history: [_assistant(1), _assistant(2)],
      ),
      startsWith('Respuesta simulada: escribe otro mensaje'),
    );
    expect(
      await provider.generateReply(
        prompt: 'x',
        history: [_assistant(1), _assistant(2), _assistant(3)],
      ),
      startsWith('Respuesta simulada: este es un texto'),
    );
  });

  test('failuresBeforeSuccess throws first, then succeeds', () async {
    final provider = MockInferenceProvider(
      delay: Duration.zero,
      failuresBeforeSuccess: 2,
    );
    await expectLater(
      provider.generateReply(prompt: 'x', history: []),
      throwsA(isA<InferenceException>()),
    );
    await expectLater(
      provider.generateReply(prompt: 'x', history: []),
      throwsA(isA<InferenceException>()),
    );
    expect(
      await provider.generateReply(prompt: 'x', history: []),
      startsWith('Respuesta simulada:'),
    );
  });

  test('default constructor fails never', () async {
    final provider = MockInferenceProvider(delay: Duration.zero);
    expect(
      await provider.generateReply(prompt: 'x', history: []),
      startsWith('Respuesta simulada:'),
    );
  });
}
