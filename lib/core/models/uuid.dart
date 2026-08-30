import 'package:uuid/uuid.dart';

/// Generates client-side UUIDs for new records (the backend also defaults to
/// `gen_random_uuid()` for server-created rows).
String newUuid() => const Uuid().v4();
