import 'package:flutter/material.dart';

import 'package:flygo_nuevo/config/retiro_billetera_constantes.dart';
import 'package:flygo_nuevo/utils/formatos_moneda.dart';
import 'package:flygo_nuevo/utils/retiro_monto_validacion.dart';

/// Diálogo «¿Cuánto deseas retirar?» para billetera v2 del taxista.
class DialogoMontoRetiroBilletera extends StatefulWidget {
  const DialogoMontoRetiroBilletera({super.key, required this.saldoDisponible});

  final double saldoDisponible;

  @override
  State<DialogoMontoRetiroBilletera> createState() =>
      _DialogoMontoRetiroBilleteraState();
}

class _DialogoMontoRetiroBilleteraState
    extends State<DialogoMontoRetiroBilletera> {
  final TextEditingController _ctrl = TextEditingController();
  String? _error;

  bool get _puedeRetirarTodo =>
      widget.saldoDisponible >=
          RetiroBilleteraConstantes.kRetiroMinimo - 0.004 &&
      widget.saldoDisponible >
          RetiroBilleteraConstantes.kCostoRetiro + 0.004;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _confirmar() {
    final resultado = RetiroMontoValidacion.evaluar(
      raw: _ctrl.text,
      saldoDisponible: widget.saldoDisponible,
    );
    if (resultado.error != null) {
      setState(() => _error = resultado.error);
      return;
    }
    Navigator.of(context).pop(resultado.monto);
  }

  void _retirarTodo() {
    if (!_puedeRetirarTodo) return;
    final total =
        double.parse(widget.saldoDisponible.toStringAsFixed(2));
    _ctrl.text = total == total.roundToDouble()
        ? total.toStringAsFixed(0)
        : total.toStringAsFixed(2);
    setState(() => _error = null);
  }

  Widget _filaDesglose({
    required String etiqueta,
    required String valor,
    bool destacar = false,
  }) {
    final styleLabel = TextStyle(
      fontSize: 13,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final styleValor = TextStyle(
      fontSize: destacar ? 14.5 : 13.5,
      fontWeight: destacar ? FontWeight.w800 : FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(etiqueta, style: styleLabel)),
          const SizedBox(width: 8),
          Text(valor, style: styleValor, textAlign: TextAlign.end),
        ],
      ),
    );
  }

  Widget _panelDesglose() {
    final monto = RetiroMontoValidacion.parseMontoSolo(_ctrl.text);
    if (monto == null) {
      return Text(
        'Mínimo ${FormatosMoneda.rd(RetiroBilleteraConstantes.kRetiroMinimo)}. '
        'El costo de transferencia ('
        '${FormatosMoneda.rd(RetiroBilleteraConstantes.kCostoRetiro)}) '
        'se descuenta de lo que pedís retirar.',
        style: TextStyle(
          fontSize: 12.5,
          height: 1.35,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    final neto = RetiroBilleteraConstantes.montoNetoBanco(monto);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _filaDesglose(
            etiqueta: 'Monto solicitado',
            valor: FormatosMoneda.rd(monto),
          ),
          _filaDesglose(
            etiqueta: 'Costo de transferencia',
            valor: FormatosMoneda.rd(RetiroBilleteraConstantes.kCostoRetiro),
          ),
          const Divider(height: 16),
          _filaDesglose(
            etiqueta: 'Recibirás en tu banco',
            valor: FormatosMoneda.rd(neto),
            destacar: true,
          ),
          _filaDesglose(
            etiqueta: 'Se descontará de tu saldo',
            valor: FormatosMoneda.rd(monto),
            destacar: true,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('¿Cuánto deseas retirar?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Saldo disponible: ${FormatosMoneda.rd(widget.saldoDisponible)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Monto a retirar de tu saldo (RD\$)',
                hintText: 'Ej: 1500',
                errorText: _error,
                helperText:
                    'Mínimo ${RetiroBilleteraConstantes.kRetiroMinimo.toStringAsFixed(0)}',
              ),
              onChanged: (_) {
                setState(() {
                  if (_error != null) _error = null;
                });
              },
              onSubmitted: (_) => _confirmar(),
            ),
            if (_puedeRetirarTodo) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _retirarTodo,
                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 20),
                  label: const Text('Retirar todo'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _panelDesglose(),
            const SizedBox(height: 8),
            Text(
              'El costo de transferencia bancaria no lo absorbe Rai.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _confirmar,
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}
