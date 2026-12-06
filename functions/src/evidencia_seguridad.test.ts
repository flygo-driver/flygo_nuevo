import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  normalizarStoragePath,
  storagePathEsperado,
} from "./evidencia_seguridad.js";

describe("evidencia seguridad", () => {
  it("ruta de storage esperada", () => {
    assert.equal(
      storagePathEsperado("v1", "cliente123"),
      "evidencias_viajes/v1/cliente123.mp4",
    );
  });

  it("normaliza solo rutas válidas", () => {
    const ok = normalizarStoragePath(
      "v1",
      "u1",
      "evidencias_viajes/v1/u1.mp4",
    );
    assert.equal(ok, "evidencias_viajes/v1/u1.mp4");
    assert.equal(normalizarStoragePath("v1", "u1", "otro/path.mp4"), "");
    assert.equal(
      normalizarStoragePath("v1", "u2", "evidencias_viajes/v1/u1.mp4"),
      "",
    );
  });
});
