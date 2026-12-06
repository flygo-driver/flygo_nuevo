import 'dart:io';

void main() {
  final lines = File('lib/pantallas/cliente/viaje_en_curso_cliente.dart')
      .readAsLinesSync();
  for (var i = 4514; i < 4524; i++) {
    stdout.writeln('${i + 1}: ${lines[i]}');
  }
}
