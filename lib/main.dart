import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'core/config/app_env.dart';
import 'core/theme/app_theme.dart';
import 'src/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cargar configuración desde .env y override local (para dispositivos móviles)
  await dotenv.load(fileName: '.env');
  await AppEnv.loadSavedHost();
  AppTheme.configureOrientation();
  runApp(const App());
}
