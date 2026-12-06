// lib/widgets/saldo_ganancias_chip.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

import 'package:flygo_nuevo/pantallas/taxista/billetera_taxista_screen.dart';

class SaldoGananciasChip extends StatelessWidget {
  const SaldoGananciasChip({super.key});

  String _rd(double v) =>
      NumberFormat.currency(locale: 'es_DO', symbol: 'RD\$').format(v);

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? Colors.greenAccent : const Color(0xFF047857);
    final bg = isDark ? Colors.white10 : const Color(0xFFECFDF5);
    final muted = isDark ? Colors.white70 : const Color(0xFF475467);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection(BilleteraTaxistaScreen.coleccion)
          .doc(uid)
          .snapshots(),
      builder: (context, snap) {
        final cargando =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final data = snap.data?.data();
        final double monto =
            BilleteraTaxistaScreen.saldoAFavorDesdeDoc(data);

        final Widget montoWidget = cargando
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: accent,
                ),
              )
            : Text(
                _rd(monto),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  letterSpacing: 0.2,
                ),
              );

        final child = ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 88, minHeight: 34),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: bg,
                border: Border.all(color: accent, width: 1.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.credit_card_rounded, color: accent, size: 18),
                  const SizedBox(width: 6),
                  montoWidget,
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, color: muted, size: 18),
                ],
              ),
            ),
          ),
        );

        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Tooltip(
            message: 'Mis ganancias (tarjetas)',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const BilleteraTaxistaScreen(),
                    ),
                  );
                },
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
