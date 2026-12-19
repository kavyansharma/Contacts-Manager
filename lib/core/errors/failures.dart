import 'exceptions.dart';

/// Domain-level failure hierarchy returned or surfaced to the presentation layer.
sealed class Failure {
  const Failure(this.message);

  final String message;

  @override
  String toString() => '$runtimeType(message: $message)';
}

final class NetworkFailure extends Failure {
  const NetworkFailure([
    super.message = 'You appear to be offline. Showing saved contacts.',
  ]);
}

final class ServerFailure extends Failure {
  const ServerFailure(super.message, {this.statusCode});

  final int? statusCode;
}

final class CacheFailure extends Failure {
  const CacheFailure(super.message);
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

final class UnexpectedFailure extends Failure {
  const UnexpectedFailure([
    super.message = 'An unexpected error occurred. Please try again.',
  ]);
}

/// Maps data-layer exceptions to domain-level [Failure] instances.
Failure failureFromException(Object error) {
  return switch (error) {
    NetworkException(:final message) => NetworkFailure(message),
    RequestTimeoutException(:final message) => NetworkFailure(message),
    ServerException(:final message, :final statusCode) => ServerFailure(
      message,
      statusCode: statusCode,
    ),
    NotFoundException(:final message) => ServerFailure(
      message,
      statusCode: 404,
    ),
    CacheException(:final message) => CacheFailure(message),
    ValidationException(:final message) => ValidationFailure(message),
    Failure() => error,
    _ => UnexpectedFailure(error.toString()),
  };
}
