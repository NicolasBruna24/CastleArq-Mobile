import 'inference_provider.dart';

typedef ModelLimits = ({
  int contextTokens,
  int maxMessageBytes,
  int maxTokens,
  int maxTurns,
  int operationSeconds,
});

/// La instancia representa una oferta de un acceso concreto. El nombre solo se muestra.
final class PublishedModel {
  const PublishedModel(this.name, this.limits);
  final String name;
  final ModelLimits limits;
}

enum RemoteStage {
  idle,
  discovering,
  available,
  empty,
  incompatible,
  unauthorized,
  disabled,
  insufficientPermissions,
  unauthorizedOrUnpublished,
  unavailable,
  preparing,
  ready,
  waiting,
  generating,
  requestingCancel,
  cancelling,
  reconciling,
  interrupted,
  closing,
  closed,
  cancelled,
  lost,
  expired,
  openingUnconfirmed,
  closeUnconfirmed,
  cleanupUnconfirmed,
}

enum RemoteProblem {
  network,
  identity,
  protocol,
  authorization,
  admissionDenied,
  unavailable,
  busy,
  rateLimited,
  budget,
  expired,
  invalidInput,
  staleOffer,
  execution,
  cleanup,
  timeout,
  cancelUnconfirmed,
  missingReply,
  inconsistent,
  accessReplaced,
}

sealed class RemoteEvent {
  const RemoteEvent();
}

final class RemoteStateChanged extends RemoteEvent {
  const RemoteStateChanged(this.stage);
  final RemoteStage stage;
}

final class TurnStarted extends RemoteEvent {
  const TurnStarted(this.operationId);
  final String operationId;
}

final class ProvisionalDelta extends RemoteEvent {
  const ProvisionalDelta(this.operationId, this.text);
  final String operationId;
  final String text;
}

/// Único evento que permite incorporar la pareja al historial.
final class TurnConfirmed extends RemoteEvent {
  const TurnConfirmed(this.operationId, this.text, this.turnCount, this.tokens);
  final String operationId;
  final String text;
  final int turnCount;
  final int tokens;
}

final class RemoteFailure extends RemoteEvent {
  const RemoteFailure(this.problem, {this.retryAfter});
  final RemoteProblem problem;
  final Duration? retryAfter;
}

final class CancellationConfirmed extends RemoteEvent {
  const CancellationConfirmed(this.operationId);
  final String operationId;
}

final class SessionLost extends RemoteEvent {
  const SessionLost(this.reason);
  final RemoteProblem reason;
}

abstract interface class SessionInferenceProvider implements InferenceProvider {
  RemoteStage get stage;
  int get turnCount;
  ModelLimits? get limits;
  DateTime? get expiresAt;
  Stream<RemoteEvent> get events;
  List<PublishedModel> get models;
  Future<void> discover();
  Future<void> open(PublishedModel model);
  Future<String> send(String prompt, {int? maxTokens});
  Future<void> cancel();
  Future<void> reconcile();
  Future<void> close();
}
