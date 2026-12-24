import 'package:castlearq_mobile/src/features/chat/domain/conversation.dart';
import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/message.dart';
import 'package:flutter/foundation.dart';

/// Estado de la conversación y envíos. De un solo vuelo: un envío
/// activo a la vez. Poseído y liberado por [ChatScreen].
class ChatController extends ChangeNotifier {
  ChatController({required this._provider});

  static const String genericErrorMessage =
      'No se pudo obtener una respuesta. Inténtalo de nuevo.';

  final InferenceProvider _provider;

  Conversation _conversation = Conversation.empty;
  bool _isSending = false;
  String? _errorMessage;
  int _nextId = 1;
  bool _disposed = false;

  Conversation get conversation => _conversation;

  bool get isSending => _isSending;

  String? get errorMessage => _errorMessage;

  bool get isDemonstrationMode => _provider.isSimulated;

  Future<void> send(String rawText) async {
    final text = rawText.trim();
    if (_disposed || _isSending || text.isEmpty) {
      return;
    }
    final message = Message(
      id: _nextId++,
      role: MessageRole.user,
      text: text,
      sentAt: DateTime.now(),
      status: MessageStatus.accepted,
    );
    final history = _conversation.messages;
    _conversation = _conversation.copyWithAdded(message);
    _isSending = true;
    _errorMessage = null;
    notifyListeners();

    String reply;
    try {
      reply = await _provider.generateReply(prompt: text, history: history);
    } on Exception {
      if (_disposed) {
        return;
      }
      _conversation = _conversation.copyWithStatus(
        message.id,
        MessageStatus.failed,
      );
      _isSending = false;
      _errorMessage = genericErrorMessage;
      notifyListeners();
      return;
    }

    if (_disposed) {
      return;
    }
    _conversation = _conversation.copyWithAdded(
      Message(
        id: _nextId++,
        role: MessageRole.assistant,
        text: reply,
        sentAt: DateTime.now(),
        status: MessageStatus.accepted,
      ),
    );
    _isSending = false;
    notifyListeners();
  }

  Future<void> retry() async {
    if (_disposed || _isSending || _errorMessage == null) {
      return;
    }
    final messages = _conversation.messages;
    final failedIndex = messages.length - 1;
    if (failedIndex < 0 ||
        messages[failedIndex].role != MessageRole.user ||
        messages[failedIndex].status != MessageStatus.failed) {
      return;
    }
    final failed = messages[failedIndex];
    final history = messages.sublist(0, failedIndex);
    _isSending = true;
    _errorMessage = null;
    notifyListeners();

    String reply;
    try {
      reply = await _provider.generateReply(
        prompt: failed.text,
        history: history,
      );
    } on Exception {
      if (_disposed) {
        return;
      }
      _isSending = false;
      _errorMessage = genericErrorMessage;
      notifyListeners();
      return;
    }

    if (_disposed) {
      return;
    }
    _conversation = _conversation.copyWithStatus(
      failed.id,
      MessageStatus.accepted,
    );
    _conversation = _conversation.copyWithAdded(
      Message(
        id: _nextId++,
        role: MessageRole.assistant,
        text: reply,
        sentAt: DateTime.now(),
        status: MessageStatus.accepted,
      ),
    );
    _isSending = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
