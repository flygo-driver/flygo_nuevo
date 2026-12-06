import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:flygo_nuevo/pantallas/admin/admin_ui_theme.dart';
import 'package:flygo_nuevo/widgets/admin/evidencia_seguridad_reproductor.dart';
import 'package:flygo_nuevo/widgets/admin_app_bar.dart';
import 'package:flygo_nuevo/widgets/admin_drawer.dart';

class AdminEvidenciasScreen extends StatefulWidget {
  const AdminEvidenciasScreen({super.key});

  @override
  State<AdminEvidenciasScreen> createState() => _AdminEvidenciasScreenState();
}

class _AdminEvidenciasScreenState extends State<AdminEvidenciasScreen> {
  final Map<String, String> _nombresCache = {};

  Future<String> _nombreUsuario(String? uid) async {
    final id = (uid ?? '').trim();
    if (id.isEmpty) return '—';
    if (_nombresCache.containsKey(id)) return _nombresCache[id]!;

    final snap = await FirebaseFirestore.instance
        .collection('usuarios')
        .doc(id)
        .get();
    final d = snap.data();
    final nombre = [
      d?['nombre'],
      d?['displayName'],
      d?['nombreCompleto'],
    ]
        .map((e) => (e ?? '').toString().trim())
        .firstWhere((s) => s.isNotEmpty, orElse: () => '');
    final out = nombre.isNotEmpty ? nombre : id;
    _nombresCache[id] = out;
    return out;
  }

  Future<void> _verVideo(Map<String, dynamic> data) async {
    final url = (data['urlVideo'] ?? '').toString();
    final path = (data['storagePath'] ?? '').toString();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AdminUi.dialogSurface(ctx),
        title: Text('Video evidencia', style: TextStyle(color: AdminUi.onCard(ctx))),
        content: SizedBox(
          width: 320,
          child: EvidenciaSeguridadReproductor(
            urlVideo: url,
            storagePath: path.isNotEmpty ? path : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  String _formatFecha(dynamic ts) {
    if (ts is Timestamp) {
      return DateFormat('dd/MM/yyyy HH:mm').format(ts.toDate());
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AdminAppBar(title: 'Evidencias de seguridad'),
      drawer: const AdminDrawer(),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('reportes_seguridad')
            .orderBy('fecha', descending: true)
            .limit(100)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Error: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No hay evidencias registradas.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final data = docs[i].data();
              final clienteId = (data['clienteId'] ?? '').toString();
              final taxistaId = (data['taxistaId'] ?? '').toString();
              final estado = (data['estado'] ?? 'pendiente').toString();

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _formatFecha(data['fecha']),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      FutureBuilder<String>(
                        future: _nombreUsuario(clienteId),
                        builder: (c, s) => Text(
                          'Cliente: ${s.data ?? '…'}',
                        ),
                      ),
                      FutureBuilder<String>(
                        future: _nombreUsuario(taxistaId),
                        builder: (c, s) => Text(
                          'Taxista: ${s.data ?? '…'}',
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('Estado: $estado'),
                      Text(
                        'Viaje: ${(data['viajeId'] ?? '').toString()}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: () => _verVideo(data),
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('Ver video'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
