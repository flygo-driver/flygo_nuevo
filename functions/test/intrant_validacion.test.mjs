import test from "node:test";
import assert from "node:assert/strict";
import { evaluarCumplimientoIntrant } from "../lib/intrant/intrant_validacion.js";

test("sin datos → no cumple", () => {
  const { cumple, errores } = evaluarCumplimientoIntrant({});
  assert.equal(cumple, false);
  assert.ok(errores.length >= 3);
});

test("expediente mínimo aprobado → cumple", () => {
  const u = {
    intrantCarnet: {
      numero: "CAR-12345",
      fechaVencimiento: "2030-12-31",
      estado: "vigente",
      urlArchivo: "https://example.com/carnet.jpg",
    },
    intrantDocumentos: {
      cedula: "https://example.com/ced.jpg",
      licencia: {
        numero: "L-1",
        url: "https://example.com/lic.jpg",
      },
      antecedentesPenales: { url: "https://example.com/ap.jpg" },
      antidoping: {
        url: "https://example.com/ad.jpg",
        resultado: "negativo",
      },
    },
    intrantVehiculo: {
      placa: "ABC123",
      chasis: "CHS999",
      seguro: {
        poliza: "POL1",
        url: "https://example.com/seg.jpg",
      },
    },
    intrantCesionCuenta: {
      verificado: true,
      estado: "aprobado",
    },
  };
  const { cumple } = evaluarCumplimientoIntrant(u);
  assert.equal(cumple, true);
});