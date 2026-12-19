/// Base exception for data-layer and infrastructure errors.
sealed class AppException implements Exception {
  const AppException(this.message, {this.statusCode, this.cause});

  final String message;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType(message: $message, statusCode: $statusCode)';
}

/// Thrown when there is no network connection or a socket/connection error occurs.
final class NetworkException extends AppException {
  const NetworkException([
    super.message = 'No internet connection available.',
    Object? cause,
  ]) : super(cause: cause);
}

/// Thrown when a network request times out.
final class RequestTimeoutException extends AppException {
  const RequestTimeoutException([
    super.message = 'The request timed out. Please try again.',
    Object? cause,
  ]) : super(cause: cause);
}

/// Thrown when the remote server responds with a non-success HTTP status code.
final class ServerException extends AppException {
  const ServerException(super.message, {super.statusCode, super.cause});
}

/// Thrown when a requested resource cannot be found.
final class NotFoundException extends AppException {
  const NotFoundException([
    super.message = 'The requested contact could not be found.',
  ]) : super(statusCode: 404);
}

/// Thrown when local SQLite database read/write operations fail.
final class CacheException extends AppException {
  const CacheException(super.message, {super.cause});
}

/// Thrown when input data fails validation rules.
final class ValidationException extends AppException {
  const ValidationException(super.message);
}
