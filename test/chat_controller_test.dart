import 'dart:async';

import 'package:castlearq_mobile/src/features/chat/application/chat_controller.dart';
import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/message.dart';
import 'package:castlearq_mobile/src/features/chat/infrastructure/mock_inference_provider.dart';
import 'package:flutter_test/flutter_test.dart';

class _ControllableProvider implements InferenceProvider {
  _ControllableProvider({this.isSimulatedValue = true});

  final bool isSimulatedValue;
  bool shouldFail = false;
  Completer<String>? gate;
  int callCount = 0;
  String? lastPrompt;
  List<Message> lastHistory = const [];

  @override
  bool get isSimulated => isSimulatedValue;

  @override
  Future<String> generateReply({
    required String prompt,
    required List<Message> history,
  }) async {
    callCount++;
    lastPrompt = prompt;
    lastHistory = history;
    if (gate != null) {
      return gate!.future;
    }
    if (shouldFail) {
      throw const InferenceException('Fallo falso.');
    }
    return 'Respuesta simulada: falso.';
  }
}

void main() {
  test('initial state: empty conversation, idle, no error, demonstration', () {
    final controller = ChatController(
      provider: MockInferenceProvider(delay: Duration.zero),
    );
    addTearDown(controller.dispose);

    expect(controller.conversation.isEmpty, isTrue);
    expect(controller.conversation.messages, isEmpty);
    expect(controller.isSending, isFalse);
    expect(controller.errorMessage, isNull);
    expect(controller.isDemonstrationMode, isTrue);
  });

  test('isDemonstrationMode mirrors the injected provider', () {
    final controller = ChatController(
      provider: _ControllableProvider(isSimulatedValue: false),
    );
    addTearDown(controller.dispose);
    expect(controller.isDemonstrationMode, isFalse);
  });

  test('empty and whitespace-only messages are no-ops', () async {
    final provider = _ControllableProvider();
    final controller = ChatController(provider: provider);
    addTearDown(controller.dispose);
    var notifications = 0;
    controller.addListener(() => notifications++);

    await controller.send('');
    await controller.send('   \n\t  ');

    expect(provider.callCount, 0);
    expect(controller.conversation.isEmpty, isTrue);
    expect(controller.isSending, isFalse);
    expect(notifications, 0);
  });

  test(
    'valid send trims, orders messages and assigns sequential ids',
    () async {
      final provider = _ControllableProvider();
      final controller = ChatController(provider: provider);
      addTearDown(controller.dispose);

      await controller.send('  Hola  ');

      final messages = controller.conversation.messages;
      expect(messages, hasLength(2));
      expect(messages[0].id, 1);
      expect(messages[0].role, MessageRole.user);
      expect(messages[0].text, 'Hola');
      expect(messages[0].status, MessageStatus.accepted);
      expect(messages[1].id, 2);
      expect(messages[1].role, MessageRole.assistant);
      expect(messages[1].text, 'Respuesta simulada: falso.');
      expect(provider.lastPrompt, 'Hola');
      expect(provider.lastHistory, isEmpty);
      expect(controller.isSending, isFalse);
      expect(controller.errorMessage, isNull);
    },
  );

  test('second send receives the previous conversation as history', () async {
    final provider = _ControllableProvider();
    final controller = ChatController(provider: provider);
    addTearDown(controller.dispose);

    await controller.send('Uno');
    await controller.send('Dos');

    expect(provider.lastHistory, hasLength(2));
    expect(controller.conversation.messages, hasLength(4));
    expect(controller.conversation.messages.map((m) => m.id), [1, 2, 3, 4]);
  });

  test('isSending is true while the provider is pending', () async {
    final provider = _ControllableProvider()..gate = Completer<String>();
    final controller = ChatController(provider: provider);
    addTearDown(controller.dispose);

    final pending = controller.send('Hola');
    expect(controller.isSending, isTrue);
    expect(controller.conversation.messages, hasLength(1));

    provider.gate!.complete('Respuesta simulada: falso.');
    await pending;
    expect(controller.isSending, isFalse);
    expect(controller.conversation.messages, hasLength(2));
  });

  test('concurrent sends are prevented', () async {
    final provider = _ControllableProvider()..gate = Completer<String>();
    final controller = ChatController(provider: provider);
    addTearDown(controller.dispose);

    final first = controller.send('Primero');
    await controller.send('Segundo');

    expect(provider.callCount, 1);
    expect(controller.conversation.messages, hasLength(1));
    expect(controller.conversation.messages.single.text, 'Primero');

    provider.gate!.complete('Respuesta simulada: falso.');
    await first;
    expect(controller.conversation.messages, hasLength(2));
  });

  test(
    'provider failure marks the message failed and sets a generic error',
    () async {
      final provider = _ControllableProvider()..shouldFail = true;
      final controller = ChatController(provider: provider);
      addTearDown(controller.dispose);

      await controller.send('Hola');

      expect(controller.isSending, isFalse);
      expect(controller.errorMessage, ChatController.genericErrorMessage);
      expect(controller.conversation.messages, hasLength(1));
      expect(
        controller.conversation.messages.single.status,
        MessageStatus.failed,
      );
    },
  );

  test('retry reuses the failed message and recovers', () async {
    final provider = _ControllableProvider()..shouldFail = true;
    final controller = ChatController(provider: provider);
    addTearDown(controller.dispose);

    await controller.send('Hola');
    provider.shouldFail = false;
    await controller.retry();

    expect(controller.errorMessage, isNull);
    expect(controller.conversation.messages, hasLength(2));
    expect(controller.conversation.messages[0].id, 1);
    expect(controller.conversation.messages[0].status, MessageStatus.accepted);
    expect(controller.conversation.messages[1].role, MessageRole.assistant);
  });

  test(
    'retry with failuresBeforeSuccess succeeds on the second attempt',
    () async {
      final controller = ChatController(
        provider: MockInferenceProvider(
          delay: Duration.zero,
          failuresBeforeSuccess: 1,
        ),
      );
      addTearDown(controller.dispose);

      await controller.send('Hola');
      expect(
        controller.conversation.messages.single.status,
        MessageStatus.failed,
      );
      await controller.retry();

      expect(controller.conversation.messages, hasLength(2));
      expect(controller.conversation.messages[0].id, 1);
    },
  );

  test('retry is a no-op without a previous error', () async {
    final provider = _ControllableProvider();
    final controller = ChatController(provider: provider);
    addTearDown(controller.dispose);

    await controller.retry();
    expect(provider.callCount, 0);
    expect(controller.conversation.isEmpty, isTrue);
  });

  test('a late reply after dispose is discarded without notifying', () async {
    final provider = _ControllableProvider()..gate = Completer<String>();
    final controller = ChatController(provider: provider);

    final pending = controller.send('Hola');
    expect(controller.conversation.messages, hasLength(1));
    controller.dispose();
    provider.gate!.complete('Respuesta simulada: falso.');
    await pending; // must not throw

    expect(controller.conversation.messages, hasLength(1));
  });

  test('dispose does not throw', () {
    final controller = ChatController(provider: _ControllableProvider());
    expect(() => controller.dispose(), returnsNormally);
  });

  test('conversation snapshots are immutable and independent', () async {
    final controller = ChatController(provider: _ControllableProvider());
    addTearDown(controller.dispose);
    final snapshot = controller.conversation;

    await controller.send('Hola');

    expect(snapshot.isEmpty, isTrue);
    expect(controller.conversation.messages, hasLength(2));
    expect(
      () => controller.conversation.messages.add(
        Message(
          id: 99,
          role: MessageRole.user,
          text: 'x',
          sentAt: DateTime.now(),
          status: MessageStatus.accepted,
        ),
      ),
      throwsUnsupportedError,
    );
  });
}
