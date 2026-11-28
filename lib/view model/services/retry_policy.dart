/// Strategy that decides how long to wait before the next sync round when
/// tasks are still pending.
///
/// The HomeController only asks for the wait; a new rule (fixed interval,
/// jitter, a different ceiling) is a new RetryPolicy passed to the
/// controller, without changing the controller.
abstract interface class RetryPolicy {
  /// The wait before the next round. [attempt] counts the rounds in a row
  /// that left tasks pending, starting at 0.
  Duration nextDelay(int attempt);
}

/// Waits [firstDelay] after the first failed round and doubles the wait
/// after each one, never going above [maxDelay].
class ExponentialBackoffRetryPolicy implements RetryPolicy {
  const ExponentialBackoffRetryPolicy({
    this.firstDelay = const Duration(seconds: 5),
    this.maxDelay = const Duration(minutes: 5),
  });

  final Duration firstDelay;
  final Duration maxDelay;

  @override
  Duration nextDelay(int attempt) {
    // Past 2^20 the wait is above any sane ceiling; the clamp avoids overflow.
    final wait = firstDelay * (1 << attempt.clamp(0, 20));
    return wait > maxDelay ? maxDelay : wait;
  }
}

/// Adapts a plain function to a RetryPolicy, for callers that already
/// describe the rule as `(attempt) => Duration`.
class FunctionRetryPolicy implements RetryPolicy {
  const FunctionRetryPolicy(this._nextDelay);

  final Duration Function(int attempt) _nextDelay;

  @override
  Duration nextDelay(int attempt) => _nextDelay(attempt);
}
