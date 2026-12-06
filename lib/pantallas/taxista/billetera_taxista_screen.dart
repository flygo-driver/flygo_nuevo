import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/design_system/rai_ds_colors.dart';
import 'package:flygo_nuevo/pantallas/taxista/datos_bancarios_screen.dart';
import 'package:flygo_nuevo/config/retiro_billetera_constantes.dart';
import 'package:flygo_nuevo/pantallas/taxista/dialogo_monto_retiro_billetera.dart';
import 'package:flygo_nuevo/servicios/billetera_v2_repo.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';

/// Ganancias con tarjeta (acumulado para retiro). Efectivo va por recarga legacy.
class BilleteraTaxistaScreen extends StatefulWidget {
  const BilleteraTaxistaScreen({super.key, this.taxistaId});

  final String? taxistaId;

  static const String coleccion = 'billeteras_taxistas';

  /// Saldo a favor en `billeteras_taxistas` (compartido con chip AppBar).
  static double saldoAFavorDesdeDoc(Map<String, dynamic>? data) {
    if (data == null) return 0;
    final directo = data['saldoAFavor'];
    if (directo is num && directo.isFinite) {
      return directo.toDouble().clamp(0, double.infinity);
    }
    final legacyTarjeta = data['saldoTarjeta'];
    if (legacyTarjeta is num && legacyTarjeta.isFinite && legacyTarjeta > 0) {
      return legacyTarjeta.toDouble();
    }
    final legacyNeto = data['saldoNetoFinal'];
    if (legacyNeto is num && legacyNeto.isFinite && legacyNeto > 0) {
      return legacyNeto.toDouble();
    }
    return 0;
  }

  /// Misma regla que `datosBancariosCompletosDeUsuario` en Cloud Functions.
  static bool datosBancariosCompletos(Map<String, dynamic>? data) {
    if (data == null) return false;
    if (data['datosBancariosCompletos'] == true) return true;
    final banco = (data['banco'] ?? '').toString().trim();
    final cuenta = (data['numeroCuenta'] ?? '').toString().trim();
    final tipo = (data['tipoCuenta'] ?? '').toString().trim();
    final titular =
        (data['titularCuenta'] ?? data['titular'] ?? '').toString().trim();
    return banco.isNotEmpty &&
        cuenta.isNotEmpty &&
        tipo.isNotEmpty &&
        titular.isNotEmpty;
  }

  @override
  State<BilleteraTaxistaScreen> createState() => _BilleteraTaxistaScreenState();
}

class _BilleteraTaxistaScreenState extends State<BilleteraTaxistaScreen> {
  bool _enviandoRetiro = false;

  /// Saldo devuelto por la callable hasta que el stream de Firestore coincida.
  double? _saldoUiTrasRetiro;

  String get _uid =>
      (widget.taxistaId ?? FirebaseAuth.instance.currentUser?.uid ?? '').trim();

  Future<Map<String, dynamic>?> _leerDatosUsuario() async {
    if (_uid.isEmpty) return null;
    final snap =
        await FirebaseFirestore.instance.collection('usuarios').doc(_uid).get();
    return snap.data();
  }

  Future<void> _transferirAMiBanco(double saldoDisponible) async {
    if (_uid.isEmpty || _enviandoRetiro) return;

    var userData = await _leerDatosUsuario();
    if (!BilleteraTaxistaScreen.datosBancariosCompletos(userData)) {
      if (!mounted) return;
      final continuar = await _mostrarDialogoRequiereDatosBancarios();
      if (continuar != true || !mounted) return;

      final completo = await _irACompletarDatosBancariosYVerificar();
      if (!completo) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Aún faltan datos bancarios. Completalos para poder retirar.',
              ),
            ),
          );
        }
        return;
      }
      userData = await _leerDatosUsuario();
    }

    if (!mounted) return;
    final monto = await _mostrarDialogoMontoRetiro(saldoDisponible);
    if (monto == null || !mounted) return;

    await _ejecutarSolicitudRetiro(monto, saldoVisible: saldoDisponible);
  }

  void _alinearSaldoUiConStream(double saldoStream) {
    final local = _saldoUiTrasRetiro;
    if (local == null) return;
    if ((saldoStream - local).abs() > 0.02) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _saldoUiTrasRetiro == null) return;
      if ((saldoStream - _saldoUiTrasRetiro!).abs() <= 0.02) {
        setState(() => _saldoUiTrasRetiro = null);
      }
    });
  }

  double _saldoVisible(double saldoStream) =>
      _saldoUiTrasRetiro ?? saldoStream;

  Future<bool?> _mostrarDialogoRequiereDatosBancarios() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Datos bancarios requeridos'),
        content: const Text(
          'Para transferir a tu banco necesitás indicar banco, número de '
          'cuenta, tipo de cuenta y titular.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Completar datos'),
          ),
        ],
      ),
    );
  }

  Future<bool> _irACompletarDatosBancariosYVerificar() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const DatosBancariosScreen()),
    );
    if (!mounted) return false;
    final data = await _leerDatosUsuario();
    return BilleteraTaxistaScreen.datosBancariosCompletos(data);
  }

  Future<void> _ofrecerCompletarDatosTrasErrorCallable() async {
    if (!mounted) return;
    final ir = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Datos bancarios incompletos'),
        content: const Text(
          'No pudimos procesar el retiro porque faltan o están incompletos '
          'tus datos bancarios.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ir a configuración'),
          ),
        ],
      ),
    );
    if (ir == true && mounted) {
      await _irACompletarDatosBancariosYVerificar();
    }
  }

  Future<double?> _mostrarDialogoMontoRetiro(double saldoDisponible) {
    return showDialog<double>(
      context: context,
      barrierDismissible: !_enviandoRetiro,
      builder: (_) => DialogoMontoRetiroBilletera(
        saldoDisponible: saldoDisponible,
      ),
    );
  }

  Future<void> _ejecutarSolicitudRetiro(
    double monto, {
    required double saldoVisible,
  }) async {
    setState(() => _enviandoRetiro = true);
    try {
      final nuevoSaldo = await BilleteraV2Repo.solicitarRetiro(
        montoSolicitado: monto,
      );
      if (!mounted) return;
      setState(() => _saldoUiTrasRetiro = nuevoSaldo);
      final neto = RetiroBilleteraConstantes.montoNetoBanco(monto);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Retiro solicitado: recibirás ${FormatosMoneda.rd(neto)} en tu banco. '
            'Nuevo saldo: ${FormatosMoneda.rd(nuevoSaldo)} '
            '(se descontaron ${FormatosMoneda.rd(monto)} de tu billetera).',
          ),
        ),
      );
    } on RetiroBilleteraException catch (e) {
      if (!mounted) return;
      switch (e.kind) {
        case RetiroBilleteraErrorKind.datosBancarios:
          await _ofrecerCompletarDatosTrasErrorCallable();
        case RetiroBilleteraErrorKind.saldoInsuficiente:
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e.message.isNotEmpty
                    ? e.message
                    : 'El monto supera tu saldo disponible para retiro.',
              ),
            ),
          );
        case RetiroBilleteraErrorKind.retiroMinimo:
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e.message.isNotEmpty
                    ? e.message
                    : 'El retiro mínimo es RD\$${RetiroBilleteraConstantes.kRetiroMinimo.toStringAsFixed(0)}.',
              ),
            ),
          );
        case RetiroBilleteraErrorKind.montoInvalido:
        case RetiroBilleteraErrorKind.otro:
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message)),
          );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _enviandoRetiro = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String uid = _uid;
    if (uid.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Inicia sesión para ver tu saldo.')),
      );
    }

    return Scaffold(
      backgroundColor: RaiDsColors.scaffoldBg(context),
      appBar: AppBar(
        title: const Text('Mis ganancias (tarjetas)'),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection(BilleteraTaxistaScreen.coleccion)
            .doc(uid)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(
              child: Text('No se pudo cargar tu saldo. Intenta de nuevo.'),
            );
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data!.data();
          final double saldoStream =
              BilleteraTaxistaScreen.saldoAFavorDesdeDoc(data);
          _alinearSaldoUiConStream(saldoStream);
          final double saldoVisible = _saldoVisible(saldoStream);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            child: _PanelSaldoV2(
              saldo: saldoVisible,
              enviandoRetiro: _enviandoRetiro,
              onTransferir: saldoVisible > 0.004
                  ? () => _transferirAMiBanco(saldoVisible)
                  : null,
            ),
          );
        },
      ),
    );
  }
}

class _PanelSaldoV2 extends StatelessWidget {
  const _PanelSaldoV2({
    required this.saldo,
    required this.enviandoRetiro,
    this.onTransferir,
  });

  final double saldo;
  final bool enviandoRetiro;
  final VoidCallback? onTransferir;

  static const Color _verdeOscuro = Color(0xFF146B3A);
  static const Color _verdeClaro = Color(0xFF1B8A4A);

  @override
  Widget build(BuildContext context) {
    final Color muted = RaiDsColors.textSecondary(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: <Color>[_verdeOscuro, _verdeClaro],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: _verdeOscuro.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: <Widget>[
                const Icon(
                  Icons.credit_card_rounded,
                  color: Colors.white,
                  size: 52,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Tus ganancias con tarjeta',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  FormatosMoneda.rd(saldo),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Dinero de tus viajes pagados con tarjeta. Los retiros se procesan '
            'según el calendario de Rai.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: muted,
              fontSize: 14,
              height: 1.4,
            ),
          ),
          if (saldo > 0.004) ...<Widget>[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed:
                    enviandoRetiro || onTransferir == null ? null : onTransferir,
                child: enviandoRetiro
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Transferir a mi Banco'),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            'Tus viajes en efectivo se cobran automáticamente con tu saldo de recarga.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: muted.withValues(alpha: 0.88),
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
