import '../../../core/constants/app_constants.dart';
import '../../../core/errors/exceptions.dart';

/// Configurable exponential backoff policy for retrying transient sync errors.
class ExponentialBackoffPolicy {
  const ExponentialBackoffPolicy({
    this.initialDelay = AppConstants.initialRetryDelay,
    this.maxDelay = AppConstants.maxRetryDelay,
    this.maxRetries = AppConstants.maxSyncRetries,
  });

  final Duration initialDelay;
  final Duration maxDelay;
  final int maxRetries;

  /// Calculates the backoff delay for a 1-indexed [attempt] count:
  /// attempt 1 -> 2s, attempt 2 -> 4s, attempt 3 -> 8s, ..., capped at [maxDelay].
  Duration delayForAttempt(int attempt) {
    if (attempt <= 1) return _clamp(initialDelay);
    final shift = (attempt - 1).clamp(0, 20);
    final multiplier = 1 << shift;
    final computedMs = initialDelay.inMilliseconds * multiplier;
    return _clamp(Duration(milliseconds: computedMs));
  }

  Duration _clamp(Duration duration) {
    if (duration > maxDelay) return maxDelay;
    if (duration < Duration.zero) return Duration.zero;
    return duration;
  }

  /// Distinguishes permanent client/validation errors from retryable network/server errors.
  bool isPermanentError(Object error) {
    if (error is ValidationException || error is FormatException) {
      return true;
    }
    if (error is ServerException) {
      final code = error.statusCode;
      if (code != null && code >= 400 && code < 500) {
        // 408 Request Timeout and 429 Too Many Requests are transient.
        return code != 408 && code != 429;
      }
    }
    return false;
  }

  /// Returns `true` if another retry attempt is allowed for the given [nextRetryCount].
  bool canRetry(int nextRetryCount, Object error) {
    if (isPermanentError(error)) return false;
    return nextRetryCount <= maxRetries;
  }
}
