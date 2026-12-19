import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/config/soporte_config.dart';
import 'package:flygo_nuevo/servicios/soporte_service.dart';
import 'package:flygo_nuevo/utils/navegacion_salida_app.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';

class SoporteScreen extends StatefulWidget {
  const SoporteScreen({super.key});

  @override
  State<SoporteScreen> createState() => _SoporteScreenState();
}

class _SoporteScreenState extends State<SoporteScreen> {
  final _problemaCtrl = TextEditingController();
  String _rol = 'cliente';
  String _uid = '';

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _uid = user?.uid ?? '';
    _cargarRol();
  }

  Future<void> _cargarRol() async {
    final uid = _uid;
    if (uid.isEmpty) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uid)
          .get();
      final rol = (snap.data()?['rol'] ?? '').toString().trim().toLowerCase();
      if (!mounted) return;
      if (rol.isNotEmpty) {
        setState(() => _rol = rol);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _problemaCtrl.dispose();
    super.dispose();
  }

  String get _problema => _problemaCtrl.text;

  String _mensajeCompleto() => SoporteService.generarMensajeSoporte(
        userId: _uid,
        rol: _rol,
        problema: _problema,
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF121212) : cs.surfaceContainerHighest;
    final border = isDark ? Colors.white12 : cs.outlineVariant;

    return FlygoSalidaSegura(
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: const RaiAppBar(
          title: 'Soporte y ayuda',
          showBackWhenCanPop: true,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              SoporteConfig.horarioAtencion,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              SoporteConfig.tiempoRespuesta,
              style: TextStyle(
                color: cs.primary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _problemaCtrl,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'Describe tu problema (opcional)',
                hintText: 'Ej.: no puedo confirmar el viaje, error de pago…',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 20),
            _ctaButton(
              context,
              label: 'WhatsApp',
              subtitle: SoporteConfig.soporteTelefonoVisible,
              icon: Icons.chat,
              color: const Color(0xFF25D366),
              onPressed: () => SoporteService.abrirWhatsApp(
                mensaje: _mensajeCompleto(),
                context: context,
              ),
            ),
            const SizedBox(height: 10),
            _ctaButton(
              context,
              label: 'Email',
              subtitle: SoporteConfig.soporteEmail,
              icon: Icons.email_outlined,
              color: cs.primary,
              onPressed: () => SoporteService.abrirEmail(
                asunto: SoporteService.generarAsuntoEmail(
                  rol: _rol,
                  userId: _uid,
                ),
                cuerpo: _mensajeCompleto(),
                context: context,
              ),
            ),
            const SizedBox(height: 10),
            _ctaButton(
              context,
              label: 'Llamar',
              subtitle: SoporteConfig.soporteTelefonoVisible,
              icon: Icons.call_outlined,
              color: const Color(0xFF2563EB),
              onPressed: () => SoporteService.abrirLlamada(context: context),
            ),
            const SizedBox(height: 24),
            Text(
              'Preguntas frecuentes',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            _faqSection(
              context,
              title: 'Cliente (pasajero)',
              cardBg: cardBg,
              border: border,
              items: const [
                _FaqData(
                  '¿Cómo pido un viaje?',
                  'En Inicio elige el servicio, indica origen y destino, revisa el precio y confirma.',
                ),
                _FaqData(
                  '¿Cómo pago?',
                  'Puedes pagar en efectivo o según las opciones que muestre el viaje. '
                  'Si hay un cobro con tarjeta pendiente, revisa Mis pagos en Cuenta.',
                ),
                _FaqData(
                  '¿Dónde veo mi viaje activo?',
                  'La app abre automáticamente la pantalla de viaje en curso cuando hay un viaje activo.',
                ),
              ],
            ),
            const SizedBox(height: 12),
            _faqSection(
              context,
              title: 'Conductor',
              cardBg: cardBg,
              border: border,
              items: const [
                _FaqData(
                  '¿Cómo acepto viajes?',
                  'Activa tu disponibilidad y revisa el pool en Inicio. Toca Aceptar en un viaje disponible.',
                ),
                _FaqData(
                  '¿Documentos o INTRANT?',
                  'Completa documentos en Cuenta si te lo indica la app. El expediente INTRANT se gestiona desde el banner en el pool.',
                ),
                _FaqData(
                  '¿Pagos y comisiones?',
                  'Revisa Mis pagos y billetera en Cuenta. Si ves bloqueo, sigue las instrucciones en pantalla o escríbenos.',
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (_uid.isNotEmpty)
              Text(
                'Tu UID: $_uid · Rol: $_rol',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }

  Widget _ctaButton(
    BuildContext context, {
    required String label,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white70),
          ],
        ),
      ),
    );
  }

  Widget _faqSection(
    BuildContext context, {
    required String title,
    required Color cardBg,
    required Color border,
    required List<_FaqData> items,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final item in items) _FaqTile(item: item),
        ],
      ),
    );
  }
}

class _FaqData {
  const _FaqData(this.pregunta, this.respuesta);
  final String pregunta;
  final String respuesta;
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.item});
  final _FaqData item;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        item.pregunta,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              item.respuesta,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ),
      ],
    );
  }
}