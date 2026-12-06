import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:flygo_nuevo/auth/conductor_tipo_servicio_state.dart';
import 'package:flygo_nuevo/auth/onboarding_tipo_servicio_conductor.dart';
import 'package:flygo_nuevo/pantallas/taxista/completar_registro_taxista.dart';
import 'package:flygo_nuevo/servicios/organizador_giras_perfil_data.dart';
import 'package:flygo_nuevo/servicios/taxista_registro_perfil_data.dart';
import 'package:flygo_nuevo/utils/vehiculo_solicitado_pool.dart';

/// Bloquea la app taxista si el perfil operativo no está completo (sin huecos).
class TaxistaRegistroGate extends StatelessWidget {
  const TaxistaRegistroGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return child;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('usuarios')
          .doc(uid)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting &&
            !snap.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final data = snap.data?.data() ?? <String, dynamic>{};
        if (ConductorTipoServicioState.necesitaElegirTipoServicio(data)) {
          return const OnboardingTipoServicioConductor();
        }
        if (!TaxistaRegistroPerfilData.taxistaRegistroPerfilCompleto(data)) {
          return const CompletarRegistroTaxista();
        }
        if (_taxistaPoolVehiculosSinTipoVehiculo(data)) {
          return const CompletarRegistroTaxista();
        }
        return child;
      },
    );
  }

  /// Taxi/multiparada/Bola pool: `tipoVehiculo` obligatorio (fail-closed en lista).
  static bool _taxistaPoolVehiculosSinTipoVehiculo(Map<String, dynamic> data) {
    if (OrganizadorGirasPerfilData.esOrganizadorGiras(data)) return false;
    final tipo =
        (data['tipoServicio'] ?? '').toString().trim().toLowerCase();
    if (tipo == 'motor' || tipo == 'turismo' || tipo == 'giras') {
      return false;
    }
    return VehiculoSolicitadoPool.tipoConductorDesdeUsuario(data).isEmpty;
  }
}
