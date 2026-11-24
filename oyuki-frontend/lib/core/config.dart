/// App-wide settings. This is the only file you should need to edit
/// when the server address or bank details change.
class AppConfig {
  AppConfig._();

  /// Address of the Django backend, without a trailing slash.
  ///
  /// Testing on a real phone: use your laptop's Wi-Fi IP address
  /// (run `ipconfig` on Windows and look for "IPv4 Address"), and start
  /// Django with `python manage.py runserver 0.0.0.0:8000`.
  ///
  /// You can also override it without editing this file:
  ///   flutter run --dart-define=API_HOST=http://192.168.1.5:8000
  static const String serverOrigin = String.fromEnvironment(
    'API_HOST',
    defaultValue: 'http://192.168.101.8:8000',
  );

  static const String apiBaseUrl = '$serverOrigin/api/v1/';

  // ---------------------------------------------------------------------
  // Bank transfer details shown on the payment screen.
  // PLACEHOLDERS: replace with Oyuki's real account before launch.
  // (Better long term: serve these from a backend endpoint.)
  // ---------------------------------------------------------------------
  static const String bankName = 'Bank name (placeholder)';
  static const String bankAccountName = 'Oyuki Marketplace (placeholder)';
  static const String bankAccountNumber = '0000000000';
}
