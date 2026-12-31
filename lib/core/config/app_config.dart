/// Compile-time application configuration.
///
/// The backend base URL is injected at build time so it can differ per
/// environment (dev emulator, staging, prod) without code changes:
///
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.154:8080
///
/// For a physical device, use the machine's LAN IP and run the backend on
/// 0.0.0.0 so it is reachable from the phone.
class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.1.154:8080',
  );

  /// OAuth client ID for exporting to Google Calendar from a browser. The
  /// export button stays hidden on the web while this is empty.
  static const String googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
}
