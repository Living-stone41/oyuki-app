/// App-wide settings. This is the only file you should need to edit
/// when the server address or bank details change.
class AppConfig {
  AppConfig._();

  /// Address of the Django backend, without a trailing slash.
  ///
  /// By default the app talks to the live server on Railway, so any build
  /// (APK, iPhone) works out of the box.
  ///
  /// To use Django on your laptop instead, pass your laptop's Wi-Fi IP
  /// (`ipconfig` -> "IPv4 Address") and start Django with
  /// `python manage.py runserver 0.0.0.0:8000`:
  ///   flutter run --dart-define=API_HOST=http://192.168.101.8:8000
  static const String serverOrigin = String.fromEnvironment(
    'API_HOST',
    defaultValue: 'https://oyuki-app-production.up.railway.app',
  );

  static const String apiBaseUrl = '$serverOrigin/api/v1/';

  // Bank transfer details now come from the backend (payments/bank-details/),
  // set in the server's .env file.
}
