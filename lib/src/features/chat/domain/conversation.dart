import 'package:castlearq_mobile/src/features/chat/domain/message.dart';

/// Instantánea inmutable de la conversación, solo en memoria.
/// El controlador la sustituye por una nueva en cada mutación.
class Conversation {
  // ignore: prefer_initializing_formals
  const Conversation({required List<Message> messages}) : _messages = messages;

  final List<Message> _messages;

  static const Conversation empty = Conversation._empty();

  const Conversation._empty() : _messages = const [];

  List<Message> get messages => List.unmodifiable(_messages);

  bool get isEmpty => _messages.isEmpty;

  Conversation copyWithAdded(Message message) {
    return Conversation(messages: [..._messages, message]);
  }

  Conversation copyWithStatus(int id, MessageStatus status) {
    return Conversation(
      messages: [
        for (final message in _messages)
          if (message.id == id) message.copyWith(status: status) else message,
      ],
    );
  }
}
