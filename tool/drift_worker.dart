// Compiled to web/drift_worker.js, which runs the device's chat database in browsers:
//   dart compile js -O4 --no-source-maps -o web/drift_worker.js tool/drift_worker.dart
// web/sqlite3.wasm comes from the drift package of the same version.
import 'package:drift/wasm.dart';

void main() => WasmDatabase.workerMainForOpen();
