import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:flygo_nuevo/utils/rai_polyline_bearing.dart';
import 'package:flygo_nuevo/widgets/rai_map_vehicle_icon_painter.dart';

/// Iconos de vehículo para mapas (taxista en GPS + conductor visto por cliente).
///
/// Asset PNG con alpha (`vehiculo_mapa_topdown.png`). Sin JPG ni chroma key.
/// Movimiento fluido: [RaiLiveMarkerAnimator] / [RaiLiveDriverMapAnimator].
abstract final class RaiMapVehicleIcons {
  /// Vista pájaro 3D; frente del coche apunta al norte (PNG RGBA).
  static const String assetMapaTopDown = 'assets/map/vehiculo_mapa_topdown.png';

  @Deprecated('Usar assetMapaTopDown')
  static const String assetTaxista = assetMapaTopDown;

  @Deprecated('Usar assetMapaTopDown + tinte en runtime')
  static const String assetTaxiCliente = assetMapaTopDown;

  static const double _offsetTaxista = 0;

  static const double _offsetTaxiCliente = 0;

  static const Color _tinteDisponible = Color(0xFF00E676);
  static const Color _tinteOcupado = Color(0xFFFF6D00);
  static const Color _tinteAsignado = Color(0xFFFFD600);

  static BitmapDescriptor? _taxista;
  static BitmapDescriptor? _taxiCliente;
  static BitmapDescriptor? _taxiClienteAsignado;
  static BitmapDescriptor? _poolDisponible;
  static BitmapDescriptor? _poolOcupado;
  static Future<void>? _loading;

  static BitmapDescriptor? get taxista => _taxista;
  static BitmapDescriptor? get taxiCliente => _poolDisponible ?? _taxiCliente;
  static BitmapDescriptor? get taxiClienteAsignado => _taxiClienteAsignado;
  static BitmapDescriptor? get poolDisponible => _poolDisponible ?? _taxiCliente;
  static BitmapDescriptor? get poolOcupado => _poolOcupado ?? _taxiCliente;
  static bool get listo =>
      _taxista != null &&
      _taxiCliente != null &&
      _taxiClienteAsignado != null &&
      _poolDisponible != null &&
      _poolOcupado != null;

  static Future<void> ensureLoaded() {
    return _loading ??= _load();
  }

  static Future<void> _load() async {
    try {
      _poolDisponible = await _bitmapDescriptorVector(
        accentColor: _tinteDisponible,
        highlightRing: true,
        logicalSize: 116,
      );
      _poolOcupado = await _bitmapDescriptorVector(
        accentColor: _tinteOcupado,
        highlightRing: true,
        logicalSize: 112,
      );
      _taxiClienteAsignado = await _bitmapDescriptorVector(
        accentColor: _tinteAsignado,
        assigned: true,
        logicalSize: 128,
      );
    } catch (_) {
      _poolDisponible = await _bitmapDescriptorFromAsset(
        assetMapaTopDown,
        targetWidth: 96,
      );
      _poolOcupado = _poolDisponible;
      _taxiClienteAsignado = await _bitmapDescriptorFromAsset(
        assetMapaTopDown,
        targetWidth: 108,
      );
    }
    _taxiCliente = _poolDisponible;
    _taxista = _poolDisponible;
  }

  /// Auto vectorial (estilo Uber): cuerpo blanco + aro de color, sin tinte plano.
  static Future<BitmapDescriptor> _bitmapDescriptorVector({
    Color? accentColor,
    bool assigned = false,
    bool highlightRing = false,
    int logicalSize = 120,
  }) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final RaiMapVehicleIconPainter painter = RaiMapVehicleIconPainter(
      accentColor: accentColor,
      assigned: assigned,
      highlightRing: highlightRing,
    );
    final double side = logicalSize.toDouble();
    painter.paint(canvas, Size(side, side));
    final ui.Image image =
        await recorder.endRecording().toImage(logicalSize, logicalSize);
    final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return BitmapDescriptor.bytes(png!.buffer.asUint8List());
  }

  /// PNG recortado al auto (sin márgenes transparentes) para que Google Maps
  /// no dibuje un cuadrado de color al rotar el marcador.
  static Future<BitmapDescriptor> _bitmapDescriptorFromAsset(
    String assetPath, {
    int targetWidth = 96,
    Color? tint,
  }) async {
    final ByteData data = await rootBundle.load(assetPath);
    final ui.Codec codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: targetWidth,
    );
    ui.Image image = (await codec.getNextFrame()).image;
    final ui.Image sinFondo = await _stripFloodBackground(image);
    if (!identical(sinFondo, image)) {
      image.dispose();
      image = sinFondo;
    }
    ui.Image trimmed = await _trimTransparentBorder(image, pad: 2);
    if (!identical(trimmed, image)) {
      image.dispose();
    }
    if (tint != null) {
      final ui.Image tinted = await _tintVehicleImage(trimmed, tint);
      if (!identical(tinted, trimmed)) {
        trimmed.dispose();
        trimmed = tinted;
      }
    }
    final ByteData? png =
        await trimmed.toByteData(format: ui.ImageByteFormat.png);
    trimmed.dispose();
    return BitmapDescriptor.bytes(png!.buffer.asUint8List());
  }

  /// Tinte sobre el auto (el negro del PNG pasa a color RAI visible en mapa).
  static Future<ui.Image> _tintVehicleImage(ui.Image src, Color tint) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    final Paint paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(tint, BlendMode.srcATop);
    canvas.drawImage(src, Offset.zero, paint);
    return recorder.endRecording().toImage(src.width, src.height);
  }

  /// Quitar fondo blanco/negro/verde tipo “chroma” (PNG mal exportado sin alpha).
  static bool _esPixelFondoMarcador(int r, int g, int b) {
    if (r < 48 && g < 48 && b < 48) return true;
    if (r > 235 && g > 235 && b > 235) return true;
    if (g > 155 && r < 140 && b < 140) return true;
    final int max = math.max(r, math.max(g, b));
    final int min = math.min(r, math.min(g, b));
    if (max - min < 14 && max > 175) return true;
    return false;
  }

  static Future<ui.Image> _stripFloodBackground(ui.Image src) async {
    final ByteData? bd = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) return src;
    final int w = src.width;
    final int h = src.height;
    final Uint8List pixels = Uint8List.fromList(bd.buffer.asUint8List());
    final Uint8List opaque = Uint8List(w * h);
    for (int i = 0; i < w * h; i++) {
      opaque[i] = 1;
    }
    final List<int> q = <int>[];

    void trySeed(int x, int y) {
      final int i = y * w + x;
      if (opaque[i] == 0) return;
      final int o = i * 4;
      final int r = pixels[o];
      final int g = pixels[o + 1];
      final int b = pixels[o + 2];
      if (!_esPixelFondoMarcador(r, g, b)) return;
      opaque[i] = 0;
      pixels[o + 3] = 0;
      q.add(i);
    }

    for (int x = 0; x < w; x++) {
      trySeed(x, 0);
      trySeed(x, h - 1);
    }
    for (int y = 0; y < h; y++) {
      trySeed(0, y);
      trySeed(w - 1, y);
    }

    while (q.isNotEmpty) {
      final int i = q.removeLast();
      final int x = i % w;
      final int y = i ~/ w;
      const List<List<int>> nb = <List<int>>[
        <int>[1, 0],
        <int>[-1, 0],
        <int>[0, 1],
        <int>[0, -1],
      ];
      for (final List<int> d in nb) {
        final int nx = x + d[0];
        final int ny = y + d[1];
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        final int ni = ny * w + nx;
        if (opaque[ni] == 0) continue;
        final int o = ni * 4;
        if (!_esPixelFondoMarcador(pixels[o], pixels[o + 1], pixels[o + 2])) {
          continue;
        }
        opaque[ni] = 0;
        pixels[o + 3] = 0;
        q.add(ni);
      }
    }

    // Plato blanco bajo el auto (no conectado al borde del PNG).
    for (int i = 0; i < w * h; i++) {
      final int o = i * 4;
      if (pixels[o + 3] == 0) continue;
      if (_esPixelFondoMarcador(pixels[o], pixels[o + 1], pixels[o + 2])) {
        pixels[o + 3] = 0;
      }
    }

    return _imageFromRgba(pixels, w, h);
  }

  static Future<ui.Image> _imageFromRgba(Uint8List pixels, int w, int h) {
    final Completer<ui.Image> completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      w,
      h,
      ui.PixelFormat.rgba8888,
      (ui.Image image) {
        if (!completer.isCompleted) completer.complete(image);
      },
    );
    return completer.future;
  }

  static Future<ui.Image> _trimTransparentBorder(
    ui.Image src, {
    int pad = 2,
  }) async {
    final ByteData? bd = await src.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) return src;
    final int w = src.width;
    final int h = src.height;
    final Uint8List pixels = bd.buffer.asUint8List();
    int minX = w, minY = h, maxX = -1, maxY = -1;
    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        final int a = pixels[(y * w + x) * 4 + 3];
        if (a > 16) {
          if (x < minX) minX = x;
          if (y < minY) minY = y;
          if (x > maxX) maxX = x;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < minX) return src;
    minX = (minX - pad).clamp(0, w - 1);
    minY = (minY - pad).clamp(0, h - 1);
    maxX = (maxX + pad).clamp(0, w - 1);
    maxY = (maxY + pad).clamp(0, h - 1);
    final int cw = maxX - minX + 1;
    final int ch = maxY - minY + 1;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.drawImageRect(
      src,
      Rect.fromLTWH(
        minX.toDouble(),
        minY.toDouble(),
        cw.toDouble(),
        ch.toDouble(),
      ),
      Rect.fromLTWH(0, 0, cw.toDouble(), ch.toDouble()),
      Paint(),
    );
    return recorder.endRecording().toImage(cw, ch);
  }

  static double rotationTaxista(double bearing) =>
      _normalize(bearing + _offsetTaxista);

  static double rotationTaxiCliente(double bearing) =>
      _normalize(bearing + _offsetTaxiCliente);

  /// Bearing entre dos pings GPS (mín. 4 m para evitar jitter parado).
  static double? bearingEntre(LatLng? anterior, LatLng actual,
      {double minMetros = 4}) {
    if (anterior == null) return null;
    final d = Geolocator.distanceBetween(
      anterior.latitude,
      anterior.longitude,
      actual.latitude,
      actual.longitude,
    );
    if (d < minMetros) return null;
    return Geolocator.bearingBetween(
      anterior.latitude,
      anterior.longitude,
      actual.latitude,
      actual.longitude,
    );
  }

  static double resolverBearing({
    required LatLng actual,
    LatLng? anterior,
    double? headingGps,
    List<LatLng>? rutaPolyline,
    double rutaSnapMaxMetros = RaiPolylineBearing.defaultSnapMaxMetros,
    double fallback = 0,
  }) {
    if (rutaPolyline != null && rutaPolyline.length >= 2) {
      final double? deRuta = RaiPolylineBearing.snapBearing(
        polyline: rutaPolyline,
        position: actual,
        maxDistMeters: rutaSnapMaxMetros,
      );
      if (deRuta != null) return deRuta;
    }
    final double? porMovimiento =
        bearingEntre(anterior, actual, minMetros: 3);
    if (porMovimiento != null) return porMovimiento;
    if (headingGps != null && headingGps.isFinite && headingGps >= 0) {
      return headingGps;
    }
    return fallback;
  }

  /// Vista cliente: tu conductor (dorado) vs pool (verde/naranja).
  static BitmapDescriptor? iconoVistaCliente({
    required bool esMiConductor,
    required bool faseRecogida,
    bool ocupado = false,
  }) {
    if (esMiConductor) {
      return _taxiClienteAsignado ?? _taxista;
    }
    return iconoPoolMapa(ocupado: ocupado);
  }

  static BitmapDescriptor? iconoPoolMapa({required bool ocupado}) {
    if (ocupado) return _poolOcupado ?? _taxiCliente;
    return _poolDisponible ?? _taxiCliente;
  }

  static Color tintePoolWeb({required bool ocupado, required bool asignado}) {
    if (asignado) return _tinteAsignado;
    return ocupado ? _tinteOcupado : _tinteDisponible;
  }

  static bool faseRecogidaDesdeEstado(String? estadoBase) {
    if (estadoBase == null || estadoBase.trim().isEmpty) return false;
    final String e = estadoBase.trim().toLowerCase();
    return e == 'aceptado' ||
        e == 'en_camino_pickup' ||
        e == 'encaminopickup';
  }

  static double _normalize(double deg) {
    var d = deg % 360;
    if (d < 0) d += 360;
    return d;
  }

  /// Widget para flutter_map (web): rota el PNG según bearing.
  static Widget imagenTaxista({
    required double bearing,
    double size = 52,
    bool vistaCliente = false,
    bool asignado = false,
    bool ocupado = false,
  }) {
    final double rot = vistaCliente
        ? rotationTaxiCliente(bearing)
        : rotationTaxista(bearing);
    final double drawSize =
        asignado ? size * 1.14 : (ocupado ? size * 0.96 : size);
    final Color accent = vistaCliente
        ? tintePoolWeb(ocupado: ocupado, asignado: asignado)
        : _tinteDisponible;
    return Transform.rotate(
      angle: rot * math.pi / 180,
      child: CustomPaint(
        size: Size(drawSize, drawSize),
        painter: RaiMapVehicleIconPainter(
          accentColor: accent,
          assigned: asignado,
          highlightRing: vistaCliente,
        ),
      ),
    );
  }
}
