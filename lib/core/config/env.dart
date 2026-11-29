/// Configuración de entorno. La URL de la API se puede sobreescribir sin tocar código:
///
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.50:8000/api
///
/// Default: la API desplegada en Render. Para probar contra tu máquina desde el EMULADOR de
/// Android usa `--dart-define=API_BASE_URL=http://10.0.2.2:8000/api` (en un celular físico,
/// la IP de tu red local).
class Env {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://agrolink-api-wug5.onrender.com/api',
  );

  /// APK más reciente para Android (lo publica GitHub Actions en Releases).
  static const apkUrl = String.fromEnvironment(
    'APK_URL',
    defaultValue: 'https://github.com/equipotec1999-cmd/agrolink/releases/latest/download/agrolink.apk',
  );

  /// APK de AgroLite: la versión ligera para celulares sencillos o con poca memoria.
  static const apkLiteUrl = String.fromEnvironment(
    'APK_LITE_URL',
    defaultValue: 'https://github.com/equipotec1999-cmd/agrolink/releases/latest/download/agrolink-lite.apk',
  );

  /// Número de compilación que pone GitHub Actions (`--dart-define=BUILD_NUMBER=...`).
  /// 0 = compilación local (flutter run): no se buscan actualizaciones.
  static const buildNumber = int.fromEnvironment('BUILD_NUMBER', defaultValue: 0);

  /// Archivo que publica GitHub Actions con el número de la última compilación.
  static const versionJsonUrl = String.fromEnvironment(
    'VERSION_JSON_URL',
    defaultValue: 'https://github.com/equipotec1999-cmd/agrolink/releases/latest/download/version.json',
  );
}
