import 'dart:async';
import 'dart:math';

import 'package:castlearq_mobile/src/features/chat/domain/remote_inference.dart';
import 'package:castlearq_mobile/src/features/chat/domain/conversation.dart';
import 'package:castlearq_mobile/src/features/chat/domain/inference_provider.dart';
import 'package:castlearq_mobile/src/features/chat/domain/message.dart';
import 'package:flutter/foundation.dart';

/// Estado de la conversación y envíos. De un solo vuelo: un envío
/// activo a la vez. Poseído y liberado por [ChatScreen].
class ChatController extends ChangeNotifier {
  ChatController({required this._provider, this.remote}) {
    _subscription = remote?.events.listen(_receive);
  }

  final SessionInferenceProvider? remote;
  StreamSubscription<RemoteEvent>? _subscription;
  Conversation _confirmed = Conversation.empty;
  bool _real = false;
  bool get real => _real;
  PublishedModel? _model;
  PublishedModel? get model => _model;
  int _tokens = 32;
  int get tokens => _tokens;
  int get maxTokens => remote?.limits?.maxTokens ?? 0;
  int _generation = 0;
  int get generation => _generation;
  Message? _pending;
  Message? get pending => _pending;
  RemoteProblem? _problem;
  RemoteProblem? get problem => _problem;
  Duration? _retryAfter;
  Duration? get retryAfter => _retryAfter;
  final _draft = StringBuffer();
  String get draft => _draft.toString();
  final draftRevision = ValueNotifier(0);
  bool get canSend =>
      !_isSending && (!_real || remote?.stage == RemoteStage.ready);
  final _elapsed = Stopwatch();
  final _cancellation = Stopwatch();

  void _measure(String milestone, [Stopwatch? clock]) {
    if (kDebugMode) {
      debugPrint(
        'CastleArq chat $milestone ${(clock ?? _elapsed).elapsedMilliseconds} ms',
      );
    }
  }

  void setTokens(int value) {
    if (!canSend || value < 1 || value > maxTokens) return;
    _tokens = value;
    notifyListeners();
  }

  Future<void> selectMode(bool real) async {
    if (_disposed || _isSending || remote == null || real == _real) return;
    if (!real &&
        (remote!.limits != null || remote!.stage == RemoteStage.preparing)) {
      return;
    }
    _real = real;
    notifyListeners();
    if (real) await discover();
  }

  Future<void> discover() async {
    if (!_real || _isSending) return;
    _problem = null;
    _retryAfter = null;
    await remote!.discover();
  }

  Future<void> open(PublishedModel model) async {
    if (!_real ||
        _isSending ||
        remote!.limits != null ||
        !remote!.models.contains(model)) {
      return;
    }
    _problem = null;
    _model = model;
    _elapsed
      ..reset()
      ..start();
    await remote!.open(model);
    if (_disposed || remote!.stage != RemoteStage.ready) return;
    _measure('ready');
    _generation++;
    _confirmed = Conversation.empty;
    _tokens = min(32, maxTokens);
    notifyListeners();
  }

  void _receive(RemoteEvent event) {
    if (_disposed || !_real) return;
    switch (event) {
      case ProvisionalDelta():
        if (_pending == null ||
            !{
              RemoteStage.waiting,
              RemoteStage.generating,
            }.contains(remote!.stage)) {
          return;
        }
        if (_draft.isEmpty) _measure('first-delta');
        _draft.write(event.text);
        draftRevision.value++;
        return;
      case RemoteStateChanged():
        if (event.stage == RemoteStage.cancelling) {
          _measure('cancel-pending', _cancellation);
        }
        if (!{
          RemoteStage.waiting,
          RemoteStage.generating,
        }.contains(event.stage)) {
          _draft.clear();
        }
      case RemoteFailure():
        _problem = event.problem;
        _retryAfter = event.retryAfter;
        _draft.clear();
      case SessionLost():
        _draft.clear();
        _problem = event.reason;
      case CancellationConfirmed():
        _measure('cancel-confirmed', _cancellation);
        _problem = null;
        _draft.clear();
      case TurnStarted() || TurnConfirmed():
        return;
    }
    notifyListeners();
  }

  Future<void> stop() async {
    _cancellation
      ..reset()
      ..start();
    await remote!.cancel();
  }

  Future<void> _sendRemote(Message prompt) async {
    _pending = prompt;
    _problem = null;
    _isSending = true;
    _elapsed
      ..reset()
      ..start();
    notifyListeners();
    try {
      // El proveedor solo completa con éxito después del terminal y del fin HTTP.
      final text = await remote!.send(prompt.text, maxTokens: _tokens);
      if (_disposed) return;
      _measure('confirmed');
      _confirmed = _confirmed
          .copyWithAdded(prompt)
          .copyWithAdded(
            Message(
              id: _nextId++,
              role: MessageRole.assistant,
              text: text,
              sentAt: DateTime.now(),
              status: MessageStatus.accepted,
            ),
          );
    } on InferenceException {
      // Los eventos tipados indican la causa. Nunca ofrecer el reintento de demo.
    } finally {
      if (!_disposed) {
        _pending = null;
        _isSending = false;
        _draft.clear();
        notifyListeners();
      }
    }
  }

  static const String genericErrorMessage =
      'No se pudo obtener una respuesta. Inténtalo de nuevo.';

  final InferenceProvider _provider;

  Conversation _conversation = Conversation.empty;
  bool _isSending = false;
  String? _errorMessage;
  int _nextId = 1;
  bool _disposed = false;

  Conversation get conversation => _real ? _confirmed : _conversation;

  bool get isSending => _isSending;

  String? get errorMessage => _real ? null : _errorMessage;

  bool get isDemonstrationMode => !_real && _provider.isSimulated;

  Future<void> send(String rawText) async {
    final text = rawText.trim();
    if (_disposed || !canSend || text.isEmpty) {
      return;
    }
    final message = Message(
      id: _nextId++,
      role: MessageRole.user,
      text: text,
      sentAt: DateTime.now(),
      status: MessageStatus.accepted,
    );
    if (_real) return _sendRemote(message);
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
    if (_disposed || _real || _isSending || _errorMessage == null) {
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
    unawaited(_subscription?.cancel());
    draftRevision.dispose();
    super.dispose();
  }
}
