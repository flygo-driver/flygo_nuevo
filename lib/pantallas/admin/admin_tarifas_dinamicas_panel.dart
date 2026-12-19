import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/servicios/admin_config_service.dart';
import 'package:flygo_nuevo/modelo/tarifas_premium_overrides.dart';
import 'package:flygo_nuevo/servicios/tarifas_dinamicas_config_service.dart';

/// Panel admin: demanda automática (lluvia, pico, tapón) en `config/tarifas_dinamicas`.
class AdminTarifasDinamicasPanel extends StatefulWidget {
  const AdminTarifasDinamicasPanel({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<AdminTarifasDinamicasPanel> createState() =>
      _AdminTarifasDinamicasPanelState();
}

class _AdminTarifasDinamicasPanelState extends State<AdminTarifasDinamicasPanel> {
  final _formKey = GlobalKey<FormState>();
  final _motivoCtrl = TextEditingController();

  bool _cargando = true;
  bool _guardando = false;
  bool _demandaActiva = true;
  bool _avanzado = false;

  late TextEditingController _pctPicoCtrl;
  late TextEditingController _pctLluviaCtrl;
  late TextEditingController _pctTaponCtrl;
  late TextEditingController _pctTaponUmbralCtrl;
  late TextEditingController _pctTaponUmbralUrbanoCtrl;
  late TextEditingController _pctZonaCtrl;
  late TextEditingController _pisoSdqCtrl;
  late TextEditingController _pctPremiumSdqCtrl;
  late TextEditingController _radioSdqKmCtrl;
  late TextEditingController _mmLluviaCtrl;
  late TextEditingController _descFluidoCtrl;
  late TextEditingController _picoMananaIniCtrl;
  late TextEditingController _picoMananaFinCtrl;
  late TextEditingController _picoTardeIniCtrl;
  late TextEditingController _picoTardeFinCtrl;

  @override
  void initState() {
    super.initState();
    _pctPicoCtrl = TextEditingController();
    _pctLluviaCtrl = TextEditingController();
    _pctTaponCtrl = TextEditingController();
    _pctTaponUmbralCtrl = TextEditingController();
    _pctTaponUmbralUrbanoCtrl = TextEditingController();
    _pctZonaCtrl = TextEditingController();
    _pisoSdqCtrl = TextEditingController();
    _pctPremiumSdqCtrl = TextEditingController();
    _radioSdqKmCtrl = TextEditingController();
    _mmLluviaCtrl = TextEditingController();
    _descFluidoCtrl = TextEditingController();
    _picoMananaIniCtrl = TextEditingController();
    _picoMananaFinCtrl = TextEditingController();
    _picoTardeIniCtrl = TextEditingController();
    _picoTardeFinCtrl = TextEditingController();
    _cargar();
  }

  @override
  void dispose() {
    _motivoCtrl.dispose();
    _pctPicoCtrl.dispose();
    _pctLluviaCtrl.dispose();
    _pctTaponCtrl.dispose();
    _pctTaponUmbralCtrl.dispose();
    _pctTaponUmbralUrbanoCtrl.dispose();
    _pctZonaCtrl.dispose();
    _pisoSdqCtrl.dispose();
    _pctPremiumSdqCtrl.dispose();
    _radioSdqKmCtrl.dispose();
    _mmLluviaCtrl.dispose();
    _descFluidoCtrl.dispose();
    _picoMananaIniCtrl.dispose();
    _picoMananaFinCtrl.dispose();
    _picoTardeIniCtrl.dispose();
    _picoTardeFinCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      await TarifasDinamicasConfigService.ensureStarted();
      final snap = await FirebaseFirestore.instance
          .doc(TarifasDinamicasConfigService.docPath)
          .get();
      _aplicarAlFormulario(snap.data());
    } catch (_) {
      _aplicarAlFormulario(null);
    }
    if (mounted) setState(() => _cargando = false);
  }

  void _aplicarAlFormulario(Map<String, dynamic>? data) {
    if (data != null && data.isNotEmpty) {
      TarifasDinamicasConfigService.applyFromFirestore(data);
    }
    _demandaActiva = TarifasDinamicasConfigService.demandaAutomaticaActiva;
    _pctPicoCtrl.text = _fmt(
      TarifasDinamicasConfigService.pctDesdeFactor(
        TarifasDinamicasConfigService.factorHoraPico,
      ),
    );
    _pctLluviaCtrl.text = _fmt(
      TarifasDinamicasConfigService.pctDesdeFactor(
        TarifasDinamicasConfigService.factorLluvia,
      ),
    );
    _pctTaponCtrl.text = _fmt(
      TarifasDinamicasConfigService.pctDesdeFactor(
        TarifasDinamicasConfigService.factorTaponMultiplicativo,
      ),
    );
    _pctTaponUmbralCtrl.text = _fmt(
      TarifasDinamicasConfigService.pctExtraDesdeRatio(
        TarifasDinamicasConfigService.ratioTaponMinimo,
      ),
    );
    _pctTaponUmbralUrbanoCtrl.text = _fmt(
      TarifasDinamicasConfigService.pctExtraDesdeRatio(
        TarifasDinamicasConfigService.ratioTaponMinimoUrbano,
      ),
    );
    _pctZonaCtrl.text = _fmt(
      TarifasDinamicasConfigService.pctDesdeFactor(
        TarifasDinamicasConfigService.factorZonaDificilMalTiempo,
      ),
    );
    _pisoSdqCtrl.text =
        TarifasDinamicasConfigService.pisoAeropuertoSdqCarro.toStringAsFixed(0);
    _pctPremiumSdqCtrl.text = _fmt(
      TarifasDinamicasConfigService.pctDesdeFactor(
        TarifasDinamicasConfigService.factorPremiumSdq,
      ),
    );
    _radioSdqKmCtrl.text = TarifasDinamicasConfigService.radioPremiumSdqKm
        .toStringAsFixed(1);
    _mmLluviaCtrl.text =
        TarifasDinamicasConfigService.precipitacionLluviaMm.toString();
    _descFluidoCtrl.text =
        TarifasDinamicasConfigService.descuentoTraficoFluidoPct.toString();
    _picoMananaIniCtrl.text =
        _minutosAHora(TarifasDinamicasConfigService.picoMananaInicioMin);
    _picoMananaFinCtrl.text =
        _minutosAHora(TarifasDinamicasConfigService.picoMananaFinMin);
    _picoTardeIniCtrl.text =
        _minutosAHora(TarifasDinamicasConfigService.picoTardeInicioMin);
    _picoTardeFinCtrl.text =
        _minutosAHora(TarifasDinamicasConfigService.picoTardeFinMin);
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final motivo = _motivoCtrl.text.trim();
    if (motivo.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe un motivo (mín. 6 caracteres)')),
      );
      return;
    }

    setState(() => _guardando = true);
    try {
      TarifasDinamicasConfigService.demandaAutomaticaActiva = _demandaActiva;
      TarifasDinamicasConfigService.factorHoraPico =
          _factor(_pctPicoCtrl.text);
      TarifasDinamicasConfigService.factorLluvia =
          _factor(_pctLluviaCtrl.text);
      TarifasDinamicasConfigService.factorTaponMultiplicativo =
          _factor(_pctTaponCtrl.text);
      TarifasDinamicasConfigService.ratioTaponMinimo =
          _ratioExtra(_pctTaponUmbralCtrl.text);
      TarifasDinamicasConfigService.ratioTaponMinimoUrbano =
          _ratioExtra(_pctTaponUmbralUrbanoCtrl.text);
      TarifasDinamicasConfigService.factorZonaDificilMalTiempo =
          _factor(_pctZonaCtrl.text);
      TarifasDinamicasConfigService.pisoAeropuertoSdqCarro =
          double.parse(_pisoSdqCtrl.text.trim());
      TarifasDinamicasConfigService.factorPremiumSdq =
          _factor(_pctPremiumSdqCtrl.text);
      TarifasDinamicasConfigService.radioPremiumSdqKm =
          double.parse(_radioSdqKmCtrl.text.trim());
      TarifasPremiumOverrides.radioSdqKm =
          TarifasDinamicasConfigService.radioPremiumSdqKm;
      TarifasDinamicasConfigService.precipitacionLluviaMm =
          double.parse(_mmLluviaCtrl.text.trim());
      TarifasDinamicasConfigService.descuentoTraficoFluidoPct =
          double.parse(_descFluidoCtrl.text.trim());
      TarifasDinamicasConfigService.picoMananaInicioMin =
          _horaAMinutos(_picoMananaIniCtrl.text);
      TarifasDinamicasConfigService.picoMananaFinMin =
          _horaAMinutos(_picoMananaFinCtrl.text);
      TarifasDinamicasConfigService.picoTardeInicioMin =
          _horaAMinutos(_picoTardeIniCtrl.text);
      TarifasDinamicasConfigService.picoTardeFinMin =
          _horaAMinutos(_picoTardeFinCtrl.text);

      await AdminConfigService.updateTarifasDinamicasConfig(
        tarifasDinamicas: TarifasDinamicasConfigService.toFirestoreMap(),
        motivo: motivo,
      );
      _motivoCtrl.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Demanda automática guardada. Aplica en nuevas cotizaciones.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar: $e')),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  String _fmt(double v) => v.toStringAsFixed(1);

  double _factor(String raw) {
    final pct = double.parse(raw.trim().replaceAll(',', '.'));
    return double.parse((1.0 + pct / 100.0).toStringAsFixed(3));
  }

  double _ratioExtra(String raw) {
    final pct = double.parse(raw.trim().replaceAll(',', '.'));
    return double.parse((1.0 + pct / 100.0).toStringAsFixed(3));
  }

  String _minutosAHora(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  int _horaAMinutos(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length != 2) return 0;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }

  Widget _campo({
    required String label,
    required TextEditingController controller,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: TextStyle(color: AdminUi.onCard(context)),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: TextStyle(color: AdminUi.secondary(context)),
          border: const OutlineInputBorder(),
        ),
        validator: (v) {
          if (v == null || v.trim().isEmpty) return 'Requerido';
          if (double.tryParse(v.trim().replaceAll(',', '.')) == null) {
            return 'Número inválido';
          }
          return null;
        },
      ),
    );
  }

  Widget _campoHora({
    required String label,
    required TextEditingController controller,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: controller,
        style: TextStyle(color: AdminUi.onCard(context)),
        decoration: InputDecoration(
          labelText: label,
          hintText: '07:30',
          labelStyle: TextStyle(color: AdminUi.secondary(context)),
          border: const OutlineInputBorder(),
        ),
        validator: (v) {
          if (v == null || !RegExp(r'^\d{1,2}:\d{2}$').hasMatch(v.trim())) {
            return 'Formato HH:MM';
          }
          return null;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: CircularProgressIndicator(color: AdminUi.progressAccent(context)),
        ),
      );
    }

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.blue.shade700, Colors.indigo.shade900],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.cloud_queue, color: Colors.white, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'DEMANDA AUTOMÁTICA\n'
                    'Lluvia, hora pico y tapón según tráfico real. '
                    'Normal = tarifa base; mal tiempo sube solo.',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Card(
            color: AdminUi.card(context),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Demanda automática activa',
                      style: TextStyle(
                        color: AdminUi.onCard(context),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      'OFF = solo tarifa base (sin recargo lluvia/pico/tapón).',
                      style: TextStyle(
                        color: AdminUi.secondary(context),
                        fontSize: 12,
                      ),
                    ),
                    value: _demandaActiva,
                    onChanged: (v) => setState(() => _demandaActiva = v),
                  ),
                  const Divider(),
                  Text(
                    'Recargos (% sobre precio base)',
                    style: TextStyle(
                      color: AdminUi.onCard(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _campo(
                          label: '% Hora pico',
                          controller: _pctPicoCtrl,
                          hint: '10',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _campo(
                          label: '% Lluvia',
                          controller: _pctLluviaCtrl,
                          hint: '14',
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _campo(
                          label: '% Tapón extra',
                          controller: _pctTaponCtrl,
                          hint: '5',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _campo(
                          label: '% Zona difícil',
                          controller: _pctZonaCtrl,
                          hint: '18',
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Umbrales de tráfico (% más lento que libre)',
                    style: TextStyle(
                      color: AdminUi.onCard(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _campo(
                          label: '% mín. tapón urbano',
                          controller: _pctTaponUmbralUrbanoCtrl,
                          hint: '15',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _campo(
                          label: '% mín. tapón general',
                          controller: _pctTaponUmbralCtrl,
                          hint: '20',
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Aeropuerto Las Américas (AILA) — referencia mercado ~1.050 RD\$ '
                    'carro (noche). Piso = mínimo carro; % premium multiplica '
                    'demanda cuando el pin cae en el radio.',
                    style: TextStyle(
                      color: AdminUi.onCard(context).withValues(alpha: 0.85),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _campo(
                          label: 'Piso SDQ carro (RD\$)',
                          controller: _pisoSdqCtrl,
                          hint: '1055',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _campo(
                          label: '% Premium SDQ',
                          controller: _pctPremiumSdqCtrl,
                          hint: '24',
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _campo(
                          label: 'Radio SDQ (km)',
                          controller: _radioSdqKmCtrl,
                          hint: '7.5',
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _campo(
                          label: 'Lluvia desde (mm/h)',
                          controller: _mmLluviaCtrl,
                          hint: '0.3',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _campo(
                          label: '% desc. tráfico fluido',
                          controller: _descFluidoCtrl,
                          hint: '5',
                        ),
                      ),
                    ],
                  ),
                  ExpansionTile(
                    title: Text(
                      'Horas pico (RD)',
                      style: TextStyle(
                        color: AdminUi.onCard(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    initiallyExpanded: _avanzado,
                    onExpansionChanged: (v) => setState(() => _avanzado = v),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _campoHora(
                              label: 'Pico mañana inicio',
                              controller: _picoMananaIniCtrl,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _campoHora(
                              label: 'Pico mañana fin',
                              controller: _picoMananaFinCtrl,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: _campoHora(
                              label: 'Pico tarde inicio',
                              controller: _picoTardeIniCtrl,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _campoHora(
                              label: 'Pico tarde fin',
                              controller: _picoTardeFinCtrl,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _motivoCtrl,
                    style: TextStyle(color: AdminUi.onCard(context)),
                    decoration: InputDecoration(
                      labelText: 'Motivo del cambio (auditoría)',
                      labelStyle: TextStyle(color: AdminUi.secondary(context)),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _guardando ? null : _guardar,
            icon: const Icon(Icons.save),
            label: Text(
              _guardando ? 'Guardando...' : 'Guardar demanda automática',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo.shade700,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 52),
            ),
          ),
        ],
      ),
    );
  }
}
