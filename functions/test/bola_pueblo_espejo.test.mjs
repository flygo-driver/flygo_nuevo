import test from "node:test";
import assert from "node:assert/strict";
import {
  BOLA_ESPEJO_ERROR_CODE,
  MSG_BOLA_ESPEJO_NO_CREADO,
  buildDatosViajeEspejoBolaInicial,
  patchRevertirAcuerdoBolaPorFalloEspejo,
  pubTieneCoordsEspejoBola,
  viajeEspejoBolaUtilizable,
} from "../lib/bola_pueblo_espejo_logic.js";

test("pubTieneCoordsEspejoBola exige coords válidas", () => {
  assert.equal(
    pubTieneCoordsEspejoBola({
      origenLat: 18.48,
      origenLon: -69.93,
      destinoLat: 18.45,
      destinoLon: -69.91,
    }),
    true,
  );
  assert.equal(pubTieneCoordsEspejoBola({ origenLat: 0, origenLon: 0 }), false);
  assert.equal(
    pubTieneCoordsEspejoBola({
      origenLat: 18.48,
      origenLon: -69.93,
      destinoLat: 18.45,
    }),
    false,
  );
});

test("viajeEspejoBolaUtilizable rechaza terminales y otros servicios", () => {
  assert.equal(
    viajeEspejoBolaUtilizable({ tipoServicio: "bola_ahorro", estado: "pendiente" }),
    true,
  );
  assert.equal(
    viajeEspejoBolaUtilizable({ tipoServicio: "bola_ahorro", estado: "cancelado" }),
    false,
  );
  assert.equal(
    viajeEspejoBolaUtilizable({ tipoServicio: "normal", estado: "pendiente" }),
    false,
  );
  assert.equal(
    viajeEspejoBolaUtilizable({ tipoServicio: "bola_ahorro", completado: true }),
    false,
  );
});

test("buildDatosViajeEspejoBolaInicial crea viaje bola_ahorro enlazado", () => {
  const nowMs = Date.parse("2026-06-01T12:00:00.000Z");
  const pub = {
    origen: "A",
    destino: "B",
    origenLat: 18.48,
    origenLon: -69.93,
    destinoLat: 18.45,
    destinoLon: -69.91,
    fechaSalida: { toMillis: () => nowMs + 10 * 60_000 },
    distanciaKm: 12.5,
    tipoVehiculoPreferido: "sedan",
  };
  const doc = buildDatosViajeEspejoBolaInicial({
    viajeId: "v1",
    bolaId: "bola1",
    uidCliente: "cli1",
    pub,
    montoPrecioRd: 350,
    comisionPctLabel: 10,
    pinCliente: "123456",
    nowMs,
  });
  assert.equal(doc.id, "v1");
  assert.equal(doc.bolaPuebloId, "bola1");
  assert.equal(doc.tipoServicio, "bola_ahorro");
  assert.equal(doc.uidCliente, "cli1");
  assert.equal(doc.bolaNegociacionAbierta, true);
  assert.equal(doc.precio, 350);
  assert.equal(doc.tipoVehiculoSolicitado, "sedan");
  assert.equal(doc.esAhora, true);
});

test("patchRevertirAcuerdoBolaPorFalloEspejo vuelve a abierta y limpia acuerdo", () => {
  const patch = patchRevertirAcuerdoBolaPorFalloEspejo("of1");
  assert.equal(patch.estado, "abierta");
  assert.equal(patch.ofertaAceptadaId, "");
  assert.equal(patch.ofertaAceptadaFallidaId, "of1");
  assert.equal(patch.ultimoErrorAcuerdoEspejo, MSG_BOLA_ESPEJO_NO_CREADO);
  assert.equal(patch.errorSyncViajeEspejo, false);
});

test("constantes de error espejo", () => {
  assert.equal(BOLA_ESPEJO_ERROR_CODE, "bola_espejo_no_creado");
  assert.match(MSG_BOLA_ESPEJO_NO_CREADO, /Aceptar/);
});