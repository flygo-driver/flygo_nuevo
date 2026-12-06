import { normalizarTipoVehiculo } from "./viaje_precio_tipo_vehiculo.js";

type AnyMap = Record<string, unknown>;

function esEtiquetaGenericaPool(t: string): boolean {
  const u = t.toUpperCase();
  return (
    u.includes("NORMAL") ||
    u.includes("🏝") ||
    u.includes("🛵") ||
    u.includes("💚") ||
    u.includes("AHORRA")
  );
}

/** Misma regla que `lib/utils/vehiculo_solicitado_pool.dart`. */
export function tipoSolicitadoDesdeViaje(data: AnyMap): string {
  const desdeCampo = normalizarTipoVehiculo(data.tipoVehiculoSolicitado);
  if (desdeCampo && desdeCampo !== "motor" && !esEtiquetaGenericaPool(desdeCampo)) {
    return desdeCampo;
  }
  const desdeOriginal = normalizarTipoVehiculo(data.tipoVehiculoOriginal);
  if (
    !desdeOriginal ||
    desdeOriginal === "motor" ||
    esEtiquetaGenericaPool(desdeOriginal)
  ) {
    return "";
  }
  return desdeOriginal;
}

export function conductorPuedeTomarPorVehiculo(
  viajeData: AnyMap,
  tipoVehiculoConductor: unknown,
): boolean {
  const tipoServicio = String(viajeData.tipoServicio ?? "normal")
    .trim()
    .toLowerCase();
  if (tipoServicio === "motor" || tipoServicio === "turismo") return true;

  const solicitado = tipoSolicitadoDesdeViaje(viajeData);
  if (!solicitado) return true;

  const conductor = normalizarTipoVehiculo(tipoVehiculoConductor);
  if (!conductor) return false;

  return solicitado === conductor;
}