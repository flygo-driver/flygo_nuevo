import test from "node:test";
import assert from "node:assert/strict";
import {
  esAcuerdoIdempotente,
  esRolTaxistaBola,
  montoDentroDeRangoBola,
  montoDentroDeRangoContraofertaBola,
} from "../lib/bola_pueblo_acuerdo_logic.js";

test("montoDentroDeRangoBola acepta límites y rechaza fuera", () => {
  assert.equal(montoDentroDeRangoBola(100, 80, 120), true);
  assert.equal(montoDentroDeRangoBola(80, 80, 120), true);
  assert.equal(montoDentroDeRangoBola(120, 80, 120), true);
  assert.equal(montoDentroDeRangoBola(79.99, 80, 120), false);
  assert.equal(montoDentroDeRangoBola(120.01, 80, 120), false);
  assert.equal(montoDentroDeRangoBola(50, 0, 0), true);
});

test("montoDentroDeRangoContraofertaBola permite hasta +25% sobre max", () => {
  assert.equal(montoDentroDeRangoContraofertaBola(100, 80, 100), true);
  assert.equal(montoDentroDeRangoContraofertaBola(125, 80, 100), true);
  assert.equal(montoDentroDeRangoContraofertaBola(125.01, 80, 100), false);
  assert.equal(montoDentroDeRangoContraofertaBola(79, 80, 100), false);
});

test("esAcuerdoIdempotente mismo actor y oferta", () => {
  const pub = {
    estado: "acordada",
    ofertaAceptadaId: "of1",
    createdByUid: "cli1",
    uidTaxista: "tx1",
    uidCliente: "cli1",
  };
  assert.equal(esAcuerdoIdempotente(pub, "of1", "cli1"), true);
  assert.equal(esAcuerdoIdempotente(pub, "of1", "tx1"), true);
  assert.equal(esAcuerdoIdempotente(pub, "of2", "cli1"), false);
  assert.equal(esAcuerdoIdempotente({ ...pub, estado: "abierta" }, "of1", "cli1"), false);
});

test("esRolTaxistaBola", () => {
  assert.equal(esRolTaxistaBola("taxista"), true);
  assert.equal(esRolTaxistaBola("driver"), true);
  assert.equal(esRolTaxistaBola("cliente"), false);
});