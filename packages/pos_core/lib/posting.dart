/// A durable logical request ID is created before submission and reused after restart.
abstract interface class PostingCommand {
  String get requestId;
  String get canonicalPayload;
  String get actorId;
  String get effectiveAt;
}

abstract interface class PostingService {
  /// Owns the transaction: authority/live balances, all effects, audit, number,
  /// consumed approval and request result commit together, before any device I/O.
  Future<String> post(PostingCommand command);
  Future<String?> recover(String requestId);
}

abstract interface class ApprovalVerifier {
  /// Must verify action, actor, object version, effect, expiry and consume once
  /// inside the caller's posting transaction. No PIN retained in request data.
  Future<void> consume({
    required String token,
    required String actorId,
    required String action,
    required String objectId,
    required int version,
    required String canonicalEffect,
  });
}

enum WriteBoundary {
  request,
  document,
  stock,
  ledger,
  money,
  audit,
  beforeCommit,
  afterCommit,
}

typedef FaultInjector = void Function(WriteBoundary boundary);
