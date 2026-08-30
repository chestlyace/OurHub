/// Exceptions raised by the [ApiClient] when talking to the backend.
///
/// These are transport-level concerns. Domain-level failures are modelled
/// separately in `core/error/failures.dart`.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.body});

  final String message;
  final int? statusCode;
  final dynamic body;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class NetworkException extends ApiException {
  const NetworkException([super.message = 'Network error']) : super();
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException([super.message = 'Unauthorized'])
      : super(statusCode: 401);
}

class NotFoundException extends ApiException {
  const NotFoundException([super.message = 'Not found']) : super(statusCode: 404);
}

class ServerException extends ApiException {
  const ServerException([super.message = 'Server error']) : super(statusCode: 500);
}
