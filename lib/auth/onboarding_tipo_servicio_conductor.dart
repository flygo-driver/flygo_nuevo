import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/auth/conductor_onboarding_nav.dart';
import 'package:flygo_nuevo/auth/conductor_tipo_servicio_state.dart';
import 'package:flygo_nuevo/servicios/logout.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';
import 'package:flygo_nuevo/widgets/rai_entrada_hero.dart';

/// Obligatorio para conductores nuevos antes de completar perfil / organizador.
class OnboardingTipoServicioConductor extends StatefulWidget {
  const OnboardingTipoServicioConductor({super.key});

  @override
  State<OnboardingTipoServicioConductor> createState() =>
      _OnboardingTipoServicioConductorState();
}

class _OnboardingTipoServicioConductorState
    extends State<OnboardingTipoServicioConductor> {
  ConductorTipoEleccion? _eleccion;
  bool _guardando = false;

  Future<void> _continuar() async {
    final eleccion = _eleccion;
    if (eleccion == null) {
      _snack('Elige cómo vas a operar en RAI.');
      return;
    }

    final u = FirebaseAuth.instance.currentUser;
    if (u == null) {
      _snack('Sesión expirada. Volvé a entrar.');
      return;
    }

    setState(() => _guardando = true);
    try {
      final patch = ConductorTipoServicioState.patchTrasEleccion(eleccion);
      await FirebaseFirestore.instance.collection('usuarios').doc(u.uid).set(
        {
          ...patch,
          'actualizadoEn': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      if (!mounted) return;
      ConductorOnboardingNav.irAuthCheck(context);
    } catch (e) {
      _snack('No se pudo guardar tu elección. Reintenta.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final c = RaiEntradaColores.de(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _snack('Elegí tu tipo de servicio para continuar como conductor.');
        }
      },
      child: Scaffold(
        appBar: RaiAppBar(
          title: 'Tipo de servicio',
          actions: [
            TextButton(
              onPressed: _guardando ? null : () => cerrarSesion(context),
              child: const Text('Salir'),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(
                '¿Cómo vas a trabajar en RAI?',
                style: c.estiloTitulo,
              ),
              const SizedBox(height: 8),
              Text(
                'Esto define qué viajes y módulos verás. Podés pedir cambio después con soporte.',
                style: c.estiloSubtitulo,
              ),
              const SizedBox(height: 20),
              _tarjeta(
                eleccion: ConductorTipoEleccion.taxi,
                icon: Icons.local_taxi_rounded,
                titulo: 'Taxi / viajes compartidos',
                subtitulo:
                    'Pool de viajes normales y tablero Bola Ahorro intermunicipal.',
                color: const Color(0xFF00C853),
              ),
              const SizedBox(height: 12),
              _tarjeta(
                eleccion: ConductorTipoEleccion.motor,
                icon: Icons.two_wheeler_rounded,
                titulo: 'Motor',
                subtitulo: 'Solo viajes solicitados para motor.',
                color: const Color(0xFF0D9488),
              ),
              const SizedBox(height: 12),
              _tarjeta(
                eleccion: ConductorTipoEleccion.turismo,
                icon: Icons.tour_rounded,
                titulo: 'Turismo',
                subtitulo: 'Viajes turísticos y pool de reservas turismo.',
                color: const Color(0xFF7C3AED),
              ),
              const SizedBox(height: 12),
              _tarjeta(
                eleccion: ConductorTipoEleccion.giraOrganizador,
                icon: Icons.storefront_rounded,
                titulo: 'Gira / organizador',
                subtitulo:
                    'Publicás salidas por cupos; no manejás como taxi en carretera.',
                color: const Color(0xFFF59E0B),
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: _guardando ? null : _continuar,
                child: _guardando
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Continuar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tarjeta({
    required ConductorTipoEleccion eleccion,
    required IconData icon,
    required String titulo,
    required String subtitulo,
    required Color color,
  }) {
    final sel = _eleccion == eleccion;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _guardando ? null : () => setState(() => _eleccion = eleccion),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: sel ? color : Colors.white24,
              width: sel ? 2 : 1,
            ),
            color: sel ? color.withValues(alpha: 0.12) : const Color(0xFF141414),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: sel ? color : Colors.white70, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: sel ? Colors.white : Colors.white.withValues(alpha: 0.92),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitulo,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
              if (sel)
                Icon(Icons.check_circle_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}