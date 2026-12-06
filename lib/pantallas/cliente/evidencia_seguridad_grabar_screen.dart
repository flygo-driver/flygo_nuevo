import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:flygo_nuevo/legal/evidencia_seguridad_consentimiento_rd.dart';
import 'package:flygo_nuevo/servicios/cliente_evidencia_seguridad_host.dart';
import 'package:flygo_nuevo/servicios/evidencia_seguridad_service.dart';

const double _maxDuracionSeg = 10;

const Color _kEvidenciaAcento = Color(0xFFFFB300);
const Color _kEvidenciaAcentoFg = Color(0xFF1A1200);
/// Margen bajo el CTA «INICIAR GRABACIÓN» (modal y pantalla completa).
const double _kEvidenciaCtaBottomInset = 30.0;

enum _PantallaEvidencia {
  permiso,
  cargando,
  lista,
  error,
}

/// Panel de grabación (modal inferior o cuerpo de pantalla completa).
class EvidenciaSeguridadGrabarPanel extends StatefulWidget {
  const EvidenciaSeguridadGrabarPanel({
    super.key,
    required this.viajeId,
    this.embebidoEnModal = true,
    this.onSolicitarFullscreenFallback,
  });

  final String viajeId;
  final bool embebidoEnModal;

  /// Si la cámara no arranca en modal (p. ej. Moto g06), el host cierra el sheet
  /// y abre [EvidenciaSeguridadGrabarScreen].
  final VoidCallback? onSolicitarFullscreenFallback;

  @override
  State<EvidenciaSeguridadGrabarPanel> createState() =>
      _EvidenciaSeguridadGrabarPanelState();
}

class _EvidenciaSeguridadGrabarPanelState
    extends State<EvidenciaSeguridadGrabarPanel> with WidgetsBindingObserver {
  CameraController? _controller;
  _PantallaEvidencia _fase = _PantallaEvidencia.permiso;
  String? _error;
  bool _grabando = false;
  double _segundosGrabados = 0;
  Timer? _timer;
  bool _subiendo = false;
  double _progresoSubida = 0;
  bool _reinicioTrasResume = false;
  /// Evita soltar el [CameraController] mientras Android muestra el diálogo
  /// de permisos (eso dispara [AppLifecycleState.inactive], no solo paused).
  bool _preparandoCamara = false;
  bool _controladorConAudio = false;
  bool _fallbackYaSolicitado = false;

  @override
  void initState() {
    super.initState();
    ClienteEvidenciaSeguridadHost.marcarModalAbierto();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_comprobarPermisoExistente());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final CameraController? ctrl = _controller;
      if (_fase == _PantallaEvidencia.lista &&
          (ctrl == null || !ctrl.value.isInitialized)) {
        if (!_reinicioTrasResume) {
          _reinicioTrasResume = true;
          unawaited(_reiniciarCamara());
        }
      } else if (_fase == _PantallaEvidencia.lista &&
          ctrl != null &&
          ctrl.value.isInitialized) {
        unawaited(_reanudarVistaPreviaTrasPermisoOS());
      }
    } else if (state == AppLifecycleState.paused) {
      // Solo al ir a segundo plano real — NO en [inactive] (diálogo de permisos).
      _reinicioTrasResume = false;
      if (widget.embebidoEnModal &&
          !_grabando &&
          !_subiendo &&
          !_preparandoCamara &&
          _fase != _PantallaEvidencia.cargando) {
        unawaited(_liberarControladorCamara());
      }
    }
  }

  Future<void> _reanudarVistaPreviaTrasPermisoOS() async {
    final CameraController? ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    try {
      await ctrl.resumePreview();
      if (mounted) setState(() {});
    } catch (_) {
      await _reiniciarCamara();
    }
  }

  Future<void> _liberarControladorCamara() async {
    final CameraController? prev = _controller;
    _controller = null;
    _controladorConAudio = false;
    if (prev != null) {
      try {
        prev.removeListener(_onCameraControllerChanged);
      } catch (_) {}
      try {
        if (prev.value.isRecordingVideo) {
          await prev.stopVideoRecording();
        }
      } catch (_) {}
      try {
        await prev.dispose();
      } catch (_) {}
    }
  }

  Future<void> _reiniciarCamara() async {
    if (!mounted || _subiendo) return;
    await _liberarControladorCamara();
    if (!mounted) return;
    await _iniciarCamara();
  }

  /// En Moto y con la app cargada, [permission_handler] a veces tarda >5 s
  /// aunque Android ya concedió CAMERA; ahí confiamos en el plugin [camera].
  Future<bool> _camaraConcedidaSegunPlugin() async {
    try {
      final PermissionStatus cam = await Permission.camera.status
          .timeout(const Duration(seconds: 30));
      return cam.isGranted;
    } on TimeoutException {
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<bool> _pedirCamaraSiHaceFalta() async {
    if (await _camaraConcedidaSegunPlugin()) return true;
    try {
      final PermissionStatus cam = await Permission.camera.request().timeout(
        const Duration(seconds: 120),
        onTimeout: () => PermissionStatus.granted,
      );
      if (cam.isGranted) return true;
      if (cam.isPermanentlyDenied) return false;
      return await _camaraConcedidaSegunPlugin();
    } on TimeoutException {
      return true;
    } catch (_) {
      return true;
    }
  }

  bool _errorParecePermisoCamara(String? msg) {
    if (msg == null || msg.isEmpty) return false;
    final String m = msg.toLowerCase();
    return m.contains('permiso') ||
        m.contains('permission') ||
        m.contains('denied') ||
        m.contains('not authorized');
  }

  /// Solo en modal: salto a fullscreen si la cámara no arranca (no si es permiso).
  bool _solicitarFullscreenFallbackSiAplica({String? errorMsg}) {
    if (!widget.embebidoEnModal ||
        widget.onSolicitarFullscreenFallback == null) {
      return false;
    }
    if (_fallbackYaSolicitado) return true;
    if (_errorParecePermisoCamara(errorMsg) ||
        _errorParecePermisoCamara(_error)) {
      return false;
    }
    if (_fase == _PantallaEvidencia.permiso) return false;

    _fallbackYaSolicitado = true;
    _preparandoCamara = false;
    debugPrint(
      '[EVIDENCIA] Fallback a fullscreen por fallo de cámara en modal',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onSolicitarFullscreenFallback!();
    });
    return true;
  }

  Future<void> _comprobarPermisoExistente() async {
    if (!mounted) return;
    // Android ya concedió → abrir cámara sin esperar a permission_handler.
    await _iniciarCamara();
    if (!mounted) return;
    if (_fase == _PantallaEvidencia.error && _errorParecePermisoCamara(_error)) {
      setState(() => _fase = _PantallaEvidencia.permiso);
    }
  }

  Future<void> _solicitarPermisosEIniciar() async {
    try {
      final bool concedida = await _pedirCamaraSiHaceFalta();
      if (!mounted) return;
      if (!concedida) {
        setState(() {
          _fase = _PantallaEvidencia.error;
          _error =
              'Permiso de cámara necesario. Abrí Ajustes → RAI → Cámara.';
        });
        return;
      }
      await _iniciarCamara();
    } catch (e) {
      if (!mounted) return;
      if (_solicitarFullscreenFallbackSiAplica(errorMsg: e.toString())) return;
      setState(() {
        _fase = _PantallaEvidencia.error;
        _error = 'No se pudo preparar la cámara: $e';
      });
    }
  }

  /// Vista previa solo necesita cámara; el audio se pide al iniciar grabación.
  Future<void> _iniciarCamara({bool enableAudio = false}) async {
    _preparandoCamara = true;
    setState(() {
      _fase = _PantallaEvidencia.cargando;
      _error = null;
    });

    await _liberarControladorCamara();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    Object? ultimoError;
  for (final ResolutionPreset preset in <ResolutionPreset>[
    ResolutionPreset.low,
    ResolutionPreset.medium,
  ]) {
    try {
      await Future<void>.delayed(Duration.zero);
      final List<CameraDescription> cameras =
          await availableCameras().timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw TimeoutException('listar cámaras'),
      );
      if (cameras.isEmpty) {
        throw StateError('No hay cámara en este dispositivo.');
      }

      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final ctrl = CameraController(
        back,
        preset,
        enableAudio: enableAudio,
      );
      // Con viaje en curso + Firestore, el UI hilo se satura (Moto g06).
      await ctrl.initialize().timeout(
        const Duration(seconds: 45),
        onTimeout: () => throw TimeoutException('inicializar cámara'),
      );
      if (!ctrl.value.isInitialized || ctrl.value.aspectRatio <= 0) {
        await ctrl.dispose();
        throw StateError('Vista previa de cámara no disponible.');
      }
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      ctrl.addListener(_onCameraControllerChanged);
      _controller = ctrl;
      _controladorConAudio = enableAudio;
      setState(() {
        _fase = _PantallaEvidencia.lista;
      });
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      }
      ultimoError = null;
      break;
    } catch (e) {
      ultimoError = e;
      await _liberarControladorCamara();
      if (!mounted) return;
    }
  }

    if (!mounted) return;
    if (_fase != _PantallaEvidencia.lista) {
      if (_solicitarFullscreenFallbackSiAplica(
        errorMsg: ultimoError?.toString(),
      )) {
        return;
      }
      setState(() {
        _fase = _PantallaEvidencia.error;
        _error = 'No se pudo abrir la cámara: ${ultimoError ?? 'desconocido'}';
      });
    }
    _preparandoCamara = false;
  }

  void _onCameraControllerChanged() {
    final CameraController? ctrl = _controller;
    if (!mounted || ctrl == null) return;
    if (ctrl.value.isInitialized && _fase == _PantallaEvidencia.lista) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    ClienteEvidenciaSeguridadHost.marcarModalCerrado();
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_liberarControladorCamara());
    super.dispose();
  }

  ButtonStyle _botonEvidenciaPrincipal({Color? bg}) {
    return FilledButton.styleFrom(
      backgroundColor: bg ?? _kEvidenciaAcento,
      foregroundColor: _kEvidenciaAcentoFg,
      disabledBackgroundColor: Colors.white24,
      disabledForegroundColor: Colors.white54,
      minimumSize: const Size(double.infinity, 56),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      textStyle: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w900,
        letterSpacing: 0.2,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
  }

  Future<bool> _pedirConsentimiento() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF1C1C1E),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                EvidenciaSeguridadConsentimientoRd.titulo,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.42,
                ),
                child: const SingleChildScrollView(
                  child: Text(
                    EvidenciaSeguridadConsentimientoRd.cuerpo,
                    style: TextStyle(
                      color: Color(0xFFE0E0E0),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: _botonEvidenciaPrincipal(),
                  child: const Text('Acepto y grabar'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white70,
                  ),
                  child: const Text(
                    'No, gracias',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _cancelarGrabacionActiva() async {
    _timer?.cancel();
    final CameraController? ctrl = _controller;
    if (ctrl != null && ctrl.value.isRecordingVideo) {
      try {
        await ctrl.stopVideoRecording();
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _grabando = false;
        _segundosGrabados = 0;
      });
    }
  }

  Future<void> _intentarCerrar() async {
    if (_subiendo) return;

    if (_grabando) {
      final bool? descartar = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Cancelar grabación?'),
          content: const Text(
            'La grabación en curso no se enviará si cerrás ahora.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Seguir grabando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cancelar y cerrar'),
            ),
          ],
        ),
      );
      if (descartar != true || !mounted) return;
      await _cancelarGrabacionActiva();
    }

    await _liberarControladorCamara();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _iniciarGrabacion() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _grabando || _subiendo) {
      return;
    }

    final consent = await _pedirConsentimiento();
    if (!consent || !mounted) return;

    try {
      CameraController? grabarCon = ctrl;
      if (!_controladorConAudio) {
        final PermissionStatus mic = await Permission.microphone.status
            .timeout(const Duration(seconds: 3));
        if (!mic.isGranted) {
          await Permission.microphone.request().timeout(
            const Duration(seconds: 30),
            onTimeout: () => mic,
          );
        }
        final bool audioOk = (await Permission.microphone.status).isGranted;
        if (audioOk) {
          await _liberarControladorCamara();
          await _iniciarCamara(enableAudio: true);
          grabarCon = _controller;
          if (grabarCon == null || !grabarCon.value.isInitialized) return;
        }
      }
      await grabarCon.startVideoRecording();
      setState(() {
        _grabando = true;
        _segundosGrabados = 0;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 100), (t) {
        if (!mounted) return;
        final next = _segundosGrabados + 0.1;
        setState(() => _segundosGrabados = next);
        if (next >= _maxDuracionSeg) {
          unawaited(_detenerYEnviar());
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo grabar: $e')),
      );
    }
  }

  Future<void> _detenerYEnviar() async {
    final ctrl = _controller;
    if (ctrl == null || !_grabando) return;

    _timer?.cancel();
    XFile? file;
    try {
      file = await ctrl.stopVideoRecording();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al finalizar grabación: $e')),
        );
      }
      setState(() => _grabando = false);
      return;
    }

    setState(() {
      _grabando = false;
      _subiendo = true;
      _progresoSubida = 0;
    });

    final duracion = _segundosGrabados.clamp(0.1, _maxDuracionSeg);
    final NavigatorState nav = Navigator.of(context);
    final ScaffoldMessengerState? messenger =
        ScaffoldMessenger.maybeOf(context);

    try {
      await EvidenciaSeguridadService.subirVideoYRegistrar(
        viajeId: widget.viajeId,
        videoFile: File(file.path),
        duracionSegundos: duracion,
        onProgress: (p) {
          if (mounted) setState(() => _progresoSubida = p);
        },
      );
      if (!mounted) return;
      await _liberarControladorCamara();
      nav.pop(true);
      messenger?.showSnackBar(
        const SnackBar(content: Text('Evidencia enviada a soporte.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _subiendo = false;
        _progresoSubida = 0;
      });
      messenger?.showSnackBar(
        SnackBar(content: Text('No se pudo enviar: $e')),
      );
    }
  }

  Widget _buildModalHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 4),
      child: Row(
        children: [
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Evidencia de seguridad',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          if (!_subiendo)
            IconButton(
              tooltip: 'Cerrar',
              onPressed: () => unawaited(_intentarCerrar()),
              icon: const Icon(Icons.close_rounded, color: Colors.white70),
            ),
        ],
      ),
    );
  }

  Widget _buildHintPinVisible() {
    if (!widget.embebidoEnModal) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Text(
        'Tu código PIN sigue visible arriba mientras grabás.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = _buildBody();
    if (!widget.embebidoEnModal) {
      return body;
    }

    final double altura =
        (MediaQuery.sizeOf(context).height * 0.52).clamp(300.0, 520.0);

    return PopScope(
      // Bloquea cierre (X, atrás, arrastre, tap fuera) si graba o sube;
      // si graba, [onPopInvokedWithResult] muestra el mismo diálogo que la X.
      canPop: !_subiendo && !_grabando,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        unawaited(_intentarCerrar());
      },
      child: Container(
        height: altura,
        decoration: const BoxDecoration(
          color: Color(0xFF121212),
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 20,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            _buildModalHeader(),
            _buildHintPinVisible(),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_fase) {
      case _PantallaEvidencia.permiso:
        return _buildPermisoGate();
      case _PantallaEvidencia.cargando:
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text(
                  'Preparando cámara…',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        );
      case _PantallaEvidencia.error:
        return _buildError();
      case _PantallaEvidencia.lista:
        return _buildCamaraLista();
    }
  }

  Widget _buildPermisoGate() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_rounded, size: 48, color: Colors.orangeAccent),
            const SizedBox(height: 12),
            const Text(
              'Grabar evidencia (máx. 10 s)',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Android pedirá permiso de cámara. Tocá Permitir.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, height: 1.35),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => unawaited(_solicitarPermisosEIniciar()),
              style: _botonEvidenciaPrincipal(),
              icon: const Icon(Icons.shield_outlined),
              label: const Text('Continuar y permitir cámara'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error ?? 'Error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => unawaited(_solicitarPermisosEIniciar()),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => openAppSettings(),
              child: const Text('Abrir ajustes del teléfono'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCamaraLista() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) {
      return const Center(
        child: Text('Cámara no lista.', style: TextStyle(color: Colors.white70)),
      );
    }

    final double aspect = ctrl.value.aspectRatio;
    if (aspect <= 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Vista previa no disponible.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => unawaited(_reiniciarCamara()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    final Widget preview = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: ctrl.value.previewSize?.height ?? 1,
              height: ctrl.value.previewSize?.width ?? 1,
              child: CameraPreview(ctrl),
            ),
          ),
          if (_grabando)
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'REC ${_segundosGrabados.toStringAsFixed(1)}s / ${_maxDuracionSeg.toInt()}s',
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: preview,
          ),
        ),
        if (_subiendo)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              16,
              10,
              16,
              _kEvidenciaCtaBottomInset,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Subiendo evidencia…',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: _progresoSubida,
                  color: _kEvidenciaAcento,
                  backgroundColor: Colors.white24,
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              16,
              10,
              16,
              _kEvidenciaCtaBottomInset,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Máximo ${_maxDuracionSeg.toInt()} segundos.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _grabando
                        ? () => unawaited(_detenerYEnviar())
                        : _iniciarGrabacion,
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          _grabando ? Colors.redAccent : _kEvidenciaAcento,
                      foregroundColor:
                          _grabando ? Colors.white : _kEvidenciaAcentoFg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(
                      _grabando ? Icons.stop_rounded : Icons.videocam_rounded,
                    ),
                    label: Text(
                      _grabando ? 'DETENER Y ENVIAR' : 'INICIAR GRABACIÓN',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Ruta pantalla completa (respaldo; el flujo normal usa el panel en bottom sheet).
class EvidenciaSeguridadGrabarScreen extends StatelessWidget {
  const EvidenciaSeguridadGrabarScreen({
    super.key,
    required this.viajeId,
  });

  final String viajeId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Evidencia de seguridad')),
      body: SafeArea(
        top: false,
        child: EvidenciaSeguridadGrabarPanel(
          viajeId: viajeId,
          embebidoEnModal: false,
        ),
      ),
    );
  }
}