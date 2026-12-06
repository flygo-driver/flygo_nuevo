import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flygo_nuevo/servicios/giras_cupos_cliente_alerts.dart';
import 'package:flygo_nuevo/servicios/pool_repo.dart';
import 'package:flygo_nuevo/servicios/pool_share_link.dart';
import 'package:flygo_nuevo/utils/hora_am_pm.dart';
import 'package:flygo_nuevo/utils/telefono_viaje.dart';
import 'package:flygo_nuevo/utils/pool_gira_banner_urls.dart';
import 'package:flygo_nuevo/utils/pool_categoria_catalogo.dart';
import 'package:flygo_nuevo/utils/pool_recaudo_central.dart';
import 'package:flygo_nuevo/widgets/pool_promo_media.dart';
import 'package:share_plus/share_plus.dart';
import 'pools_cliente_detalle.dart';
import 'pools_cliente_mis_giras.dart';

class PoolsClienteLista extends StatefulWidget {
  final String tipo; // "todos" | "consular" | "tour" | "excursion"
  const PoolsClienteLista({super.key, this.tipo = 'todos'});

  @override
  State<PoolsClienteLista> createState() => _PoolsClienteListaState();
}

class _PoolsClienteListaState extends State<PoolsClienteLista> {
  final _towns = const [
    'Todos',
    'Santo Domingo',
    'Santiago',
    'La Romana',
    'Higüey',
    'San Pedro',
    'San Cristóbal'
  ];
  String _origenTown = 'Todos';
  late String _tipoFiltro;
  final _servicioCtrl = TextEditingController();
  String _filtroTexto = '';

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subAlertasGiras;
  QuerySnapshot<Map<String, dynamic>>? _ultimoSnapCatalogo;
  bool _ignorarPrimeraEmisionAlertas = true;
  bool _welcomeAlertasEstaVisita = false;

  @override
  void initState() {
    super.initState();
    _tipoFiltro =
        widget.tipo.trim().isEmpty ? 'todos' : widget.tipo.trim().toLowerCase();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _arrancarAlertasGiras();
    });
  }

  @override
  void dispose() {
    _subAlertasGiras?.cancel();
    _servicioCtrl.dispose();
    super.dispose();
  }

  void _arrancarAlertasGiras() {
    _subAlertasGiras?.cancel();
    _ignorarPrimeraEmisionAlertas = true;
    _subAlertasGiras = PoolRepo.streamPoolsCliente(
      tipo: _tipoFiltro,
      origenTown: _origenTown,
    ).listen((snap) {
      _ultimoSnapCatalogo = snap;
      final bool esPrimera = _ignorarPrimeraEmisionAlertas;
      if (esPrimera) _ignorarPrimeraEmisionAlertas = false;
      unawaited(_procesarAlertasGirasCatalogo(esPrimeraEmisionSuscripcion: esPrimera));
    });
  }

  Future<void> _procesarAlertasGirasCatalogo({
    required bool esPrimeraEmisionSuscripcion,
  }) async {
    if (!mounted) return;
    final snap = _ultimoSnapCatalogo;
    if (snap == null) return;
    final docs = _filtrarDocsCatalogo(snap);
    await GirasCuposClienteAlerts.I.handleCatalogUpdate(
      docs: docs,
      esPrimeraEmisionSuscripcion: esPrimeraEmisionSuscripcion,
      welcomeYaEnEstaVisita: _welcomeAlertasEstaVisita,
      onWelcomePlayed: () {
        if (mounted) setState(() => _welcomeAlertasEstaVisita = true);
      },
    );
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filtrarDocsCatalogo(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) {
    final now = DateTime.now();
    final docs = snap.docs.where((e) {
      final d = e.data();
      final fecha = _fechaSalida(d);
      return _matchesServicio(d) &&
          _matchesTipo(d) &&
          _isEstadoVisible((d['estado'] ?? '').toString()) &&
          fecha.isAfter(now.subtract(const Duration(minutes: 5)));
    }).toList()
      ..sort(_sortByAgencyAndDate);
    return docs;
  }

  Color _tipoColor(Map<String, dynamic> d) {
    final chips = PoolCategoriaCatalogo.chipsParaPool(d);
    if (chips.contains('consular')) return Colors.cyanAccent;
    if (chips.contains('excursion')) return Colors.orangeAccent;
    if (chips.contains('tour')) return Colors.deepPurpleAccent;
    if (chips.contains('grupal')) return Colors.tealAccent;
    final tipo = (d['tipo'] ?? '').toString().trim().toLowerCase();
    switch (tipo) {
      case 'tour':
        return Colors.deepPurpleAccent;
      case 'excursion':
        return Colors.orangeAccent;
      case 'grupal':
      case 'grupales':
        return Colors.tealAccent;
      case 'consular':
      case 'consulares':
        return Colors.cyanAccent;
      default:
        return Colors.blueAccent;
    }
  }

  bool _matchesServicio(Map<String, dynamic> d) {
    final q = _filtroTexto.trim().toLowerCase();
    if (q.isEmpty) return true;
    final tipo = (d['tipo'] ?? '').toString().toLowerCase();
    final badge = (d['servicioBadge'] ?? '').toString().toLowerCase();
    final agencia = (d['agenciaNombre'] ?? '').toString().toLowerCase();
    final destino = (d['destino'] ?? '').toString().toLowerCase();
    return tipo.contains(q) ||
        badge.contains(q) ||
        agencia.contains(q) ||
        destino.contains(q);
  }

  bool _isEstadoVisible(String raw) {
    if (PoolRepo.giraEstadoOcultoEnListados(raw)) return false;
    final s = raw.trim().toLowerCase();
    // Incluye lleno: sigue visible hasta que el chofer inicie (en_ruta); entonces sale del catálogo.
    return s == 'abierto' ||
        s == 'preconfirmado' ||
        s == 'confirmado' ||
        s == 'lleno' ||
        s == 'activo' ||
        s == 'disponible' ||
        s == 'buscando';
  }

  bool _matchesTipo(Map<String, dynamic> d) {
    return PoolCategoriaCatalogo.matchesFiltro(d, _tipoFiltro);
  }

  String _mensajeCatalogoVacio() {
    final f = _tipoFiltro.trim().toLowerCase();
    if (f.isNotEmpty && f != 'todos') {
      return 'No hay salidas ${f.toUpperCase()} disponibles ahora.';
    }
    if (_origenTown.trim().isNotEmpty && _origenTown != 'Todos') {
      return 'No hay salidas próximas desde $_origenTown.';
    }
    return 'No hay salidas próximas en este momento.';
  }

  DateTime _fechaSalida(Map<String, dynamic> d) {
    final raw = d['fechaSalida'] ?? d['fecha'] ?? d['fechaHora'];
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  List<String> _paradasOrdenadas(Map<String, dynamic> d) {
    final raw = (d['pickupPoints'] is List)
        ? List<String>.from(d['pickupPoints'] as List)
        : <String>[];
    final out = <String>[];
    for (final p in raw) {
      final t = p.trim();
      if (t.isEmpty) continue;
      if (!out.contains(t)) out.add(t);
    }
    return out;
  }

  String _buildPromoTexto({
    required Map<String, dynamic> d,
    required DateTime fecha,
    required int left,
    required double precioTotalPorSeat,
    required List<String> paradas,
    required String poolId,
  }) {
    final origen = (d['origenTown'] ?? '').toString().trim();
    final destino = (d['destino'] ?? '').toString().trim();
    final agencia = (d['agenciaNombre'] ?? '').toString().trim();
    final taxista = (d['taxistaNombre'] ?? '').toString().trim();
    final badge = (d['servicioBadge'] ?? d['tipo'] ?? 'Salida').toString().trim();
    final owner = agencia.isNotEmpty
        ? agencia
        : (taxista.isNotEmpty ? taxista : 'RAI Driver');
    final fechaTxt = fmtFechaHoraAmPm(fecha, sep: '•');
    final tipo = (d['tipo'] ?? '').toString().trim().toLowerCase();
    final esGrupal =
        tipo == 'grupal' || tipo == 'grupales' || tipo.contains('grupal');
    final sentido = (d['sentido'] ?? '').toString().trim().toLowerCase();
    final regresoRaw = d['fechaVuelta'];
    DateTime? regreso;
    if (regresoRaw is Timestamp) regreso = regresoRaw.toDate();
    if (regresoRaw is DateTime) regreso = regresoRaw;
    final regresoTxt = regreso != null
        ? '\nRegreso: ${fmtFechaHoraAmPm(regreso, sep: '•')}'
        : (sentido == 'ida_y_vuelta' ? '\nIda y vuelta incluida' : '');
    final viajeTxt = esGrupal
        ? 'Viaje grupal ida y vuelta'
        : 'Paradas: ${paradas.isEmpty ? 'Sin paradas publicadas' : paradas.join(' | ')}';
    final hashtags = esGrupal
        ? '#RAIDriver #ViajeGrupal #Transporte #Cupos'
        : '#RAIDriver #Giras #Tours #Excursiones #ViajesPorCupos';
    final contacto = telefonoLineaContactoPromoGira(
      (d['choferTelefono'] ?? '').toString(),
      (d['choferWhatsApp'] ?? '').toString(),
    );
    final base = '''
${badge.toUpperCase()}
Organiza: $owner
Ruta: $origen -> $destino
Salida: $fechaTxt$regresoTxt
Precio por asiento: RD\$ ${precioTotalPorSeat.toStringAsFixed(0)}
Cupos disponibles: $left
$viajeTxt
${contacto.isNotEmpty ? '\n$contacto' : ''}

Reserva en RAI Driver: giras, excursiones y viajes en grupo por cupos.
$hashtags
'''
        .trim();
    return '$base${PoolShareLink.shareFooter(poolId)}';
  }

  Future<void> _contactarOperadorWhatsApp({
    required Map<String, dynamic> d,
    required String origen,
    required String destino,
  }) async {
    final contacto = telefonoChoferGiraWhatsApp(
      (d['choferTelefono'] ?? '').toString(),
      (d['choferWhatsApp'] ?? '').toString(),
    );
    if (!telefonoContactoValidoRd(contacto)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('WhatsApp del operador no disponible.')),
      );
      return;
    }
    final ok = await telefonoAbrirWhatsApp(
      contacto,
      mensaje:
          'Hola, vi su salida ($origen → $destino) en RAI y quiero información.',
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir WhatsApp.')),
      );
    }
  }

  int _sortByAgencyAndDate(
    QueryDocumentSnapshot<Map<String, dynamic>> a,
    QueryDocumentSnapshot<Map<String, dynamic>> b,
  ) {
    final ad = a.data();
    final bd = b.data();
    int estadoRank(String raw) {
      final s = raw.trim().toLowerCase();
      if (s == 'abierto' || s == 'preconfirmado' || s == 'confirmado') return 0;
      if (s == 'lleno') return 1;
      if (s == 'activo' || s == 'disponible' || s == 'buscando') return 2;
      return 3;
    }

    final er = estadoRank((ad['estado'] ?? '').toString())
        .compareTo(estadoRank((bd['estado'] ?? '').toString()));
    if (er != 0) return er;

    final agenciaA =
        (ad['agenciaNombre'] ?? '').toString().trim().toLowerCase();
    final agenciaB =
        (bd['agenciaNombre'] ?? '').toString().trim().toLowerCase();
    final rankA = agenciaA.isEmpty ? 1 : 0;
    final rankB = agenciaB.isEmpty ? 1 : 0;
    if (rankA != rankB) return rankA.compareTo(rankB);

    final fechaA = _fechaSalida(ad);
    final fechaB = _fechaSalida(bd);
    final fr = fechaA.compareTo(fechaB);
    if (fr != 0) return fr;

    final ca = (ad['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2100);
    final cb = (bd['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2100);
    return ca.compareTo(cb);
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color textPrimary = isDark ? Colors.white : const Color(0xFF101828);
    final Color textSecondary =
        isDark ? Colors.white70 : const Color(0xFF475467);
    final Color textMuted = isDark ? Colors.white54 : const Color(0xFF667085);
    final Color accent = isDark ? Colors.greenAccent : const Color(0xFF0F9D58);
    final Color scaffoldBg = isDark ? Colors.black : const Color(0xFFE8EAED);
    final Color ddBg = isDark ? const Color(0xFF1A1A1A) : Colors.white;
    final Color fieldFill =
        isDark ? const Color(0xFF1A1A1A) : const Color(0xFFF8FAFC);
    final Color fieldBorder = isDark ? Colors.white24 : const Color(0xFFD0D5DD);
    final Color cardBg = isDark ? const Color(0xFF121212) : Colors.white;
    final Color cardBgDest =
        isDark ? const Color(0xFF182018) : const Color(0xFFE8F7EE);
    final Color cardBorder = isDark ? Colors.white24 : const Color(0xFFD0D5DD);
    final Color softFill = isDark ? Colors.white10 : const Color(0xFFEFF1F5);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: isDark ? Colors.black : Colors.white,
        foregroundColor: textPrimary,
        elevation: isDark ? 0 : 0.5,
        title: Text(
          'Giras, excursiones y grupos por cupos',
          style: TextStyle(color: accent, fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Mis giras',
            icon: const Icon(Icons.confirmation_number_outlined),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const PoolsClienteMisGiras(),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Column(
              children: [
                Row(
                  children: [
                    Text('Pueblo:', style: TextStyle(color: textSecondary)),
                    const SizedBox(width: 10),
                    DropdownButton<String>(
                      value: _origenTown,
                      dropdownColor: ddBg,
                      underline: const SizedBox(),
                      style: TextStyle(color: textPrimary, fontSize: 16),
                      items: _towns
                          .map((t) => DropdownMenuItem(
                                value: t,
                                child: Text(t,
                                    style: TextStyle(color: textPrimary)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        setState(() => _origenTown = v ?? _origenTown);
                        _arrancarAlertasGiras();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _servicioCtrl,
                  style: TextStyle(color: textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Buscar servicio/agencia',
                    hintText: 'Ej: Sol Caliente Tour, consular, excursion...',
                    labelStyle: TextStyle(color: textSecondary),
                    hintStyle: TextStyle(color: textMuted),
                    filled: true,
                    fillColor: fieldFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: fieldBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: accent, width: 2),
                    ),
                  ),
                  onChanged: (v) {
                    setState(() => _filtroTexto = v);
                    unawaited(
                      _procesarAlertasGirasCatalogo(
                        esPrimeraEmisionSuscripcion: false,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final t in const [
                      'todos',
                      'grupal',
                      'consular',
                      'tour',
                      'excursion'
                    ])
                      ChoiceChip(
                        selected: _tipoFiltro == t,
                        label: Text(t.toUpperCase()),
                        selectedColor: isDark
                            ? Colors.white24
                            : accent.withValues(alpha: 0.2),
                        backgroundColor:
                            isDark ? Colors.white10 : const Color(0xFFF2F4F7),
                        labelStyle: TextStyle(
                          color: _tipoFiltro == t
                              ? (isDark
                                  ? Colors.white
                                  : const Color(0xFF0B6B3A))
                              : textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) {
                          setState(() => _tipoFiltro = t);
                          unawaited(
                            _procesarAlertasGirasCatalogo(
                              esPrimeraEmisionSuscripcion: false,
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: PoolRepo.streamPoolsCliente(
                tipo: _tipoFiltro,
                origenTown: _origenTown,
              ),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return Center(
                    child: CircularProgressIndicator(color: accent),
                  );
                }
                if (snap.hasError) {
                  return Center(
                    child: Text(
                      'No se pudieron cargar las salidas por cupos.',
                      style: TextStyle(color: textMuted),
                    ),
                  );
                }
                if (!snap.hasData) {
                  return Center(
                    child: Text(
                      'No hay salidas próximas desde este pueblo.',
                      style: TextStyle(color: textMuted),
                    ),
                  );
                }
                final docs = _filtrarDocsCatalogo(snap.data!);
                if (docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _mensajeCatalogoVacio(),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: textMuted),
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(12),
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemCount: docs.length,
                  itemBuilder: (ctx, i) {
                    final d = docs[i].data();
                    final id = docs[i].id;

                    final cap = ((d['capacidad'] ?? 0) as num?)?.toInt() ?? 0;
                    final occ = ((d['asientosReservados'] ?? 0) as num?)?.toInt() ?? 0;
                    final estado = (d['estado'] ?? '').toString();
                    final precioCliente =
                        PoolRecaudoCentral.precioPorPersona(d);
                    final fecha = _fechaSalida(d);

                    final left = (cap - occ).clamp(0, cap);
                    final confirmado = estado == 'confirmado';
                    final cuposLlenos =
                        left == 0 || estado.trim().toLowerCase() == 'lleno';
                    final tipo = (d['tipo'] ?? '').toString();
                    final badgeLabelRaw =
                        (d['servicioBadge'] ?? d['tipo'] ?? '')
                            .toString()
                            .trim();
                    final badge = badgeLabelRaw.isEmpty
                        ? tipo.toUpperCase()
                        : badgeLabelRaw.toUpperCase();
                    final origen = (d['origenTown'] ?? '').toString().trim();
                    final destino = (d['destino'] ?? '').toString().trim();
                    final precioTxt =
                        'RD\$ ${precioCliente.toStringAsFixed(0)} / pers';
                    final agenciaNombre =
                        (d['agenciaNombre'] ?? '').toString().trim();
                    final agenciaLogoUrl =
                        (d['agenciaLogoUrl'] ?? '').toString().trim();
                    final taxistaNombre =
                        (d['taxistaNombre'] ?? '').toString().trim();
                    final bannerUrls = PoolGiraBannerUrls.fromPool(d);
                    final bannerUrl = PoolGiraBannerUrls.primary(d);
                    final bannerVideoUrl =
                        (d['bannerVideoUrl'] ?? '').toString().trim();
                    final marcaAgencia =
                        agenciaNombre.isNotEmpty || agenciaLogoUrl.isNotEmpty;
                    final destacada = marcaAgencia;
                    final paradas = _paradasOrdenadas(d);

                    return InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PoolsClienteDetalle(poolId: id),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: destacada ? cardBgDest : cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: destacada
                                ? accent.withValues(alpha: .45)
                                : cardBorder,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (marcaAgencia) ...[
                              Center(
                                child: PoolAgencyLogoHeader(
                                  logoUrl: agenciaLogoUrl,
                                  title: agenciaNombre.isNotEmpty
                                      ? agenciaNombre
                                      : taxistaNombre,
                                  compact: true,
                                  accent: accent,
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            if (bannerUrls.isNotEmpty ||
                                bannerVideoUrl.isNotEmpty) ...[
                              PoolPromoStrip(
                                bannerUrl: bannerUrl,
                                bannerUrls: bannerUrls,
                                bannerVideoUrl: bannerVideoUrl,
                                title: '$origen -> $destino',
                                height: 200,
                                borderRadius: BorderRadius.circular(12),
                                textPrimary: Colors.white,
                                textMuted: textMuted,
                                softFill: softFill,
                                routeLabel: '$origen → $destino',
                                priceLabel: precioTxt,
                                dateLabel: fmtDiaMesHoraAmPm(fecha),
                                publisherLabel: agenciaNombre.isNotEmpty
                                    ? agenciaNombre
                                    : taxistaNombre,
                                heroAccent: accent,
                              ),
                              const SizedBox(height: 10),
                            ],
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Origen: $origen',
                                        style: TextStyle(
                                          color: textPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Destino: $destino',
                                        style: TextStyle(
                                          color: textSecondary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (marcaAgencia &&
                                          bannerUrls.isEmpty &&
                                          bannerVideoUrl.isEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          agenciaNombre.isNotEmpty
                                              ? agenciaNombre
                                              : (taxistaNombre.isNotEmpty
                                                  ? taxistaNombre
                                                  : 'Agencia / operador'),
                                          style: TextStyle(
                                            color: textSecondary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (confirmado)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.green.withValues(alpha: .18),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.greenAccent
                                            .withValues(alpha: .5),
                                      ),
                                    ),
                                    child: Text(
                                      'Confirmado',
                                      style: TextStyle(
                                        color: accent,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                if (cuposLlenos)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.deepOrange
                                          .withValues(alpha: .2),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: Colors.deepOrange
                                            .withValues(alpha: .55),
                                      ),
                                    ),
                                    child: Text(
                                      'Cupos completos',
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.orangeAccent
                                            : const Color(0xFFB45309),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color:
                                        _tipoColor(d).withValues(alpha: .18),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: _tipoColor(d)
                                          .withValues(alpha: .5),
                                    ),
                                  ),
                                  child: Text(
                                    badge,
                                    style: TextStyle(
                                      color: _tipoColor(d),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(fmtFechaHoraAmPm(fecha, sep: '•'),
                                style: TextStyle(color: textSecondary)),
                            if (paradas.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: softFill,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: cardBorder),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Paradas programadas',
                                      style: TextStyle(
                                        color: textPrimary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    ...List.generate(paradas.length, (idx) {
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 3),
                                        child: Text(
                                          '${idx + 1}. ${paradas[idx]}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              TextStyle(color: textSecondary),
                                        ),
                                      );
                                    }),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(
                                      value: cap == 0
                                          ? 0
                                          : (occ / cap).clamp(0, 1),
                                      backgroundColor: isDark
                                          ? Colors.white12
                                          : const Color(0xFFE4E7EC),
                                      color: accent,
                                      minHeight: 8,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text('$occ/$cap',
                                    style: TextStyle(color: textSecondary)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Text('Quedan $left cupos',
                                    style: TextStyle(color: textSecondary)),
                                const Spacer(),
                                Text(
                                  precioTxt,
                                  style: TextStyle(
                                      color: accent,
                                      fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              PoolsClienteDetalle(poolId: id),
                                        ),
                                      );
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: textPrimary,
                                      side: BorderSide(color: cardBorder),
                                    ),
                                    icon: const Icon(Icons.visibility_outlined,
                                        size: 18),
                                    label: const Text('Ver detalle'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              PoolsClienteDetalle(poolId: id),
                                        ),
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: accent,
                                      foregroundColor:
                                          isDark ? Colors.black : Colors.white,
                                    ),
                                    icon: const Icon(Icons.event_seat_outlined,
                                        size: 18),
                                    label: const Text('Reservar asiento'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                TextButton.icon(
                                  onPressed: () {
                                    final texto = _buildPromoTexto(
                                      d: d,
                                      fecha: fecha,
                                      left: left,
                                      precioTotalPorSeat: precioCliente,
                                      paradas: paradas,
                                      poolId: id,
                                    );
                                    Share.share(texto,
                                        subject: 'Salida por cupos');
                                  },
                                  icon:
                                      Icon(Icons.share_outlined, color: accent),
                                  label: Text('Publicar en redes',
                                      style: TextStyle(
                                          color: accent,
                                          fontWeight: FontWeight.w600)),
                                ),
                                TextButton.icon(
                                  onPressed: () {
                                    final origen =
                                        (d['origenTown'] ?? '').toString();
                                    final destino =
                                        (d['destino'] ?? '').toString();
                                    _contactarOperadorWhatsApp(
                                      d: d,
                                      origen: origen,
                                      destino: destino,
                                    );
                                  },
                                  icon: Icon(Icons.chat, color: accent),
                                  label: Text('WhatsApp operador',
                                      style: TextStyle(
                                          color: accent,
                                          fontWeight: FontWeight.w600)),
                                ),
                                TextButton.icon(
                                  onPressed: () async {
                                    final texto = _buildPromoTexto(
                                      d: d,
                                      fecha: fecha,
                                      left: left,
                                      precioTotalPorSeat: precioCliente,
                                      paradas: paradas,
                                      poolId: id,
                                    );
                                    await Clipboard.setData(
                                        ClipboardData(text: texto));
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Texto copiado (incluye enlace a la app).',
                                        ),
                                      ),
                                    );
                                  },
                                  icon:
                                      Icon(Icons.copy_outlined, color: accent),
                                  label: Text('Copiar texto',
                                      style: TextStyle(
                                          color: accent,
                                          fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
