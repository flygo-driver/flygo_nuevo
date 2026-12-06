import 'dart:io';

void main() {
  final path = 'lib/pantallas/cliente/viaje_en_curso_cliente.dart';
  final lines = File(path).readAsLinesSync();
  final out = <String>[];
  var i = 0;
  var replaced = 0;
  while (i < lines.length) {
    if (i + 7 < lines.length &&
        lines[i].trim() == '_buildCodigoVerificacionClienteSection(' &&
        lines[i + 1].trim().startsWith("key: ValueKey('pin_")) {
      final indent = lines[i].substring(0, lines[i].indexOf('_build'));
      out.addAll([
        '${indent}KeyedSubtree(',
        "$indent  key: ValueKey<String>('pin-sheet-\${v.id}-\$codigoVerificacion'),",
        '${indent}  child: _buildCodigoVerificacionClienteSection(',
        '${indent}    codigoVerificacion: codigoVerificacion,',
        '${indent}    codigoVerificado: codigoVerificado,',
        '${indent}    estadoBase: estadoEfectivo,',
        '${indent}    mostrarCodigo: mostrarCodigoCliente,',
        '${indent}    esMotor: v.esMotor,',
        '${indent}  ),',
        '$indent),',
      ]);
      i += 8; // section call through closing ),
      replaced++;
      continue;
    }
    out.add(lines[i]);
    i++;
  }
  File(path).writeAsStringSync('${out.join('\n')}\n');
  stdout.writeln('replaced $replaced block(s)');
}
