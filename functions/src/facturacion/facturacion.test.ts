import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { calcularTarifaFinal } from "./calculadora_costos.js";
import {
  payloadFacturaCliente,
  payloadFacturaServicio,
  payloadFacturaTaxista,
} from "./facturacion_service.js";
import { codigoSeguridadDesdeFirma, urlQrEcf } from "./qr_ecf.js";

const QR_BASE = "https://ecf.dgii.gov.do/ecf/consultatimbre";

function tieneVacio(valor: unknown): boolean {
  if (valor === null || valor === undefined) return true;
  if (typeof valor === "string" && valor.trim() === "") return true;
  if (Array.isArray(valor)) return valor.some((item) => tieneVacio(item));
  if (typeof valor === "object") {
    return Object.values(valor as Record<string, unknown>).some((item) =>
      tieneVacio(item),
    );
  }
  return false;
}

describe("calculadora de costos", () => {
  const pct15 = { pctComision: 15 };

  it("efectivo no cobra fee y la comisión queda sobre la tarifa", () => {
    const r = calcularTarifaFinal(1000, "efectivo", pct15);
    assert.equal(r.serviceFee, 0);
    assert.equal(r.totalPasajero, 1000);
    assert.equal(r.comisionApp, 150);
    assert.equal(r.itbisComision, 27);
    assert.equal(r.costoBanco, 0);
    assert.equal(r.costoPronesoft, 2);
  });

  it("tarjeta de RD$1000 cobra RD$45 y estima el banco sobre el cobro", () => {
    const r = calcularTarifaFinal(1000, "tarjeta", pct15);
    assert.equal(r.serviceFee, 45);
    assert.equal(r.totalPasajero, 1045);
    assert.equal(r.comisionApp, 150);
    assert.equal(r.itbisComision, 27);
    assert.equal(r.costoBanco, 36.58);
    assert.equal(r.costoPronesoft, 2);
  });

  it("tarjeta pequeña usa el fee mínimo de RD$15", () => {
    const r = calcularTarifaFinal(100, "tarjeta", pct15);
    assert.equal(r.serviceFee, 15);
    assert.equal(r.totalPasajero, 115);
    assert.equal(r.comisionApp, 15);
    assert.equal(r.itbisComision, 2.7);
  });

  it("acepta comisión explícita cero", () => {
    const r = calcularTarifaFinal(500, "efectivo", { comisionApp: 0 });
    assert.equal(r.comisionApp, 0);
    assert.equal(r.itbisComision, 0);
  });

  it("comisión explícita 20% sobre 1000", () => {
    const r = calcularTarifaFinal(1000, "tarjeta", { comisionApp: 200 });
    assert.equal(r.comisionApp, 200);
    assert.equal(r.itbisComision, 36);
  });
});

describe("payload Pronesoft", () => {
  it("pasajero sin RNC es E32, sin buyer y sin campos vacíos", () => {
    const payload = payloadFacturaCliente({
      pasajero: { nombre: "Ana", rnc: "  " },
      comisionApp: 150,
      itbisComision: 27,
      metodoPago: "efectivo",
      issueDate: "2026-11-12",
    });
    assert.equal(payload.invoiceType, "32");
    assert.equal("buyer" in payload, false);
    assert.deepEqual(payload.paymentForms, [{ method: "1", amount: 177 }]);
    assert.equal(payload.items[0]?.name, "Comisión por intermediación de transporte");
    assert.equal(payload.items[0]?.type, "2");
    assert.equal(payload.items[0]?.billingIndicator, "1");
    assert.equal(payload.items[0]?.unitPrice, 150);
    assert.equal(payload.items[0]?.amount, 150);
    assert.equal(tieneVacio(payload), false);
  });

  it("pasajero con RNC es E31 con buyer y pago tarjeta", () => {
    const payload = payloadFacturaCliente({
      pasajero: { nombre: "Empresa SA", rnc: "101010101" },
      comisionApp: 150,
      itbisComision: 27,
      metodoPago: "tarjeta",
      issueDate: "2026-11-12",
    });
    assert.equal(payload.invoiceType, "31");
    assert.deepEqual(payload.buyer, { taxId: "101010101", name: "Empresa SA" });
    assert.deepEqual(payload.paymentForms, [{ method: "3", amount: 177 }]);
  });

  it("nota de crédito E34 referencia encf modificado", () => {
    const payload = payloadFacturaServicio({
      invoiceType: "34",
      issueDate: "2026-11-12",
      metodoPago: "efectivo",
      concepto: "Nota de crédito: Comisión",
      montoBase: 150,
      itbis: 27,
      modifiedInvoiceNumber: "E320000000001",
      creditNoteReason: "Reembolso",
    });
    assert.equal(payload.invoiceType, "34");
    assert.equal(payload.modifiedInvoiceNumber, "E320000000001");
    assert.equal(payload.creditNoteReason, "Reembolso");
  });

  it("taxista usa su RNC si existe", () => {
    const conRnc = payloadFacturaTaxista({
      taxista: { nombre: "Luis", rnc: "131000111" },
      montoRecarga: 200,
      itbis: 36,
      issueDate: "2026-11-12",
    });
    const sinRnc = payloadFacturaTaxista({
      taxista: { nombre: "Luis" },
      montoRecarga: 200,
      itbis: 36,
      issueDate: "2026-11-12",
    });
    assert.equal(conRnc.invoiceType, "31");
    assert.equal(conRnc.buyer?.taxId, "131000111");
    assert.equal(sinRnc.invoiceType, "32");
    assert.equal("buyer" in sinRnc, false);
  });
});

describe("QR DGII", () => {
  it("E31 incluye comprador y fechas", () => {
    const url = urlQrEcf({
      tipo: "E31",
      rncEmisor: "130000000",
      encf: "E310000000001",
      rncComprador: "101010101",
      fechaEmision: "12-11-2026",
      montoTotal: 177,
      fechaFirma: "12-11-2026 15:04:05",
      codigoSeguridad: "AB12CD",
      baseUrl: QR_BASE,
    });
    const params = new URL(url).searchParams;
    assert.deepEqual([...params.keys()], [
      "RncEmisor",
      "ENCF",
      "RncComprador",
      "FechaEmision",
      "MontoTotal",
      "FechaFirma",
      "CodigoSeguridad",
    ]);
    assert.equal(params.get("MontoTotal"), "177.00");
    assert.equal(params.get("CodigoSeguridad"), "AB12CD");
  });

  it("E32 menor a 250000 solo lleva cuatro datos", () => {
    const url = urlQrEcf({
      tipo: "E32",
      rncEmisor: "130000000",
      encf: "E320000000001",
      montoTotal: 177,
      codigoSeguridad: codigoSeguridadDesdeFirma("XYZ123RESTO"),
      rncComprador: "no-debe-salir",
      fechaEmision: "12-11-2026",
      baseUrl: QR_BASE,
    });
    const params = new URL(url).searchParams;
    assert.deepEqual([...params.keys()], [
      "RncEmisor",
      "ENCF",
      "MontoTotal",
      "CodigoSeguridad",
    ]);
    assert.equal(params.get("CodigoSeguridad"), "XYZ123");
    assert.equal(params.get("RncComprador"), null);
  });
});
