import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/foundation.dart'
    show
        debugPrint,
        defaultTargetPlatform,
        kIsWeb,
        kReleaseMode,
        TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart' as intl;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:flygo_nuevo/servicios/fcm_service.dart';
import 'package:flygo_nuevo/servicios/location_permission_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'firebase_bootstrap.dart';
import 'package:flygo_nuevo/keys.dart' show kAppDisplayName;
import 'package:flygo_nuevo/utilidades/constante.dart'
    show rutaBolaConductoresCliente, rutaBolaPueblo;

// 🔔 Servicios
import 'package:flygo_nuevo/servicios/notification_service.dart';
import 'package:flygo_nuevo/servicios/pool_timbre_session_guard.dart';
import 'package:flygo_nuevo/servicios/rai_modo_sesion_service.dart';
import 'package:flygo_nuevo/servicios/push_service.dart';
import 'package:flygo_nuevo/servicios/navigation_service.dart';
import 'package:flygo_nuevo/servicios/active_trip_service.dart';
import 'package:flygo_nuevo/servicios/azul_deep_link.dart';
import 'package:flygo_nuevo/servicios/pool_deep_link.dart';
import 'package:flygo_nuevo/servicios/error_reporting.dart';
import 'package:flygo_nuevo/servicios/theme_mode_service.dart';
import 'package:flygo_nuevo/servicios/custom_theme_service.dart';
import 'package:flygo_nuevo/servicios/text_scale_service.dart';
import 'package:flygo_nuevo/servicios/comision_viaje_pct_service.dart';
import 'package:flygo_nuevo/servicios/azul_acceso_service.dart';
import 'package:flygo_nuevo/servicios/finance_config_service.dart';
import 'package:flygo_nuevo/servicios/tarifas_dinamicas_config_service.dart';
import 'package:flygo_nuevo/servicios/google_auth.dart';
import 'package:flygo_nuevo/servicios/web_auth_bootstrap.dart';
import 'package:flygo_nuevo/servicios/productos_config_service.dart';
import 'package:flygo_nuevo/servicios/analytics_rai.dart';
import 'package:flygo_nuevo/servicios/negocio_referido_bootstrap.dart';
import 'package:flygo_nuevo/servicios/negocio_referido_service.dart';
import 'package:flygo_nuevo/app_flavor.dart';
import 'package:flygo_nuevo/utils/release_build_flags.dart';
import 'package:flygo_nuevo/utils/rai_web_path.dart';
// 🔐 Auth / Gates
import 'package:flygo_nuevo/auth/seleccion_usuario.dart';
import 'package:flygo_nuevo/auth/login_admin.dart';
import 'package:flygo_nuevo/auth/auth_check.dart';
import 'package:flygo_nuevo/auth/rai_identity_router.dart';
import 'package:flygo_nuevo/widgets/admin_gate.dart';
import 'package:flygo_nuevo/legal/terms_policy_screen.dart';
import 'package:flygo_nuevo/pantallas/legal/eliminar_cuenta_page.dart';
import 'package:flygo_nuevo/pantallas/legal/politica_privacidad_page.dart';

// 🧭 Cliente
import 'package:flygo_nuevo/shell/cliente_shell.dart';
import 'package:flygo_nuevo/pantallas/cliente/programar_viaje.dart';
import 'package:flygo_nuevo/pantallas/cliente/programar_viaje_multi.dart';
import 'package:flygo_nuevo/pantallas/corporativo/corporativo_web_entry.dart';
import 'package:flygo_nuevo/widgets/cliente_bloqueo_gate.dart';
import 'package:flygo_nuevo/widgets/cliente_verificacion_identidad_gate.dart';
import 'package:flygo_nuevo/widgets/cliente_pantalla_viaje_activo.dart';
import 'package:flygo_nuevo/pantallas/cliente/historial_viajes_cliente.dart';
import 'package:flygo_nuevo/pantallas/cliente/metodos_pago.dart';
import 'package:flygo_nuevo/pantallas/cliente/historial_pagos_cliente.dart';
import 'package:flygo_nuevo/pantallas/cliente/pago_metodo.dart';
import 'package:flygo_nuevo/pantallas/cliente/bola_conductores_en_ruta_cliente.dart';

// 🔴 NUEVO - REGISTRO CLIENTE (DESDE AUTH)
import 'package:flygo_nuevo/auth/problemas_entrada_page.dart';
import 'package:flygo_nuevo/auth/registro_cliente.dart';

// 🧭 Comunes
import 'package:flygo_nuevo/pantallas/comun/soporte.dart';
import 'package:flygo_nuevo/pantallas/comun/configuracion_perfil.dart';
import 'package:flygo_nuevo/pantallas/comun/bola_pueblo_a_pueblo.dart';

// 🧭 Taxista
import 'package:flygo_nuevo/pantallas/taxista/completar_registro_taxista.dart';
import 'package:flygo_nuevo/pantallas/taxista/entry_taxista.dart';
import 'package:flygo_nuevo/pantallas/taxista/viaje_en_curso_taxista.dart';
import 'package:flygo_nuevo/pantallas/taxista/historial_viajes_taxista.dart';

// 🔴 NUEVO - REGISTRO TAXISTA (DESDE AUTH)
import 'package:flygo_nuevo/auth/registro_taxista.dart';

// 🔴 NUEVOS IMPORTS PARA PAGOS
import 'package:flygo_nuevo/pantallas/taxista/bloqueado_por_pagos.dart';
import 'package:flygo_nuevo/pantallas/taxista/mis_pagos.dart';
import 'package:flygo_nuevo/pantallas/taxista/billetera_taxista_screen.dart';
import 'package:flygo_nuevo/pantallas/admin/verificar_pagos.dart';

// ================== FLAGS ==================
bool get kUseEmus => ReleaseBuildFlags.useEmulatorsEnabled;

const String kHost = String.fromEnvironment('HOST', defaultValue: 'localhost');

// ================== EMULADORES ==================
/// Host al que apuntan los emuladores.
///
/// - **AVD (emulador Android oficial):** `localhost` dentro del emulador no es tu PC;
///   usa `--dart-define=FLYGO_ANDROID_EMULATOR=true` para mapear a `10.0.2.2`, o
///   `--dart-define=HOST=<IP_LAN_del_PC>`.
/// - **Móvil físico (USB o Wi‑Fi):** `10.0.2.2` **no** sirve; pasa siempre
///   `--dart-define=HOST=<IP_LAN_del_PC>` con los emuladores levantados en esa máquina.
String _emulatorHost() {
  if (kHost != 'localhost' && kHost != '127.0.0.1') return kHost;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    if (const bool.fromEnvironment('FLYGO_ANDROID_EMULATOR',
        defaultValue: false)) {
      return '10.0.2.2';
    }
  }
  return kHost;
}

Future<void> _conectarEmuladores() async {
  if (!kUseEmus) return;

  final String host = _emulatorHost();
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      (kHost == 'localhost' || kHost == '127.0.0.1') &&
      !const bool.fromEnvironment('FLYGO_ANDROID_EMULATOR',
          defaultValue: false)) {
    debugPrint(
      '[EMU] En Android físico, HOST=localhost no alcanza el PC. Usa '
      '--dart-define=HOST=<IP_LAN> o solo en AVD '
      '--dart-define=FLYGO_ANDROID_EMULATOR=true.',
    );
  }
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  FirebaseStorage.instance.useStorageEmulator(host, 9199);
  // Sin esto, las HTTPS callables (p. ej. completarViajePorTaxista) van a **producción**
  // mientras Firestore lee el emulador → errores raros / "internal".
  FirebaseFunctions.instanceFor(region: 'us-central1')
      .useFunctionsEmulator(host, 5001);
  debugPrint(
    '[EMU] Firestore $host:8080 | Storage $host:9199 | Functions us-central1 $host:5001',
  );
}

// ================== SPLASH EN FLUTTER (tras el nativo) ==================
Widget _raiSplashScaffold({String? subtitle}) =>
    RaiIdentitySplash.scaffold(subtitle: subtitle);

void _installErrorHandlers() {
  ErrorWidget.builder = (details) {
    // Reporta siempre (Crashlytics/consola), aunque el usuario no toque nada.
    ErrorReporting.reportError(
      details.exceptionAsString(),
      context: 'ErrorWidget.builder',
    );
    final String detalleTecnico = details.exceptionAsString();
    final low = detalleTecnico.toLowerCase();
    final esMapa = low.contains('googlemap') ||
        low.contains('maps.googleapis') ||
        low.contains('platformview') ||
        low.contains('gmp_');
    final bool viajeForzado =
        ActiveTripService.debeMantenerOverlayViajeEnShell ||
            ActiveTripService.debeBloquearShellSinViajeTaxista;
    final bool clienteFinalizandoViaje =
        ActiveTripService.flujoPostViajeClienteActivo;
    return Material(
      color: Colors.black,
      child: Builder(
        builder: (context) {
          if (viajeForzado || clienteFinalizandoViaje) {
            final bool salidaCliente = clienteFinalizandoViaje &&
                !ActiveTripService.debeBloquearShellSinViajeTaxista;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      salidaCliente
                          ? 'Finalizando tu viaje…'
                          : 'Entrando a tu viaje…',
                      style: const TextStyle(color: Colors.white, fontSize: 17),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      salidaCliente
                          ? 'Volviendo al inicio. Tu viaje ya terminó.'
                          : 'Hubo un fallo al dibujar la pantalla. '
                              'Toca para abrir el viaje de nuevo (sin mapa si hace falta).',
                      style:
                          const TextStyle(color: Colors.white70, height: 1.35),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    if (!salidaCliente)
                      FilledButton(
                        onPressed: () {
                          if (ActiveTripService
                              .debeBloquearShellSinViajeTaxista) {
                            unawaited(
                              NavigationService.clearAndGoViajeEnCursoTaxista(),
                            );
                          } else {
                            NavigationService.retomarViajeActivoCliente();
                          }
                        },
                        child: const Text('Abrir mi viaje'),
                      ),
                    if (!salidaCliente) const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () {
                        ActiveTripService.cancelarMantenimientoOverlayViaje();
                        if (ActiveTripService
                            .debeBloquearShellSinViajeTaxista) {
                          unawaited(NavigationService.irAlInicioTaxista());
                        } else {
                          unawaited(
                            NavigationService.volverAlInicioClienteUrgente(
                              context: context,
                            ),
                          );
                        }
                      },
                      child: const Text('Volver al inicio'),
                    ),
                  ],
                ),
              ),
            );
          }
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '⚠️ Ocurrió un error',
                    style: TextStyle(color: Colors.redAccent),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    esMapa
                        ? 'No se pudo cargar el mapa en este equipo. '
                            'Recargá la página (Ctrl+F5) o usá Chrome/Edge actualizado.'
                        : 'No pudimos cargar esta pantalla. Intenta nuevamente.',
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  if (!kReleaseMode) ...[
                    // Detalle técnico solo en debug/profile (piloto interno).
                    Theme(
                      data: ThemeData.dark().copyWith(
                        dividerColor: Colors.transparent,
                      ),
                      child: ExpansionTile(
                        title: const Text(
                          'Ver detalle técnico',
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                          ),
                        ),
                        childrenPadding:
                            const EdgeInsets.symmetric(horizontal: 8),
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 220),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                detalleTecnico,
                                style: const TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 11,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pushNamedAndRemoveUntil(
                        '/auth_check',
                        (r) => false,
                      );
                    },
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  };

  FlutterError.onError = (details) {
    FlutterError.dumpErrorToConsole(details);
    ErrorReporting.reportError(
      details.exceptionAsString(),
      context: 'FlutterError.onError',
    );
  };
}

// ================== BOOTSTRAP: primer frame rápido (quita splash nativo) ==================
class RaiBootstrap extends StatefulWidget {
  const RaiBootstrap({super.key});

  @override
  State<RaiBootstrap> createState() => _RaiBootstrapState();
}

class _RaiBootstrapState extends State<RaiBootstrap> {
  bool _ready = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await FirebaseBootstrap.ensureInitialized();
      if (kIsWeb) {
        await WebAuthBootstrap.ensureGoogleRedirectHandled();
        await NegocioReferidoService.capturarDesdeUrlActualWeb();
      }
      if (!kIsWeb &&
          defaultTargetPlatform != TargetPlatform.windows &&
          defaultTargetPlatform != TargetPlatform.macOS) {
        unawaited(NegocioReferidoBootstrap.install());
      }
      // En Windows evitamos FCM (MissingPluginException en métodos de firebase_messaging).
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.windows) {
        FirebaseMessaging.onBackgroundMessage(
            fcmFirebaseMessagingBackgroundHandler);
      }
      await _conectarEmuladores();
      // Detección AUTOMÁTICA del flavor desde el applicationId del paquete
      // (com.flygo.rd2 → cliente, com.flygo.rd2.conductor → conductor).
      // Es a prueba de errores humanos: si el dev olvida --dart-define al
      // construir, el applicationId sigue siendo distinto y el flavor real
      // se detecta correctamente.
      await AppFlavor.init();
      if (!kIsWeb &&
          defaultTargetPlatform != TargetPlatform.windows &&
          defaultTargetPlatform != TargetPlatform.macOS) {
        unawaited(PoolDeepLink.install());
        unawaited(AzulDeepLink.install());
      }
      await NotificationService.I.ensureInited().timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          debugPrint(
            '[RaiBootstrap] NotificationService timeout; continúa arranque',
          );
        },
      );
      FcmService.registerForegroundHandlers();
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.windows) {
        // Pasivo: nunca Geolocator.requestPermission en cold start (Play policy / UX).
        unawaited(
          LocationPermissionService.checkAndRequestBasicPermission(
            requestIfDenied: false,
          ),
        );
      }
      await ThemeModeService.init();
      // Color de fondo personalizable por el usuario (cliente). Si nunca lo
      // ha cambiado, mantiene el aspecto previo (gris claro / negro).
      await CustomThemeService.init();
      // Tamaño de texto personalizable (tipo inDrive). Si nunca lo cambia,
      // queda en 1.0 (tamaño normal de Flutter).
      await TextScaleService.init();

      await AnalyticsRai.init();

      Intl.defaultLocale = 'es';
      await intl.initializeDateFormatting('es');

      unawaited(ComisionViajePctService.refresh(force: true));
      ComisionViajePctService.startPeriodicRefresh();
      unawaited(FinanceConfigService.ensureStarted());
      unawaited(AzulAccesoService.ensureStarted());
      unawaited(ProductosConfigService.ensureStarted());
      unawaited(TarifasDinamicasConfigService.ensureStarted());

      unawaited(
        AnalyticsRai.logFunnel(
          'rai_bootstrap_ok',
          params: <String, Object>{'flavor': AppFlavor.current},
        ),
      );

      _installErrorHandlers();

      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await RaiModoSesionService.initParaUsuario(user.uid);
        await PoolTimbreSessionGuard.sincronizarRol(user.uid);
        PushService.ensureInitedAndSaved();
      }

      if (!mounted) return;
      setState(() => _ready = true);
    } catch (e, st) {
      ErrorReporting.reportError(e, stack: st, context: 'RaiBootstrap._init');
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return MaterialApp(
        title: kAppDisplayName,
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'No se pudo iniciar la app',
                    style: TextStyle(color: Colors.white, fontSize: 18),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '$_error',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (!_ready) {
      return MaterialApp(
        title: kAppDisplayName,
        debugShowCheckedModeBanner: false,
        home: _raiSplashScaffold(),
      );
    }
    return const RaiApp();
  }
}

// ================== MAIN ==================
void _configureAndroidPhotoPicker() {
  final ImagePickerPlatform platform = ImagePickerPlatform.instance;
  if (platform is ImagePickerAndroid) {
    platform.useAndroidPhotoPicker = true;
  }
}

/// Barra de estado y navegación del sistema en modo edge-to-edge (Android 15+ / Play).
void _configureGlobalSystemUi() {
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
}

void main() {
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      if (kIsWeb) {
        usePathUrlStrategy();
      }
      _configureGlobalSystemUi();
      _configureAndroidPhotoPicker();
      runApp(const RaiBootstrap());
    },
    (error, stack) {
      ErrorReporting.reportError(
        error,
        stack: stack,
        context: 'runZonedGuarded',
      );
    },
  );
}

// ================== APP ==================
String _normalizarPathWeb(String raw) {
  var path = raw.trim();
  if (path.isEmpty) return '/';
  if (!path.startsWith('/')) path = '/$path';
  return path.replaceAll(RegExp(r'/+$'), '');
}

String _pathWebActual() {
  if (!kIsWeb) return '/';
  return _normalizarPathWeb(raiWebBrowserPath());
}

Widget _raizWebSegunUrl() {
  if (!kIsWeb) return const AuthGatePublic();
  final path = _pathWebActual();
  // Admin ANTES que /login… (evita confundir /login_admin con pasajero).
  if (path == '/login_admin' || path == '/admin-login') {
    return const LoginAdmin();
  }
  if (path == '/admin' || path.startsWith('/admin/')) {
    return const AdminGate();
  }
  if (path == '/empresas' ||
      path.startsWith('/empresas/') ||
      path == '/corporativo' ||
      path.startsWith('/corporativo/') ||
      path == '/login/corporativo' ||
      path.startsWith('/login/corporativo')) {
    // Misma pantalla: Google (elegir cuenta) + correo/contraseña.
    return const CorporativoWebEntry();
  }
  if (path == '/login' || path.startsWith('/login/')) {
    return const SeleccionUsuario();
  }
  return const AuthGatePublic();
}

/// En web, re-evalúa la raíz cuando cambia la URL (p. ej. /login_admin).
class _RaiWebHome extends StatefulWidget {
  const _RaiWebHome();

  @override
  State<_RaiWebHome> createState() => _RaiWebHomeState();
}

class _RaiWebHomeState extends State<_RaiWebHome> {
  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      raiWebOnPathChange(() {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) => _raizWebSegunUrl();
}

class RaiApp extends StatefulWidget {
  const RaiApp({super.key});

  @override
  State<RaiApp> createState() => _RaiAppState();
}

class _RaiAppState extends State<RaiApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PushService.registerNotificationOpenHandlers();
      PushService.consumeInitialNotificationIfAny();
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Construye los ThemeData en función del color custom elegido por el usuario.
    // Si el color es `null` (nunca cambió), se usan los defaults históricos
    // (gris claro / negro), por lo que la app se ve igual que antes.
    ThemeData themeForMode(Brightness mode) {
      final Color bg = CustomThemeService.resolveScaffoldBg(mode);
      final Color onBg = CustomThemeService.textOn(bg);
      final Color onBgMuted = CustomThemeService.textMutedOn(bg);
      final Color border = CustomThemeService.borderOn(bg);
      final Color card = CustomThemeService.cardOn(bg);
      final bool bgIsDark =
          ThemeData.estimateBrightnessForColor(bg) == Brightness.dark;
      // Plantilla clara u oscura según luminancia REAL del fondo elegido
      // (no solo el switch claro/oscuro), para que textos e iconos contrasten.
      final ThemeData base = bgIsDark
          ? ThemeData.dark(useMaterial3: false)
          : ThemeData.light(useMaterial3: false);
      final Color primary =
          bgIsDark ? Colors.greenAccent : const Color(0xFF16A34A);
      final Color error = CustomThemeService.destructiveOn(bg);

      return base.copyWith(
        brightness: bgIsDark ? Brightness.dark : Brightness.light,
        scaffoldBackgroundColor: bg,
        colorScheme: base.colorScheme.copyWith(
          primary: primary,
          secondary: primary,
          surface: card,
          onSurface: onBg,
          onSurfaceVariant: onBgMuted,
          outline: border,
          error: error,
          onError: Colors.white,
        ),
        dividerColor: border,
        textTheme: GoogleFonts.interTextTheme(
          base.textTheme.apply(
            bodyColor: onBg,
            displayColor: onBg,
          ),
        ),
        iconTheme: IconThemeData(color: onBg),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(foregroundColor: onBg),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: primary,
          textColor: onBg,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: bg,
          foregroundColor: onBg,
          iconTheme: IconThemeData(color: onBg),
          actionsIconTheme: IconThemeData(color: onBg),
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: onBg,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }

    ThemeData buildLight() => themeForMode(Brightness.light);

    ThemeData buildDark() => themeForMode(Brightness.dark);

    // Combinamos ambos notifiers para reconstruir el MaterialApp cuando cambie
    // el modo (light/dark/system) o el color custom elegido por el usuario.
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        ThemeModeService.mode,
        CustomThemeService.color,
        CustomThemeService.mapFloatingChrome,
        TextScaleService.factor,
      ]),
      builder: (context, _) {
        final ThemeMode mode = ThemeModeService.mode.value;
        final ThemeData lightTheme = buildLight();
        final ThemeData darkTheme = buildDark();
        return MaterialApp(
          title: kAppDisplayName,
          debugShowCheckedModeBanner: false,
          navigatorKey: NavigationService.navigatorKey,
          builder: (ctx, child) {
            final Brightness brightness;
            switch (mode) {
              case ThemeMode.dark:
                brightness = Brightness.dark;
                break;
              case ThemeMode.light:
                brightness = Brightness.light;
                break;
              case ThemeMode.system:
                brightness = MediaQuery.platformBrightnessOf(ctx);
                break;
            }
            final isDark = brightness == Brightness.dark;
            final overlay = SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarColor:
                  isDark ? const Color(0xFF0D0D0D) : const Color(0xFFF6F6F6),
              systemNavigationBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarContrastEnforced: true,
            );
            // Aplica el factor de escala global de texto (tipo inDrive).
            // Si el usuario nunca tocó nada, el factor es 1.0 y todo queda
            // exactamente igual que antes. El clamp evita overflow en cards
            // y botones existentes.
            final MediaQueryData mq = MediaQuery.of(ctx);
            final double userFactor = TextScaleService.factor.value;
            final scaledMq = mq.copyWith(
              textScaler: TextScaler.linear(userFactor).clamp(
                minScaleFactor: TextScaleService.minFactor,
                maxScaleFactor: TextScaleService.maxFactor,
              ),
            );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              sized: false,
              child: MediaQuery(
                data: scaledMq,
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('es'),
            Locale('es', 'DO'),
            Locale('en'),
          ],
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: mode,
          routes: {
            '/login': (_) => const SeleccionUsuario(),
            '/auth_check': (_) => const AuthCheck(),

            // 🔴 NUEVO - REGISTRO (DESDE AUTH)
            '/registro_cliente': (_) => const RegistroCliente(),
            '/registro_taxista': (_) => const RegistroTaxista(),
            '/problemas_entrada': (_) => const ProblemasEntradaPage(),

            // Cliente
            '/cliente_home': (_) => const ClienteShellWithDeepLink(),
            '/solicitar_viaje_ahora': (_) => const ClienteBloqueoGate(
                  child: ClienteVerificacionIdentidadGate(
                    child: ProgramarViaje(modoAhora: true),
                  ),
                ),
            '/programar_viaje': (_) => const ClienteBloqueoGate(
                  child: ClienteVerificacionIdentidadGate(
                    child: ProgramarViaje(modoAhora: false),
                  ),
                ),
            '/programar_viaje_multi': (_) => const ClienteBloqueoGate(
                  child: ClienteVerificacionIdentidadGate(
                    child: ProgramarViajeMulti(),
                  ),
                ),
            '/corporativo': (_) => const CorporativoWebEntry(),
            '/empresas': (_) => const CorporativoWebEntry(),
            '/viaje_en_curso_cliente': (_) =>
                const ClientePantallaViajeActivo(),
            '/historial_viajes_cliente': (_) => const HistorialViajesCliente(),
            '/metodos_pago': (_) => const MetodosPago(),
            '/espera_asignacion_turismo': (_) =>
                const ClientePantallaViajeActivo(),
            '/historial_pagos': (_) => const HistorialPagosCliente(),
            '/pago_metodo': (_) => const PagoMetodo(),

            // comunes
            '/soporte': (_) => const Soporte(),
            '/configuracion_perfil': (_) => const ConfiguracionPerfil(),
            rutaBolaPueblo: (_) => const BolaPuebloAPuebloPage(),
            rutaBolaConductoresCliente: (_) =>
                const BolaConductoresEnRutaClientePage(),

            // taxista
            '/taxista_entry': (_) => const RaiTaxistaAccessGate(
                  child: TaxistaEntry(),
                ),
            '/completar_registro_taxista': (_) =>
                const CompletarRegistroTaxista(),
            '/viaje_disponible': (_) => const RaiTaxistaAccessGate(
                  child: TaxistaEntry(),
                ),
            '/viaje_en_curso_taxista': (_) => const ViajeEnCursoTaxista(),
            '/historial_viajes_taxista': (_) => const HistorialViajesTaxista(),

            // 🔴 NUEVAS RUTAS DE PAGOS
            '/mis_pagos': (_) => const MisPagos(),
            '/mis_ganancias_tarjeta': (_) => const BilleteraTaxistaScreen(),
            '/bloqueado_por_pagos': (_) => const BloqueadoPorPagos(),
            '/verificar_pagos': (_) => const AdminGate(child: VerificarPagos()),
            '/terminos_politica': (_) => const TermsPolicyScreen(),
            '/privacidad': (_) => const PoliticaPrivacidadPage(),
            '/eliminar_cuenta': (_) => const EliminarCuentaPage(),
            '/login_admin': (_) => const LoginAdmin(),
            '/login/corporativo': (_) => const CorporativoWebEntry(),
            '/admin': (_) => const AdminGate(),
          },
          onGenerateRoute: (settings) {
            final name = settings.name ?? '';
            if (name == '/corporativo' ||
                name == '/empresas' ||
                name.startsWith('/empresas') ||
                name == '/login/corporativo' ||
                name.startsWith('/login/corporativo')) {
              return MaterialPageRoute<void>(
                builder: (_) => const CorporativoWebEntry(),
                settings: settings,
              );
            }
            return null;
          },
          onUnknownRoute: (settings) {
            return MaterialPageRoute<void>(
              builder: (_) => _raizWebSegunUrl(),
              settings: settings,
            );
          },
          home: kIsWeb ? const _RaiWebHome() : _raizWebSegunUrl(),
        );
      },
    );
  }
}

// ================== AUTH GATE PUBLIC ==================
class AuthGatePublic extends StatelessWidget {
  const AuthGatePublic({super.key});

  @override
  Widget build(BuildContext context) {
    return const _AuthGate();
  }
}

// ================== AUTH GATE REAL ==================
class _AuthGate extends StatelessWidget {
  const _AuthGate();

  static Future<void> ensureUsuarioDoc(User user) async {
    final db = FirebaseFirestore.instance;
    final now = FieldValue.serverTimestamp();
    final uRef = db.collection('usuarios').doc(user.uid);
    final rRef = db.collection('roles').doc(user.uid);

    DocumentSnapshot<Map<String, dynamic>> uSnap = await uRef.get();
    if (uSnap.exists) {
      final data = uSnap.data() ?? <String, dynamic>{};
      final rol = (data['rol'] ?? '').toString().trim().toLowerCase();
      if (rol.isNotEmpty) return;
    }

    // Evita carrera con registro taxista: el gate puede leer antes del primer .set() en Firestore.
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 90));
      uSnap = await uRef.get();
      if (uSnap.exists) {
        final data = uSnap.data() ?? <String, dynamic>{};
        final rol = (data['rol'] ?? '').toString().trim().toLowerCase();
        if (rol.isNotEmpty) return;
      }
    }

    String rol = 'cliente';
    try {
      final rSnap = await rRef.get();
      final rolRoles =
          (rSnap.data()?['rol'] ?? '').toString().trim().toLowerCase();
      if (rolRoles == 'taxista' ||
          rolRoles == 'admin' ||
          rolRoles == 'cliente') {
        rol = rolRoles;
      }
    } catch (_) {}

    await uRef.set({
      'uid': user.uid,
      'email': (user.email ?? '').toString(),
      'nombre': (user.displayName ?? '').toString(),
      'telefono': (user.phoneNumber ?? '').toString(),
      'fotoUrl': (user.photoURL ?? '').toString(),
      'rol': rol,
      'updatedAt': now,
      'actualizadoEn': now,
      'lastLogin': now,
      'fechaRegistro': now,
    }, SetOptions(merge: true));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnap) {
        final user = authSnap.data ?? FirebaseAuth.instance.currentUser;
        if (user == null) {
          final bool isDesktopNativo = !kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.windows ||
                  defaultTargetPlatform == TargetPlatform.macOS);
          return isDesktopNativo
              ? const LoginAdmin()
              : const SeleccionUsuario();
        }

        PushService.ensureInitedAndSaved();

        final doc =
            FirebaseFirestore.instance.collection('usuarios').doc(user.uid);

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: doc.snapshots(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting &&
                !snap.hasData) {
              return _raiSplashScaffold();
            }

            if (!snap.hasData || !snap.data!.exists) {
              return _EnsureUsuarioDocGate(
                user: user,
                docRef: doc,
              );
            }

            final data = snap.data!.data() ?? {};
            return _buildGateForUsuarioData(context, user, data);
          },
        );
      },
    );
  }
}

Widget _buildGateForUsuarioData(
  BuildContext context,
  User user,
  Map<String, dynamic> data,
) {
  return RaiIdentityRouter.buildGateForUsuarioData(context, user, data);
}

/// Crea `usuarios/{uid}` una sola vez (future estable; evita parpadeo).
class _EnsureUsuarioDocGate extends StatefulWidget {
  const _EnsureUsuarioDocGate({
    required this.user,
    required this.docRef,
  });

  final User user;
  final DocumentReference<Map<String, dynamic>> docRef;

  @override
  State<_EnsureUsuarioDocGate> createState() => _EnsureUsuarioDocGateState();
}

class _EnsureUsuarioDocGateState extends State<_EnsureUsuarioDocGate> {
  late final Future<DocumentSnapshot<Map<String, dynamic>>> _ensureFuture;

  @override
  void initState() {
    super.initState();
    _ensureFuture = _load();
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _load() async {
    await _AuthGate.ensureUsuarioDoc(widget.user);
    return widget.docRef.get();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: _ensureFuture,
      builder: (context, ensured) {
        if (ensured.connectionState != ConnectionState.done) {
          return _raiSplashScaffold();
        }
        if (ensured.hasError) {
          return Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No pudimos preparar tu perfil.\n${ensured.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
          );
        }
        final fresh = ensured.data;
        if (fresh == null || !fresh.exists) {
          return const SeleccionUsuario();
        }
        return _buildGateForUsuarioData(
          context,
          widget.user,
          fresh.data() ?? {},
        );
      },
    );
  }
}
