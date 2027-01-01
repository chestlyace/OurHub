import 'dart:js_interop';

@JS('Intl.DateTimeFormat')
extension type _DateTimeFormat._(JSObject _) implements JSObject {
  external _DateTimeFormat(JSArray<JSString> locales, _Options options);
  external _Resolved resolvedOptions();
}

extension type _Options._(JSObject _) implements JSObject {
  external _Options({String hour});
}

extension type _Resolved._(JSObject _) implements JSObject {
  external bool? get hour12;
}

/// Flutter can't tell in a browser. Null when the browser can't either.
bool? browserUses24Hours() {
  final twelve = _DateTimeFormat(<JSString>[].toJS, _Options(hour: 'numeric'))
      .resolvedOptions()
      .hour12;
  return twelve == null ? null : !twelve;
}
