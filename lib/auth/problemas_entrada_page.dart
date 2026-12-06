import 'package:flutter/material.dart';

import 'package:flygo_nuevo/auth/seleccion_usuario.dart';
import 'package:flygo_nuevo/widgets/rai_entrada_hero.dart';
import 'package:flygo_nuevo/widgets/rai_login_correo_page.dart';

/// Ayuda de acceso sin revelar si una cuenta existe.
class ProblemasEntradaPage extends StatelessWidget {
  const ProblemasEntradaPage({
    super.key,
    this.entradaRol = 'cliente',
  });

  final String entradaRol;

  String get _rol =>
      entradaRol.trim().toLowerCase() == 'taxista' ? 'taxista' : 'cliente';

  @override
  Widget build(BuildContext context) {
    final c = RaiEntradaColores.de(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Problemas para entrar'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Text(
              'Probá otro método',
              style: c.estiloTitulo,
            ),
            const SizedBox(height: 8),
            const Text(
              'Si no recordás cómo creaste tu cuenta, usá el mismo canal '
              'que usaste la primera vez (Google, SMS o correo). '
              'RAI no muestra si un correo o número ya está registrado.',
              style: TextStyle(height: 1.4, color: Colors.white70),
            ),
            const SizedBox(height: 24),
            _opcion(
              context,
              icon: Icons.g_mobiledata_rounded,
              titulo: 'Entrar con Google',
              subtitulo: 'Cuenta vinculada a Gmail.',
              onTap: () {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => SeleccionUsuario(
                      initialRol: _rol,
                      showBackButton: true,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            _opcion(
              context,
              icon: Icons.sms_outlined,
              titulo: 'Entrar con SMS',
              subtitulo: 'Código al celular dominicano (809, 829, 849).',
              onTap: () {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => SeleccionUsuario(
                      initialRol: _rol,
                      showBackButton: true,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            _opcion(
              context,
              icon: Icons.mail_outline_rounded,
              titulo: 'Entrar con correo',
              subtitulo: 'Si creaste contraseña con correo electrónico.',
              onTap: () {
                RaiLoginCorreoPage.abrir(
                  context,
                  entradaRol: _rol,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  static Widget _opcion(
    BuildContext context, {
    required IconData icon,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(icon, size: 32),
        title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitulo),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}