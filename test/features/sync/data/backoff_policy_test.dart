import 'package:contacts_manager/core/errors/exceptions.dart';
import 'package:contacts_manager/features/sync/data/backoff_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExponentialBackoffPolicy', () {
    const policy = ExponentialBackoffPolicy(
      initialDelay: Duration(seconds: 2),
      maxDelay: Duration(seconds: 30),
      maxRetries: 5,
    );

    test(
      'computes exponential delays (2s, 4s, 8s, 16s) capped at maxDelay',
      () {
        expect(policy.delayForAttempt(1), const Duration(seconds: 2));
        expect(policy.delayForAttempt(2), const Duration(seconds: 4));
        expect(policy.delayForAttempt(3), const Duration(seconds: 8));
        expect(policy.delayForAttempt(4), const Duration(seconds: 16));
        expect(policy.delayForAttempt(5), const Duration(seconds: 30));
        expect(policy.delayForAttempt(10), const Duration(seconds: 30));
      },
    );

    test('distinguishes permanent errors from transient retryable errors', () {
      expect(
        policy.isPermanentError(const ValidationException('Invalid email')),
        isTrue,
      );
      expect(
        policy.isPermanentError(const FormatException('Bad JSON')),
        isTrue,
      );
      expect(
        policy.isPermanentError(
          const ServerException('Bad request', statusCode: 400),
        ),
        isTrue,
      );
      expect(
        policy.isPermanentError(
          const ServerException('Unprocessable', statusCode: 422),
        ),
        isTrue,
      );

      // Transient errors
      expect(policy.isPermanentError(const NetworkException()), isFalse);
      expect(policy.isPermanentError(const RequestTimeoutException()), isFalse);
      expect(
        policy.isPermanentError(
          const ServerException('Timeout', statusCode: 408),
        ),
        isFalse,
      );
      expect(
        policy.isPermanentError(
          const ServerException('Rate limit', statusCode: 429),
        ),
        isFalse,
      );
      expect(
        policy.isPermanentError(
          const ServerException('Internal', statusCode: 500),
        ),
        isFalse,
      );
    });

    test('enforces maxRetries and blocks retries for permanent errors', () {
      expect(policy.canRetry(1, const NetworkException()), isTrue);
      expect(policy.canRetry(5, const NetworkException()), isTrue);
      expect(policy.canRetry(6, const NetworkException()), isFalse);
      expect(policy.canRetry(1, const ValidationException('Invalid')), isFalse);
    });
  });
}
