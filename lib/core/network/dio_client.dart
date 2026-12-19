import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_constants.dart';
import '../errors/exceptions.dart';

/// Creates a pre-configured [Dio] instance for DummyJSON API communication.
Dio createDioClient({String baseUrl = AppConstants.apiBaseUrl}) {
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: AppConstants.connectTimeout,
      receiveTimeout: AppConstants.receiveTimeout,
      sendTimeout: AppConstants.connectTimeout,
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      responseType: ResponseType.json,
    ),
  );
}

/// Maps a [DioException] to the application's typed [AppException] hierarchy.
AppException mapDioException(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return RequestTimeoutException(
        'The request timed out. Please check your connection and try again.',
        error,
      );

    case DioExceptionType.connectionError:
      return NetworkException(
        'Unable to connect to the server. Please check your internet connection.',
        error,
      );

    case DioExceptionType.badResponse:
      final statusCode = error.response?.statusCode;
      final serverMessage = _extractErrorMessage(error.response?.data);
      if (statusCode == 404) {
        return NotFoundException(
          serverMessage ?? 'The requested contact could not be found.',
        );
      }
      return ServerException(
        serverMessage ?? 'Server error (${statusCode ?? 'unknown'}).',
        statusCode: statusCode,
        cause: error,
      );

    case DioExceptionType.cancel:
      return NetworkException('The request was cancelled.', error);

    case DioExceptionType.badCertificate:
      return ServerException(
        'Secure connection could not be verified.',
        cause: error,
      );

    case DioExceptionType.unknown:
      return NetworkException(
        'A network error occurred. Please try again.',
        error,
      );
  }
}

String? _extractErrorMessage(Object? data) {
  if (data is Map<String, dynamic>) {
    final message = data['message'];
    if (message is String && message.trim().isNotEmpty) {
      return message.trim();
    }
  }
  return null;
}

/// Riverpod provider exposing the shared [Dio] HTTP client.
final dioProvider = Provider<Dio>((ref) {
  return createDioClient();
});
