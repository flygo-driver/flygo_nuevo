import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'conciliacion_banco_repo.dart';

/// Error legible al parsear o validar un extracto Popular (CSV).
class ConciliacionCsvParseException implements Exception {
  ConciliacionCsvParseException(this.message);
  final String message;

  @override
  String toString() => message;
}

typedef ConciliacionUploadProgress = void Function(int done, int total, String label);

/// Parseo local del CSV Banco Popular y envío vía callable [importarExtractoPopular].
class ConciliacionUploadService {
  ConciliacionUploadService._();

  static const int maxFilasPorImport = 500;

  static final RegExp _headerFecha = RegExp(
    r'^(fecha|date|fecha[\s_]?valor|fecha valor)$',
  );
  static final RegExp _headerCredito = RegExp(
    r'^(credito|creditos|credit|abono|cr[eé]dito|cr[eé]ditos)$',
  );
  static final RegExp _headerDebito = RegExp(
    r'^(debito|debitos|debit|cargo|d[eé]bito|d[eé]bitos)$',
  );
  static final RegExp _headerMonto = RegExp(
    r'^(monto|montord|amount|valor|importe)$',
  );

  /// Abre selector de archivo `.csv` / `.txt`.
  static Future<PlatformFile?> pickCsvFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    return result.files.single;
  }

  static String readCsvFromPlatformFile(PlatformFile file) {
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw ConciliacionCsvParseException(
        'No se pudo leer el archivo. Vuelve a elegirlo.',
      );
    }
    try {
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return latin1.decode(bytes);
    }
  }

  /// Procesa CSV → filas para la CF (solo créditos / abonos).
  static ({
    List<Map<String, dynamic>> filas,
    int debitosOmitidos,
    int filasVaciasOmitidas,
  }) parseExtractoPopularCsv(
    String csv, {
    ConciliacionUploadProgress? onProgress,
  }) {
    final trimmed = csv.trim();
    if (trimmed.isEmpty) {
      throw ConciliacionCsvParseException('El archivo está vacío.');
    }

    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2) {
      throw ConciliacionCsvParseException(
        'CSV inválido: necesitás encabezados y al menos una fila de datos.',
      );
    }

    final sep = lines.first.contains(';') ? ';' : ',';
    final headers = _parseCsvLine(lines.first, sep).map(_normalizeHeader).toList();

    if (!_headersTienenFechaYMonto(headers)) {
      throw ConciliacionCsvParseException(
        'Faltan columnas obligatorias. El CSV debe incluir '
        '«fecha» y «crédito»/«monto» (o débito y crédito separados). '
        'Encabezados detectados: ${headers.join(', ')}',
      );
    }

    final filas = <Map<String, dynamic>>[];
    var debitosOmitidos = 0;
    var vaciasOmitidas = 0;
    final dataLineCount = lines.length - 1;

    for (var i = 1; i < lines.length; i++) {
      onProgress?.call(
        i - 1,
        dataLineCount,
        'Analizando fila $i de $dataLineCount…',
      );

      final cols = _parseCsvLine(lines[i], sep);
      final row = <String, String>{};
      for (var c = 0; c < headers.length && c < cols.length; c++) {
        if (headers[c].isEmpty) continue;
        row[headers[c]] = cols[c];
      }

      final creditDecision = _resolverMontoCredito(row);
      switch (creditDecision.kind) {
        case _FilaCreditoKind.vacia:
          vaciasOmitidas++;
          continue;
        case _FilaCreditoKind.soloDebito:
          debitosOmitidos++;
          continue;
        case _FilaCreditoKind.credito:
          filas.add(_filaParaCallable(row, creditDecision.montoTexto!));
      }
    }

    onProgress?.call(dataLineCount, dataLineCount, 'Listo para importar…');

    if (filas.isEmpty) {
      throw ConciliacionCsvParseException(
        'No hay abonos (créditos) para importar. '
        'Débitos omitidos: $debitosOmitidos.',
      );
    }
    if (filas.length > maxFilasPorImport) {
      throw ConciliacionCsvParseException(
        'El extracto tiene ${filas.length} abonos; el máximo por importación '
        'es $maxFilasPorImport. Dividí el rango de fechas y subí en partes.',
      );
    }

    return (
      filas: filas,
      debitosOmitidos: debitosOmitidos,
      filasVaciasOmitidas: vaciasOmitidas,
    );
  }

  /// Sube filas ya parseadas y opcionalmente ejecuta propuestas automáticas.
  static Future<ConciliacionUploadOutcome> importarCsvTexto({
    required String csv,
    String cuentaRaiUltimos4 = '',
    bool proponerAutomaticasDespues = true,
    ConciliacionUploadProgress? onProgress,
  }) async {
    final parsed = parseExtractoPopularCsv(csv, onProgress: onProgress);
    onProgress?.call(0, 1, 'Enviando a conciliación…');
    final importRes = await ConciliacionBancoRepo.importarExtractoFilas(
      filas: parsed.filas,
      cuentaRaiUltimos4: cuentaRaiUltimos4,
    );
    onProgress?.call(1, 1, 'Importación completa');

    Map<String, dynamic>? proponerRes;
    if (proponerAutomaticasDespues) {
      try {
        proponerRes = await ConciliacionBancoRepo.proponerAutomaticas(limit: 50);
      } catch (e, st) {
        debugPrint('proponerAutomaticas tras import: $e\n$st');
      }
    }

    return ConciliacionUploadOutcome(
      importRes: importRes,
      proponerRes: proponerRes,
      debitosOmitidos: parsed.debitosOmitidos,
      filasVaciasOmitidas: parsed.filasVaciasOmitidas,
      filasEnviadas: parsed.filas.length,
    );
  }

  static Future<ConciliacionUploadOutcome> importarDesdeArchivo({
    required PlatformFile file,
    String cuentaRaiUltimos4 = '',
    bool proponerAutomaticasDespues = true,
    ConciliacionUploadProgress? onProgress,
  }) {
    final csv = readCsvFromPlatformFile(file);
    return importarCsvTexto(
      csv: csv,
      cuentaRaiUltimos4: cuentaRaiUltimos4,
      proponerAutomaticasDespues: proponerAutomaticasDespues,
      onProgress: onProgress,
    );
  }

  static String mensajeExitoSnackBar(ConciliacionUploadOutcome outcome) {
    final creados = outcome.importRes['creados'] ?? 0;
    final omitidos = outcome.importRes['omitidos'] ?? 0;
    final invalidos = outcome.importRes['invalidos'] ?? 0;
    final buf = StringBuffer(
      'Extracto procesado. $creados movimientos creados',
    );
    if (omitidos != 0) buf.write(', $omitidos omitidos (duplicados)');
    if (invalidos != 0) buf.write(', $invalidos inválidos');
    if (outcome.debitosOmitidos > 0) {
      buf.write(' · ${outcome.debitosOmitidos} débitos no importados');
    }
    buf.write('. Revisá las propuestas de conciliación.');

    final conc = outcome.proponerRes;
    if (conc != null && conc['omitido'] != true) {
      final confirmadas = conc['confirmadas'] ?? 0;
      final propuestas = conc['propuestas'] ?? 0;
      buf.write(
        ' Auto: $confirmadas verificadas, $propuestas propuestas pendientes.',
      );
    }
    return buf.toString();
  }

  static List<String> _parseCsvLine(String line, String sep) {
    return line
        .split(sep)
        .map((c) => c.trim().replaceAll(RegExp(r'^"|"$'), ''))
        .toList();
  }

  static String _normalizeHeader(String raw) {
    var h = raw.trim().toLowerCase();
    h = h.replaceAll(RegExp(r'\s+'), ' ');
    const replacements = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ñ': 'n',
    };
    for (final e in replacements.entries) {
      h = h.replaceAll(e.key, e.value);
    }
    return h;
  }

  static bool _headersTienenFechaYMonto(List<String> headers) {
    final tieneFecha = headers.any((h) => _headerFecha.hasMatch(h));
    final tieneCreditoOMonto = headers.any(
      (h) => _headerCredito.hasMatch(h) || _headerMonto.hasMatch(h),
    );
    return tieneFecha && tieneCreditoOMonto;
  }

  static String? _pick(Map<String, String> row, List<String> keys) {
    for (final k in keys) {
      final v = row[k];
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  static double _parseMontoNum(String raw) {
    var s = raw.trim().replaceAll(RegExp(r'[^\d.,-]'), '');
    if (s.isEmpty) return 0;
    final lastComma = s.lastIndexOf(',');
    final lastDot = s.lastIndexOf('.');
    if (lastComma > lastDot) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (lastDot > lastComma) {
      s = s.replaceAll(',', '');
    } else {
      s = s.replaceAll(',', '');
    }
    final n = double.tryParse(s);
    if (n == null || !n.isFinite) return 0;
    return n.abs();
  }

  static _FilaCreditoDecision _resolverMontoCredito(Map<String, String> row) {
    String? creditoRaw;
    String? debitoRaw;
    String? montoRaw;

    for (final e in row.entries) {
      final h = e.key;
      if (_headerCredito.hasMatch(h)) creditoRaw ??= e.value;
      if (_headerDebito.hasMatch(h)) debitoRaw ??= e.value;
      if (_headerMonto.hasMatch(h)) montoRaw ??= e.value;
    }

    final creditoN = creditoRaw != null ? _parseMontoNum(creditoRaw) : 0;
    final debitoN = debitoRaw != null ? _parseMontoNum(debitoRaw) : 0;
    final montoN = montoRaw != null ? _parseMontoNum(montoRaw) : 0;

    if (creditoN > 0) {
      return _FilaCreditoDecision(
        kind: _FilaCreditoKind.credito,
        montoTexto: creditoRaw ?? creditoN.toString(),
      );
    }

    final tieneColCredito = row.keys.any((h) => _headerCredito.hasMatch(h));
    final tieneColDebito = row.keys.any((h) => _headerDebito.hasMatch(h));

    if (tieneColCredito || tieneColDebito) {
      if (debitoN > 0 && creditoN <= 0) {
        return const _FilaCreditoDecision(kind: _FilaCreditoKind.soloDebito);
      }
      if (creditoN <= 0 && debitoN <= 0 && !_filaTieneDatosUtiles(row)) {
        return const _FilaCreditoDecision(kind: _FilaCreditoKind.vacia);
      }
    }

    if (montoN > 0) {
      return _FilaCreditoDecision(
        kind: _FilaCreditoKind.credito,
        montoTexto: montoRaw ?? montoN.toString(),
      );
    }

    if (!_filaTieneDatosUtiles(row)) {
      return const _FilaCreditoDecision(kind: _FilaCreditoKind.vacia);
    }
    return const _FilaCreditoDecision(kind: _FilaCreditoKind.soloDebito);
  }

  static bool _filaTieneDatosUtiles(Map<String, String> row) {
    final fecha = _pick(row, const [
      'fecha',
      'fecha_valor',
      'fecha valor',
      'date',
    ]);
    final desc = _pick(row, const [
      'descripcion',
      'concepto',
      'detalle',
      'memo',
    ]);
    return (fecha != null && fecha.isNotEmpty) ||
        (desc != null && desc.isNotEmpty);
  }

  static Map<String, dynamic> _filaParaCallable(
    Map<String, String> row,
    String montoTexto,
  ) {
    return <String, dynamic>{
      if (_pick(row, const ['fecha', 'fecha_valor', 'fecha valor', 'date']) !=
          null)
        'fecha': _pick(row, const [
          'fecha',
          'fecha_valor',
          'fecha valor',
          'date',
        ]),
      'monto': montoTexto,
      if (_pick(row, const [
            'referencia',
            'ref',
            'referencia_banco',
            'numero referencia',
          ]) !=
          null)
        'referencia': _pick(row, const [
          'referencia',
          'ref',
          'referencia_banco',
          'numero referencia',
        ]),
      if (_pick(row, const ['descripcion', 'concepto', 'detalle', 'memo']) !=
          null)
        'descripcion': _pick(row, const [
          'descripcion',
          'concepto',
          'detalle',
          'memo',
        ]),
      if (_pick(row, const [
            'bancotransaccionid',
            'transaccion_id',
            'id_transaccion',
            'txn_id',
            'id_movimiento',
            'referencia unica',
          ]) !=
          null)
        'bancoTransaccionId': _pick(row, const [
          'bancotransaccionid',
          'transaccion_id',
          'id_transaccion',
          'txn_id',
          'id_movimiento',
          'referencia unica',
        ]),
    };
  }
}

class ConciliacionUploadOutcome {
  ConciliacionUploadOutcome({
    required this.importRes,
    required this.debitosOmitidos,
    required this.filasVaciasOmitidas,
    required this.filasEnviadas,
    this.proponerRes,
  });

  final Map<String, dynamic> importRes;
  final Map<String, dynamic>? proponerRes;
  final int debitosOmitidos;
  final int filasVaciasOmitidas;
  final int filasEnviadas;
}

enum _FilaCreditoKind { credito, soloDebito, vacia }

class _FilaCreditoDecision {
  const _FilaCreditoDecision({required this.kind, this.montoTexto});

  final _FilaCreditoKind kind;
  final String? montoTexto;
}