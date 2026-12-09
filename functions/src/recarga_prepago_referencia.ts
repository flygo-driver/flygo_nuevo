/**
 * Referencia única por recarga prepago (transferencia a cuenta RAI).
 * Formato: RAI-R-{slug8}-{checksum2}
 */

const FORMATO = /^RAI-R-[A-Z0-9]{1,8}-[0-9A-F]{2}$/;

function slug8(id: string): string {
  const raw = (id.length <= 8 ? id : id.slice(0, 8)).toUpperCase();
  const clean = raw.replace(/[^A-Z0-9]/g, "");
  return (clean || "R").slice(0, 8);
}

function checksum2Hex(seed: string): string {
  let sum = 0;
  for (let i = 0; i < seed.length; i++) {
    sum = (sum + seed.charCodeAt(i)) & 0xff;
  }
  return sum.toString(16).padStart(2, "0").toUpperCase();
}

export function generarReferenciaRecargaPrepago(recargaId: string): string {
  const id = String(recargaId ?? "").trim();
  if (!id) throw new Error("recargaId vacío");
  return `RAI-R-${slug8(id)}-${checksum2Hex(id)}`;
}

export function esReferenciaRecargaPrepagoValida(raw: unknown): boolean {
  const ref = String(raw ?? "").trim().toUpperCase();
  return ref.length > 0 && FORMATO.test(ref);
}