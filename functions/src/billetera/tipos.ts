/** Ganancias con tarjeta (85% acumulado). Sin efectivo ni prepago legacy. */

export interface BilleteraTaxista {
  taxistaId: string;
  /** Acumulado retirable por viajes pagados con tarjeta. */
  saldoAFavor: number;
}

export interface MovimientoBilletera {
  billetera: BilleteraTaxista;
  /** Parte del taxista acreditada en este viaje (85% de tarifa). */
  montoAplicado: number;
}
