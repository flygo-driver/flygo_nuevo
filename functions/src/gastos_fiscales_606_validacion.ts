/** Validaciones básicas Formato 606 — República Dominicana. */

export function soloDigitos(valor: string): string {
  return valor.replace(/\D/g, "");
}

export function validarRncOCedulaProveedor(raw: unknown): {
  ok: boolean;
  normalizado: string;
  error?: string;
} {
  const normalizado = soloDigitos(String(raw ?? "").trim());
  if (normalizado.length === 9) {
    return { ok: true, normalizado };
  }
  if (normalizado.length === 11) {
    return { ok: true, normalizado };
  }
  return {
    ok: false,
    normalizado,
    error: "RNC (9 dígitos) o cédula (11 dígitos) inválidos.",
  };
}

export function validarNcfGasto(raw: unknown): {
  ok: boolean;
  normalizado: string;
  error?: string;
} {
  const normalizado = String(raw ?? "")
    .trim()
    .toUpperCase()
    .replace(/\s+/g, "");
  if (normalizado.length === 0) {
    return { ok: false, normalizado, error: "NCF requerido." };
  }
  // Serie B clásica: 11 caracteres (ej. B0100000001).
  const serieB =
    normalizado.length === 11 && /^[A-Z]\d{2}\d{8}$/.test(normalizado);
  // e-NCF serie E: 13 caracteres (ej. E310000000001).
  const serieE =
    normalizado.length === 13 &&
    normalizado.startsWith("E") &&
    /^E\d{12}$/.test(normalizado);
  if (serieB || serieE) {
    return { ok: true, normalizado };
  }
  return {
    ok: false,
    normalizado,
    error:
      "NCF inválido: use serie B (11 caracteres) o e-NCF serie E (13 caracteres).",
  };
}

export function extensionPermitida606(
  contentType: string,
  fileName: string,
): string | null {
  const ct = contentType.trim().toLowerCase();
  const name = fileName.trim().toLowerCase();
  if (ct.startsWith("image/jpeg") || name.endsWith(".jpg") || name.endsWith(".jpeg")) {
    return "jpg";
  }
  if (ct.startsWith("image/png") || name.endsWith(".png")) {
    return "png";
  }
  if (ct === "application/pdf" || name.endsWith(".pdf")) {
    return "pdf";
  }
  if (
    ct === "application/xml" ||
    ct === "text/xml" ||
    name.endsWith(".xml")
  ) {
    return "xml";
  }
  return null;
}

export function nombreAdjunto606(params: {
  anio: number;
  mes: number;
  rncDigitos: string;
  ncf: string;
  ext: string;
}): string {
  const yyyymm = `${params.anio}${String(params.mes).padStart(2, "0")}`;
  const rnc = params.rncDigitos.replace(/\D/g, "").slice(0, 20);
  const ncf = params.ncf.replace(/[^A-Za-z0-9]/g, "").slice(0, 24);
  const ext = params.ext.replace(/^\./, "").toLowerCase().slice(0, 8);
  return `${yyyymm}_${rnc}_${ncf}.${ext}`;
}