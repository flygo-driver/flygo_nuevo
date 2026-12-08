import test from "node:test";
import assert from "node:assert/strict";
import {
  proyectarDebitoComisionPrepagoRd,
  resolverEstadoIncidenciaComisionPrepagoTrasDebito,
} from "../lib/taxista_prepago_ledger.js";

test("proyectarDebitoComisionPrepagoRd — todo desde prepago", () => {
  const proj = proyectarDebitoComisionPrepagoRd({
    comisionRd: 180,
    comisionPendiente: 0,
    saldoPrepagoComisionRd: 500,
    saldoReservadoParaGiras: 0,
  });
  assert.equal(proj.desdePrepagoRd, 180);
  assert.equal(proj.desdeDeudaRd, 0);
  assert.equal(proj.saldoPrepagoDespues, 320);
  assert.equal(proj.comisionPendienteDespues, 0);
});

test("proyectarDebitoComisionPrepagoRd — saldo insuficiente genera deuda", () => {
  const proj = proyectarDebitoComisionPrepagoRd({
    comisionRd: 360,
    comisionPendiente: 0,
    saldoPrepagoComisionRd: 200,
    saldoReservadoParaGiras: 0,
  });
  assert.equal(proj.desdePrepagoRd, 200);
  assert.equal(proj.desdeDeudaRd, 160);
  assert.equal(proj.saldoPrepagoDespues, 0);
  assert.equal(proj.comisionPendienteDespues, 160);
});

test("proyectarDebitoComisionPrepagoRd — respeta reserva de giras", () => {
  const proj = proyectarDebitoComisionPrepagoRd({
    comisionRd: 100,
    comisionPendiente: 0,
    saldoPrepagoComisionRd: 300,
    saldoReservadoParaGiras: 250,
  });
  assert.equal(proj.desdePrepagoRd, 50);
  assert.equal(proj.desdeDeudaRd, 50);
  assert.equal(proj.saldoPrepagoDespues, 250);
});

test("resolverEstadoIncidenciaComisionPrepagoTrasDebito — cobrada_deuda tras impago sin saldo", () => {
  const estado = resolverEstadoIncidenciaComisionPrepagoTrasDebito({
    aplicaPrepago: true,
    alreadyHadLedger: false,
    primerGratis: false,
    comisionRd: 360,
    comisionPendienteAntes: 0,
    saldoPrepagoAntes: 50,
    billeData: { saldoReservadoParaGiras: 0 },
  });
  assert.equal(estado, "cobrada_deuda");
  const proj = proyectarDebitoComisionPrepagoRd({
    comisionRd: 360,
    comisionPendiente: 0,
    saldoPrepagoComisionRd: 50,
  });
  assert.ok(
    proj.comisionPendienteDespues > 0,
    "deuda pendiente habilita bloqueo operativo vía syncTaxistaBloqueoOperativo",
  );
});

test("resolverEstadoIncidenciaComisionPrepagoTrasDebito — tarjeta no aplica prepago", () => {
  assert.equal(
    resolverEstadoIncidenciaComisionPrepagoTrasDebito({
      aplicaPrepago: false,
      alreadyHadLedger: false,
      primerGratis: false,
      comisionRd: 0,
      comisionPendienteAntes: 0,
      saldoPrepagoAntes: 0,
      billeData: {},
    }),
    "no_aplica_prepago",
  );
});

test("resolverEstadoIncidenciaComisionPrepagoTrasDebito — idempotencia al cerrar", () => {
  assert.equal(
    resolverEstadoIncidenciaComisionPrepagoTrasDebito({
      aplicaPrepago: true,
      alreadyHadLedger: true,
      primerGratis: false,
      comisionRd: 180,
      comisionPendienteAntes: 0,
      saldoPrepagoAntes: 500,
      billeData: {},
    }),
    "ya_cobrada_en_cierre",
  );
});