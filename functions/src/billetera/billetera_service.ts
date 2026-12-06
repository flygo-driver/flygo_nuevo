import { FieldValue, getFirestore } from "firebase-admin/firestore";

import { redondearRd } from "../facturacion/calculadora_costos.js";
import { COSTO_RETIRO_RD, RETIRO_MINIMO_RD } from "./retiro_constantes.js";
import type { BilleteraTaxista, MovimientoBilletera } from "./tipos.js";

export const COLECCION_BILLETERAS_TAXISTAS = "billeteras_taxistas";
export const COLECCION_RETIROS_PENDIENTES = "retiros_pendientes";

function idTaxista(taxistaId: string): string {
  const id = taxistaId.trim();
  if (!id) throw new Error("taxistaId es obligatorio");
  return id;
}

function leerNumero(valor: unknown): number {
  return typeof valor === "number" && Number.isFinite(valor) ? valor : 0;
}

export function billeteraVacia(taxistaId: string): BilleteraTaxista {
  return {
    taxistaId: idTaxista(taxistaId),
    saldoAFavor: 0,
  };
}

/** Ganancia taxista en tarjeta: tarifa base menos comisión real. El fee al pasajero no entra. */
export function parteTaxistaTarjeta(
  tarifaBase: number,
  comisionApp: number,
): number {
  const base = redondearRd(tarifaBase);
  const comision = redondearRd(Math.max(0, comisionApp));
  return redondearRd(Math.max(0, base - comision));
}

export function billeteraDesdeDoc(
  taxistaId: string,
  data: Record<string, unknown> | undefined,
): BilleteraTaxista {
  let saldoAFavor = redondearRd(leerNumero(data?.saldoAFavor));
  if (saldoAFavor === 0) {
    const legacyTarjeta = redondearRd(leerNumero(data?.saldoTarjeta));
    const legacyNeto = redondearRd(leerNumero(data?.saldoNetoFinal));
    if (legacyTarjeta > 0) saldoAFavor = legacyTarjeta;
    else if (legacyNeto > 0) saldoAFavor = legacyNeto;
  }
  return {
    taxistaId: idTaxista(taxistaId),
    saldoAFavor,
  };
}

export function aplicarViajeConTarjeta(
  actual: BilleteraTaxista,
  tarifaBase: number,
  comisionApp: number,
): MovimientoBilletera {
  const montoAplicado = parteTaxistaTarjeta(tarifaBase, comisionApp);
  const saldoAFavor = redondearRd(actual.saldoAFavor + montoAplicado);
  return {
    montoAplicado,
    billetera: {
      taxistaId: actual.taxistaId,
      saldoAFavor,
    },
  };
}

async function guardar(
  taxistaId: string,
  aplicar: (actual: BilleteraTaxista) => MovimientoBilletera,
): Promise<MovimientoBilletera> {
  const id = idTaxista(taxistaId);
  const ref = getFirestore().collection(COLECCION_BILLETERAS_TAXISTAS).doc(id);
  return getFirestore().runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const actual = billeteraDesdeDoc(
      id,
      snap.exists ? (snap.data() as Record<string, unknown>) : undefined,
    );
    const movimiento = aplicar(actual);
    tx.set(
      ref,
      {
        taxistaId: id,
        saldoAFavor: movimiento.billetera.saldoAFavor,
        ultimaActualizacion: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    return movimiento;
  });
}

export function registrarViajeConTarjeta(
  taxistaId: string,
  tarifaBase: number,
  comisionApp: number,
): Promise<MovimientoBilletera> {
  return guardar(taxistaId, (actual) =>
    aplicarViajeConTarjeta(actual, tarifaBase, comisionApp),
  );
}

export function aplicarRetiro(
  actual: BilleteraTaxista,
  monto: number,
): BilleteraTaxista {
  const montoRd = redondearRd(monto);
  if (montoRd <= 0) throw new Error("monto_invalido");
  if (actual.saldoAFavor < montoRd - 0.004) {
    throw new Error("saldo_insuficiente");
  }
  return {
    taxistaId: actual.taxistaId,
    saldoAFavor: redondearRd(actual.saldoAFavor - montoRd),
  };
}

export function datosBancariosCompletosDeUsuario(
  data: Record<string, unknown> | undefined,
): boolean {
  if (!data) return false;
  if (data.datosBancariosCompletos === true) return true;
  const banco = String(data.banco ?? "").trim();
  const cuenta = String(data.numeroCuenta ?? "").trim();
  const tipo = String(data.tipoCuenta ?? "").trim();
  const titular = String(data.titularCuenta ?? data.titular ?? "").trim();
  return (
    banco.length > 0 &&
    cuenta.length > 0 &&
    tipo.length > 0 &&
    titular.length > 0
  );
}

export type ResultadoSolicitudRetiro = {
  retiroId: string;
  saldoAFavor: number;
};

export async function solicitarRetiro(
  taxistaId: string,
  montoSolicitado: number,
): Promise<ResultadoSolicitudRetiro> {
  const id = idTaxista(taxistaId);
  const montoDebitoBilletera = redondearRd(montoSolicitado);
  if (montoDebitoBilletera <= 0) {
    throw new Error("monto_invalido");
  }
  if (montoDebitoBilletera < RETIRO_MINIMO_RD - 0.004) {
    throw new Error("retiro_minimo");
  }
  const costoTransferencia = redondearRd(COSTO_RETIRO_RD);
  const montoNetoBanco = redondearRd(montoDebitoBilletera - costoTransferencia);
  if (montoNetoBanco <= 0) {
    throw new Error("monto_invalido");
  }

  const db = getFirestore();
  const userRef = db.collection("usuarios").doc(id);
  const billeteraRef = db.collection(COLECCION_BILLETERAS_TAXISTAS).doc(id);

  return db.runTransaction(async (tx) => {
    const [userSnap, bSnap] = await Promise.all([tx.get(userRef), tx.get(billeteraRef)]);
    const userData = userSnap.data() as Record<string, unknown> | undefined;
    if (!datosBancariosCompletosDeUsuario(userData)) {
      throw new Error("datos_bancarios_incompletos");
    }

    const actual = billeteraDesdeDoc(
      id,
      bSnap.exists ? (bSnap.data() as Record<string, unknown>) : undefined,
    );

    const despues = aplicarRetiro(actual, montoDebitoBilletera);

    const banco = String(userData?.banco ?? "").trim();
    const numeroCuenta = String(userData?.numeroCuenta ?? "").trim();
    const tipoCuenta = String(userData?.tipoCuenta ?? "").trim();
    const titularCuenta = String(
      userData?.titularCuenta ?? userData?.titular ?? "",
    ).trim();

    const retiroRef = db.collection(COLECCION_RETIROS_PENDIENTES).doc();

    tx.set(
      billeteraRef,
      {
        taxistaId: id,
        saldoAFavor: despues.saldoAFavor,
        ultimaActualizacion: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    tx.set(retiroRef, {
      taxistaId: id,
      uidTaxista: id,
      monto: montoNetoBanco,
      costoTransferencia,
      montoSolicitado: montoDebitoBilletera,
      estado: "pendiente",
      fechaSolicitud: FieldValue.serverTimestamp(),
      banco,
      tipoCuenta,
      numeroCuenta,
      titularCuenta,
      saldoAFavorTrasRetiro: despues.saldoAFavor,
    });

    return { retiroId: retiroRef.id, saldoAFavor: despues.saldoAFavor };
  });
}
