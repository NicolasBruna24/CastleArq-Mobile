enum MessageRole { user, assistant }

enum MessageStatus { accepted, failed }

/// Inmutable. El [id] lo asigna exclusivamente [ChatController].
class Message {
  const Message({
    required this.id,
    required this.role,
    required this.text,
    required this.sentAt,
    required this.status,
  });

  final int id;
  final MessageRole role;
  final String text;
  final DateTime sentAt;
  final MessageStatus status;

  Message copyWith({MessageStatus? status}) {
    return Message(
      id: id,
      role: role,
      text: text,
      sentAt: sentAt,
      status: status ?? this.status,
    );
  }
}
