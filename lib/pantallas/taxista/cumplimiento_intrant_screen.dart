import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:flygo_nuevo/servicios/intrant_taxista_service.dart';
import 'package:flygo_nuevo/widgets/rai_app_bar.dart';

class CumplimientoIntrantScreen extends StatefulWidget {
  const CumplimientoIntrantScreen({super.key});

  @override
  State<CumplimientoIntrantScreen> createState() =>
      _CumplimientoIntrantScreenState();
}

class _CumplimientoIntrantScreenState extends State<CumplimientoIntrantScreen> {
  final _carnetNumero = TextEditingController();
  final _carnetVenc = TextEditingController();
  final _licNum = TextEditingController();
  final _placa = TextEditingController();
  final _chasis = TextEditingController();
  final _seguroPoliza = TextEditingController();
  final _nombreCedula = TextEditingController();
  bool _cargando = false;
  String? _mensaje;
  bool _bloqueoActivo = false;
  bool _camposHidratados = false;

  @override
  void initState() {
    super.initState();
    _cargarConfig();
  }

  Future<void> _cargarConfig() async {
    try {
      final cfg = await IntrantTaxistaService.getIntrantConfigRemota();
      if (!mounted) return;
      setState(() {
        _bloqueoActivo = cfg['intrantBloqueoActivo'] == true;
      });
    } catch (e) {
      IntrantTaxistaService.logError('INTRANT_CFG', e);
    }
  }

  @override
  void dispose() {
    _carnetNumero.dispose();
    _carnetVenc.dispose();
    _licNum.dispose();
    _placa.dispose();
    _chasis.dispose();
    _seguroPoliza.dispose();
    _nombreCedula.dispose();
    super.dispose();
  }

  void _hydrateFromUser(Map<String, dynamic> u) {
    final carnet = Map<String, dynamic>.from(u['intrantCarnet'] as Map? ?? {});
    final docs = Map<String, dynamic>.from(u['intrantDocumentos'] as Map? ?? {});
    final lic = Map<String, dynamic>.from(docs['licencia'] as Map? ?? {});
    final veh = Map<String, dynamic>.from(u['intrantVehiculo'] as Map? ?? {});
    final seg = Map<String, dynamic>.from(veh['seguro'] as Map? ?? {});
    final cesion =
        Map<String, dynamic>.from(u['intrantCesionCuenta'] as Map? ?? {});

  void fill(TextEditingController c, String v) {
      if (c.text.isEmpty && v.isNotEmpty) c.text = v;
    }

    fill(_carnetNumero, (carnet['numero'] ?? '').toString());
    fill(_carnetVenc, (carnet['fechaVencimiento'] ?? '').toString());
    fill(_licNum, (lic['numero'] ?? '').toString());
    fill(_placa, (veh['placa'] ?? '').toString());
    fill(_chasis, (veh['chasis'] ?? '').toString());
    fill(_seguroPoliza, (seg['poliza'] ?? '').toString());
    fill(_nombreCedula, (cesion['nombreDeclaradoCedula'] ?? u['nombre'] ?? '').toString());
  }

  Future<void> _run(String label, Future<void> Function() fn) async {
    setState(() {
      _cargando = true;
      _mensaje = null;
    });
    try {
      await fn();
      if (mounted) setState(() => _mensaje = '$label: listo');
    } catch (e) {
      if (mounted) setState(() => _mensaje = '$label: $e');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _subirFoto(String tipo) async {
    final picker = ImagePicker();
    final x = await picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1600,
      imageQuality: 82,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    await _run('Subida $tipo', () async {
      await IntrantTaxistaService.subirImagen(tipo: tipo, jpegBytes: bytes);
    });
  }

  Future<void> _guardarTextos() async {
    await _run('Guardar datos', () async {
      await IntrantTaxistaService.guardarDatos(
        intrantCarnet: {
          'numero': _carnetNumero.text.trim(),
          'fechaVencimiento': _carnetVenc.text.trim(),
          'estado': 'vigente',
        },
        intrantDocumentos: {
          'licencia': {'numero': _licNum.text.trim()},
        },
        intrantVehiculo: {
          'placa': _placa.text.trim(),
          'chasis': _chasis.text.trim(),
          'seguro': {'poliza': _seguroPoliza.text.trim()},
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const Scaffold(body: Center(child: Text('Inicia sesión')));
    }

    return Scaffold(
      appBar: const RaiAppBar(
        title: 'Cumplimiento INTRANT',
        showBackWhenCanPop: true,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('usuarios').doc(uid).snapshots(),
        builder: (context, snap) {
          final u = snap.data?.data();
          if (u != null && !_camposHidratados) {
            _hydrateFromUser(u);
            _camposHidratados = true;
          }
          final cumple = IntrantTaxistaService.intrantCumple(u);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_bloqueoActivo)
                Card(
                  color: Colors.red.shade50,
                  child: const ListTile(
                    leading: Icon(Icons.gavel, color: Colors.red),
                    title: Text('Bloqueo INTRANT activo en la plataforma'),
                    subtitle: Text(
                      'Los conductores sin expediente aprobado no pueden aceptar viajes en el pool.',
                    ),
                  ),
                ),
              if (cumple)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.verified, color: Colors.green),
                    title: Text('Expediente INTRANT aprobado'),
                  ),
                ),
              Text(
                IntrantTaxistaService.estadoRevisionLabel(u),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              _section('Carné INTRANT', [
                TextField(
                  controller: _carnetNumero,
                  decoration: const InputDecoration(labelText: 'Número de carné'),
                ),
                TextField(
                  controller: _carnetVenc,
                  decoration: const InputDecoration(
                    labelText: 'Vencimiento (YYYY-MM-DD)',
                  ),
                ),
                _fotoBtn('carnet_intrant', 'Foto carné INTRANT'),
              ]),
              _section('Documentos', [
                _fotoBtn('cedula', 'Foto cédula'),
                TextField(
                  controller: _licNum,
                  decoration: const InputDecoration(labelText: 'Número licencia'),
                ),
                _fotoBtn('licencia', 'Foto licencia'),
                _fotoBtn('antecedentes', 'Antecedentes penales'),
                _fotoBtn('antidoping', 'Antidoping'),
              ]),
              _section('Vehículo', [
                TextField(
                  controller: _placa,
                  decoration: const InputDecoration(labelText: 'Placa'),
                ),
                TextField(
                  controller: _chasis,
                  decoration: const InputDecoration(labelText: 'Chasis'),
                ),
                TextField(
                  controller: _seguroPoliza,
                  decoration: const InputDecoration(labelText: 'Póliza seguro'),
                ),
                _fotoBtn('seguro_vehiculo', 'Foto seguro'),
              ]),
              _section('Verificación identidad (cesión cuenta)', [
                TextField(
                  controller: _nombreCedula,
                  decoration: const InputDecoration(
                    labelText: 'Nombre como en cédula',
                  ),
                ),
                _fotoBtn('selfie_identidad', 'Selfie'),
                _fotoBtn('cedula_identidad', 'Cédula (identidad)'),
                FilledButton(
                  onPressed: _cargando
                      ? null
                      : () => _run('Verificar identidad', () async {
                            await IntrantTaxistaService.verificarIdentidad(
                              nombreDeclaradoCedula: _nombreCedula.text.trim(),
                            );
                          }),
                  child: const Text('Enviar verificación de identidad'),
                ),
              ]),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: _cargando ? null : _guardarTextos,
                child: const Text('Guardar datos escritos'),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _cargando
                    ? null
                    : () => _run('Solicitud revisión', () async {
                          await IntrantTaxistaService.solicitarRevision();
                        }),
                child: const Text('Solicitar revisión administrativa'),
              ),
              if (_mensaje != null) ...[
                const SizedBox(height: 16),
                Text(_mensaje!, style: const TextStyle(fontSize: 13)),
              ],
              if (_cargando) const LinearProgressIndicator(),
            ],
          );
        },
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...children.map((w) => Padding(padding: const EdgeInsets.only(bottom: 8), child: w)),
        ],
      ),
    );
  }

  Widget _fotoBtn(String tipo, String label) {
    return OutlinedButton.icon(
      onPressed: _cargando ? null : () => _subirFoto(tipo),
      icon: const Icon(Icons.photo_camera_outlined),
      label: Text(label),
    );
  }
}