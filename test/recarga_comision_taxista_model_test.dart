import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/modelo/recarga_comision_taxista.dart';

void main() {
  test('estadoLegible, factura DGII y monto mostrar', () {
    const RecargaComisionTaxista r = RecargaComisionTaxista(
      id: 'rec_1',
      uidTaxista: 'tax_01',
      nombreTaxista: 'Juan',
      comisionPendienteAlEnviar: 0,
      saldoPrepagoAlEnviar: 50,
      montoDeclaradoRd: 200,
      montoElegidoRd: 500,
      comprobanteUrl: 'https://x/y.jpg',
      metodoPago: 'tarjeta',
      estado: 'pagado',
      encf: 'E320000000001',
      urlPdf: 'https://fiscal.example/pdf.pdf',
    );
    expect(r.tieneFacturaDgii, isTrue);
    expect(r.estadoLegible, 'Aprobada');
    expect(r.montoMostrarRd, 500);
  });

  test('rechazada sin factura', () {
    const RecargaComisionTaxista r = RecargaComisionTaxista(
      id: 'rec_2',
      uidTaxista: 'tax_01',
      nombreTaxista: 'Juan',
      comisionPendienteAlEnviar: 0,
      saldoPrepagoAlEnviar: 0,
      montoDeclaradoRd: 200,
      comprobanteUrl: '',
      metodoPago: 'transferencia',
      estado: 'rechazada',
    );
    expect(r.tieneFacturaDgii, isFalse);
    expect(r.estadoLegible, 'Rechazada');
  });
}