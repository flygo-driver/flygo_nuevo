import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flygo_nuevo/design_system/rai_ds_colors.dart';
import 'package:flygo_nuevo/widgets/cliente_perfil_conductor_chip.dart';

enum TaxistaViajeHeroFase {
  pickup,
  pinAbordo,
  postPinIniciarRuta,
  rutaDestino,
}

/// Barra fija sobre el mapa (recogida, PIN, navegación al destino) — estilo Uber.
class TaxistaViajeHeroOperativo extends StatelessWidget {
  const TaxistaViajeHeroOperativo({
    super.key,
    required this.fase,
    required this.uidCliente,
    this.tituloFase,
    this.subtitulo,
    this.destinoResumen,
    this.primaryLabel,
    this.primaryIcon = Icons.navigation,
    this.primaryColor = Colors.blue,
    this.onPrimary,
    this.primaryEnabled = true,
    this.pinController,
    this.onVerificarPin,
    this.pinBusy = false,
    this.onVerCliente,
    this.onContactar,
    this.centradoEnPantalla = false,
    this.finalizarLabel,
    this.onFinalizar,
    this.finalizarHabilitado = false,
    this.reabrirNavegacionLabel,
    this.onReabrirNavegacion,
  });

  final TaxistaViajeHeroFase fase;
  final String uidCliente;
  final String? tituloFase;
  final String? subtitulo;
  final String? destinoResumen;
  final String? primaryLabel;
  final IconData primaryIcon;
  final Color primaryColor;
  final VoidCallback? onPrimary;
  final bool primaryEnabled;
  final TextEditingController? pinController;
  final VoidCallback? onVerificarPin;
  final bool pinBusy;
  final VoidCallback? onVerCliente;
  final VoidCallback? onContactar;
  final bool centradoEnPantalla;
  final String? finalizarLabel;
  final VoidCallback? onFinalizar;
  final bool finalizarHabilitado;
  final String? reabrirNavegacionLabel;
  final VoidCallback? onReabrirNavegacion;

  static const Color _pinAccent = Color(0xFFFFB020);
  static const Color _finalizarVerde = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final double tituloPinSize = centradoEnPantalla ? 17.0 : 15.0;
    final double subtituloSize = centradoEnPantalla ? 12.5 : 11.5;
    final double botonAlto = centradoEnPantalla ? 56.0 : 50.0;

    return Material(
      color: Colors.black.withValues(alpha: centradoEnPantalla ? 0.97 : 0.94),
      elevation: centradoEnPantalla ? 18 : 14,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(centradoEnPantalla ? 22 : 18),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          centradoEnPantalla ? 16 : 12,
          centradoEnPantalla ? 14 : 10,
          centradoEnPantalla ? 16 : 12,
          centradoEnPantalla ? 16 : 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (centradoEnPantalla) ...<Widget>[
              Text(
                _encabezadoCentrado(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 6),
            ],
            if (!centradoEnPantalla) _filaCliente(),
            if (centradoEnPantalla) _filaClienteCompactaCentrada(),
            if (centradoEnPantalla &&
                fase == TaxistaViajeHeroFase.pinAbordo &&
                pinController != null) ...<Widget>[
              const SizedBox(height: 10),
              _bloquePin(),
            ],
            if (tituloFase != null &&
                !(centradoEnPantalla && fase == TaxistaViajeHeroFase.pinAbordo)) ...<Widget>[
              SizedBox(height: centradoEnPantalla ? 10 : 8),
              Text(
                tituloFase!,
                textAlign:
                    centradoEnPantalla ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: tituloPinSize,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            if (subtitulo != null &&
                !(centradoEnPantalla && fase == TaxistaViajeHeroFase.pinAbordo)) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                subtitulo!,
                textAlign:
                    centradoEnPantalla ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.68),
                  fontSize: subtituloSize,
                  height: 1.3,
                ),
              ),
            ],
              if (!centradoEnPantalla &&
                  fase == TaxistaViajeHeroFase.pinAbordo &&
                  pinController != null) ...<Widget>[
                const SizedBox(height: 10),
                _bloquePin(),
              ],
              if (!centradoEnPantalla &&
                  destinoResumen != null &&
                  destinoResumen!.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.place_rounded,
                      color: RaiDsColors.neon.withValues(alpha: 0.9),
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        destinoResumen!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (primaryLabel != null && onPrimary != null) ...<Widget>[
                SizedBox(height: centradoEnPantalla ? 14 : 10),
                SizedBox(
                  width: double.infinity,
                  height: botonAlto,
                  child: ElevatedButton.icon(
                    onPressed: primaryEnabled ? onPrimary : null,
                    icon: Icon(primaryIcon, size: centradoEnPantalla ? 26 : 22),
                    label: Text(
                      primaryLabel!,
                      style: TextStyle(
                        fontSize: centradoEnPantalla ? 16.5 : 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          primaryColor.withValues(alpha: 0.35),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
              if (finalizarLabel != null && onFinalizar != null) ...<Widget>[
                SizedBox(height: centradoEnPantalla ? 12 : 10),
                SizedBox(
                  width: double.infinity,
                  height: centradoEnPantalla ? 60 : 52,
                  child: FilledButton.icon(
                    onPressed: finalizarHabilitado ? onFinalizar : null,
                    icon: Icon(
                      Icons.flag_rounded,
                      size: centradoEnPantalla ? 28 : 24,
                    ),
                    label: Text(
                      finalizarLabel!,
                      style: TextStyle(
                        fontSize: centradoEnPantalla ? 18 : 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: _finalizarVerde,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade700,
                      disabledForegroundColor: Colors.white54,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          centradoEnPantalla ? 16 : 14,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (reabrirNavegacionLabel != null &&
                  onReabrirNavegacion != null) ...<Widget>[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: centradoEnPantalla ? 48 : 44,
                  child: OutlinedButton.icon(
                    onPressed: onReabrirNavegacion,
                    icon: const Icon(Icons.map_outlined, size: 20),
                    label: Text(
                      reabrirNavegacionLabel!,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.lightBlueAccent,
                      side: BorderSide(
                        color: Colors.lightBlueAccent.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ),
              ],
              if (centradoEnPantalla &&
                  destinoResumen != null &&
                  destinoResumen!.trim().isNotEmpty &&
                  fase != TaxistaViajeHeroFase.pinAbordo) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  destinoResumen!,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
  }

  /// En hero centrado: sin chip premium (evita overflow y texto vertical).
  Widget _filaClienteCompactaCentrada() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _pinAccent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _pinAccent.withValues(alpha: 0.35)),
          ),
          child: Text(
            _etiquetaFase(),
            style: TextStyle(
              color: _pinAccent.withValues(alpha: 0.95),
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (onContactar != null) ...<Widget>[
          const SizedBox(width: 8),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onContactar,
            icon: const Icon(Icons.phone_in_talk_rounded,
                color: Colors.greenAccent),
            tooltip: 'Llamar o chat',
          ),
        ],
        if (onVerCliente != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onVerCliente,
            icon: const Icon(Icons.person_outline_rounded,
                color: Colors.white70),
            tooltip: 'Ver cliente',
          ),
      ],
    );
  }

  Widget _filaCliente() {
    final String uid = uidCliente.trim();
    return Row(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _pinAccent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _pinAccent.withValues(alpha: 0.35)),
          ),
          child: Text(
            _etiquetaFase(),
            style: TextStyle(
              color: _pinAccent.withValues(alpha: 0.95),
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (uid.isNotEmpty)
          Expanded(
            child: ClientePerfilConductorChip(
              uidCliente: uid,
              compacto: true,
            ),
          )
        else
          const Expanded(
            child: Text(
              'Cliente',
              style: TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (onVerCliente != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onVerCliente,
            icon: const Icon(Icons.person_outline_rounded, color: Colors.white70),
            tooltip: 'Ver cliente',
          ),
        if (onContactar != null)
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onContactar,
            icon: const Icon(Icons.phone_in_talk_rounded, color: Colors.greenAccent),
            tooltip: 'Llamar o chat',
          ),
      ],
    );
  }

  String _etiquetaFase() {
    switch (fase) {
      case TaxistaViajeHeroFase.pickup:
        return 'RECOGIDA';
      case TaxistaViajeHeroFase.pinAbordo:
        return 'PIN CLIENTE';
      case TaxistaViajeHeroFase.postPinIniciarRuta:
        return 'LISTO';
      case TaxistaViajeHeroFase.rutaDestino:
        return 'DESTINO';
    }
  }

  String _encabezadoCentrado() {
    switch (fase) {
      case TaxistaViajeHeroFase.pickup:
        return 'Ir al cliente';
      case TaxistaViajeHeroFase.pinAbordo:
        return 'Código del cliente';
      case TaxistaViajeHeroFase.postPinIniciarRuta:
        return 'Salir al destino';
      case TaxistaViajeHeroFase.rutaDestino:
        return 'Ruta al destino';
    }
  }

  Widget _bloquePin() {
    final bool grande = centradoEnPantalla;
    final double fontPin = grande ? 30 : 26;
    final double espPin = grande ? 8 : 6;
    return Container(
      padding: EdgeInsets.fromLTRB(
        grande ? 12 : 10,
        grande ? 10 : 8,
        grande ? 12 : 10,
        grande ? 12 : 10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1408),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _pinAccent.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: <Widget>[
          TextField(
            controller: pinController,
            enabled: !pinBusy,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontPin,
              letterSpacing: espPin,
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
            ],
            maxLength: 6,
            onSubmitted: (_) => onVerificarPin?.call(),
            decoration: InputDecoration(
              hintText: '000000',
              hintStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.28),
                fontSize: fontPin,
                letterSpacing: espPin,
              ),
              filled: true,
              fillColor: const Color(0xFF0D0D0D),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              counterText: '',
              contentPadding: EdgeInsets.symmetric(vertical: grande ? 16 : 12),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: grande ? 52 : 44,
            child: ElevatedButton.icon(
              onPressed: pinBusy ? null : onVerificarPin,
              icon: const Icon(Icons.verified_outlined, size: 20),
              label: const Text(
                'Verificar e iniciar ruta',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}