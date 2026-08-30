/// Domain-level failures (UI-agnostic). Repository implementations map
/// transport exceptions ([ApiException]) into these before returning.
abstract class Failure {
  const Failure(this.message);
  final String message;
}

class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'Network failure']);
}

class ServerFailure extends Failure {
  const ServerFailure([super.message = 'Server failure']);
}

class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message = 'Not found']);
}

class UnexpectedFailure extends Failure {
  const UnexpectedFailure([super.message = 'Unexpected error']);
}
