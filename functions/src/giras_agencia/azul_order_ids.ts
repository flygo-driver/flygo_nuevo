import { createHash } from "node:crypto";

/** Doc id estable en `pagos_azul_gira`. */
export function pagoAzulGiraDocId(poolId: string, reservaId: string): string {
  const p = poolId.replace(/[^a-zA-Z0-9]/g, "").slice(0, 28) || "POOL";
  const r = reservaId.replace(/[^a-zA-Z0-9]/g, "").slice(0, 28) || "RES";
  return `azul_gira_${p}_${r}`;
}

/** AZUL Payment Page: OrderNumber alfanumérico (sin guiones), máx ~30. */
function azulOrderAlnum(raw: string, max: number): string {
  return raw.replace(/[^a-zA-Z0-9]/g, "").slice(0, max) || "X";
}

/** Order id AZUL para reserva pool/gira (no colisiona con viaje ni recarga). */
export function buildAzulOrderIdPoolReserva(
  poolId: string,
  reservaId: string,
  montoCents: number,
  useStub: boolean,
): string {
  const slugP = azulOrderAlnum(poolId, 10);
  const slugR = azulOrderAlnum(reservaId, 10);
  if (useStub) {
    return `GIRASTUB${slugP}${slugR}`.slice(0, 30);
  }
  const hash = createHash("sha256")
    .update(`gira|${poolId}|${reservaId}|${montoCents}`)
    .digest("hex")
    .slice(0, 10)
    .toUpperCase();
  return `GIRA${slugP}${slugR}${hash}`.slice(0, 30);
}

/** Órdenes viejas con guiones o prefijos STUB-GIRA no pasan validación AZUL. */
export function azulOrderIdGiraDebeRegenerarse(azulOrderId: string): boolean {
  const o = String(azulOrderId ?? "").trim();
  if (!o) return true;
  if (o.includes("-")) return true;
  return o.startsWith("STUB-GIRA") || o.startsWith("AZUL-GIRA");
}

export function esAzulOrderIdGiraPool(azulOrderId: string): boolean {
  const o = String(azulOrderId ?? "").trim().toUpperCase();
  return (
    o.startsWith("GIRA") ||
    o.startsWith("AZUL-GIRA-") ||
    o.startsWith("STUB-GIRA-")
  );
}