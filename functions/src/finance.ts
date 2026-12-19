import { FieldValue, getFirestore } from "firebase-admin/firestore";
import {
  ledgerComisionViajeEfectivoCf,
  comisionViajeEfectivoLedgerRef,
  comisionBolaPuebloLedgerRef,
  negocioAliadoViajeGratisLedgerRef,
  debitarComisionBolaPuebloEnTx,
  debitarComisionViajePrepagoEnTx,
  cobrarComisionViajePrepagoEnImpagoEnTx,
} from "./taxista_prepago_ledger.js";
import type { DocumentSnapshot, Transaction } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { logger } from "firebase-functions";

import {
  aplicarCierreNegocioAliadoEnTx,
  acreditarPrepagoViajeGratisNegocioAliadoEnTx,
  precioNominalCentsDesdeViaje,
  promoNegocioAliadoVigente,
  resolverComisionPctNegocioAliado,
  viajeEsNegocioAliadoReferido,
  negocioAliadoEximePrimerEfectivoGratis,
} from "./negocio_aliado_viaje.js";
import { logAdminAudit } from "./audit.js";
import { comisionCentsDesdePrecioCents, getComisionViajePorcentajeCached, getComisionPorMetodoCached } from "./comision_viaje_pct.js";
import { getComisionCorporativoPorcentajeCached, liquidacionCentsCorporativoDesdeViaje } from "./corporativo_tarifa_config.js";
import {
  aplicarIncentivoComisionEnFinalizar,
  getComisionIncentivosTaxistaConfigCached,
  statsDocRef,
} from "./comision_incentivos_taxista.js";
import { assertMultiparadaCompletaParaFinalizar, esCorporativoModoInformativo } from "./multiparada.js";
import { precioSoloIdaCents } from "./viaje_ida_vuelta.js";
import {
  elegibleLiquidacionSemanalCache,
  esElegibleLiquidacionSemanal,
  metodoPagoNormalizado,
  metodoPagoNormalizadoDesde,
} from "./liquidacion_semanal_viaje.js";
import { assertTaxistaAptoParaClaimPool, taxistaAprobadoParaOperarPool } from "./taxista_operacion_gate.js";
import { evaluarVehiculoTurismoEnChofer } from "./turismo_asignacion_logic.js";
import { conductorPuedeTomarPorVehiculo } from "./vehiculo_solicitado_pool.js";
import { resolverPinCliente } from "./cliente_pin_seguridad.js";
import {
  PREPAGO_INSUFICIENTE_COMISION_VIAJE,
  prepagoInsuficienteParaViajeEfectivo,
  viajeAplicaComisionPrepago,
} from "./prepago_comision_viaje.js";
import {
  calcularPatchConfirmarCobroEfectivo,
  metodoViajeEsEfectivo,
  simularLimpiezaDeudaCliente,
  validarActorConfirmarCobroEfectivo,
} from "./confirmar_cobro_efectivo_taxista_logic.js";

const db = () => getFirestore();
const messaging = () => getMessaging();

/** Mismo canal Android que otros pushes al conductor (ver scheduled_pool_notify). */
const ANDROID_CHANNEL_TAXISTA = "rai_driver_notifications";

/** Deuda legacy `comisionPendiente` (ya no crece con viajes nuevos): al llegar aquí se bloquea. */
const UMBRAL_COMISION_LEGACY_RD = 500;
/** Tope de deuda acumulada por comisiones de pool pendientes de validar por admin. */
const UMBRAL_DEUDA_POOL_RD = 500;
/** Tras el primer viaje gratis, hace falta este saldo prepago mínimo para pool / tomar viajes. */
const MIN_SALDO_PREPAGO_COMISION_RD = 200;
/** Aviso preventivo antes del bloqueo por prepago. */
const UMBRAL_AVISO_PREVENTIVO_PREPAGO_RD = 250;
const COMISION_PREPAGO_CONFIG_TTL_MS = 60_000;

let _cfgCache: {
  loadedAt: number;
  minimoOperativoRd: number;
  umbralPreventivoRd: number;
  permitirViajeConPrepagoParcial: boolean;
} | null = null;

/** Tras cambio admin en config/comision_prepago (config_admin.ts). */
export function invalidateComisionPrepagoConfigCache(): void {
  _cfgCache = null;
}

let _financeCfgCache: {
  loadedAt: number;
  excluirEfectivoDePagoSemanal: boolean;
  useLiquidacionesSemanales: boolean;
  escrituraPagosTaxistasLegacy: boolean;
  generarLiquidacionesSemanalesAuto: boolean;
  transferenciaRecaudoEnCuentaRai: boolean;
  conciliacionAutomaticaHabilitada: boolean;
  transferenciaExigeVerificadoParaFinalizar: boolean;
  qrRecaudoPopularHabilitado: boolean;
  pagosConTarjetaAzulHabilitados: boolean;
  recargaPrepagoAzulHabilitados: boolean;
  azulEcommerceValidacionActiva: boolean;
  azulEcommerceValidacionUids: string[];
} | null = null;

type AnyMap = Record<string, unknown>;

function toCents(v: unknown): number {
  if (typeof v === "number" && Number.isFinite(v)) return Math.round(v * 100);
  return 0;
}

function fromCents(c: number): number {
  return c / 100;
}

function roleFromUserDoc(data: AnyMap | undefined): string {
  if (!data) return "";
  const rol = data.rol;
  return typeof rol === "string" ? rol : "";
}

function comisionPendienteRdFromBilletera(data: AnyMap | undefined): number {
  if (!data) return 0;
  const v = data.comisionPendiente;
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
  }
  return 0;
}

function saldoPrepagoRdFromBilletera(data: AnyMap | undefined): number {
  if (!data) return 0;
  const v = data.saldoPrepagoComisionRd;
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
  }
  return 0;
}

function saldoReservadoGirasRdFromBilletera(data: AnyMap | undefined): number {
  if (!data) return 0;
  const v = data.saldoReservadoParaGiras;
  if (typeof v === "number" && Number.isFinite(v)) return Math.max(0, v);
  if (typeof v === "string") {
    const n = Number(v);
    return Number.isFinite(n) ? Math.max(0, n) : 0;
  }
  return 0;
}

/** Prepago disponible para viajes normales + giras (prepago − reservado en giras). */
function saldoDisponiblePrepagoRdFromBilletera(data: AnyMap | undefined): number {
  const prep = saldoPrepagoRdFromBilletera(data);
  const res = saldoReservadoGirasRdFromBilletera(data);
  return Math.max(0, prep - res);
}

/** Snapshot inmutable en `viajes` al cierre: perfil bancario + cédula del taxista. */
function snapshotPerfilTaxistaParaFactura(uData: AnyMap | undefined): {
  bancoTaxista: string;
  numeroCuentaTaxista: string;
  tipoCuentaTaxista: string;
  titularCuentaTaxista: string;
  ciTaxista: string;
} {
  const u = uData ?? {};
  return {
    bancoTaxista: String(u.banco ?? "").trim(),
    numeroCuentaTaxista: String(u.numeroCuenta ?? "").trim(),
    tipoCuentaTaxista: String(u.tipoCuenta ?? "").trim(),
    titularCuentaTaxista: String(u.titularCuenta ?? u.titular ?? "").trim(),
    ciTaxista: String(u.ciTaxista ?? u.cedula ?? u.cedulaTaxista ?? "").trim(),
  };
}

function numOr(n: unknown, fallback: number): number {
  if (typeof n === "number" && Number.isFinite(n)) return n;
  if (typeof n === "string") {
    const p = Number(n);
    if (Number.isFinite(p)) return p;
  }
  return fallback;
}

function financeBool(raw: unknown, defaultValue: boolean): boolean {
  if (raw === undefined || raw === null) return defaultValue;
  return raw === true;
}

/** `config/finance` — flags financieros (Fase 1 + PR2). */
export async function getFinanceConfig(): Promise<{
  excluirEfectivoDePagoSemanal: boolean;
  useLiquidacionesSemanales: boolean;
  escrituraPagosTaxistasLegacy: boolean;
  generarLiquidacionesSemanalesAuto: boolean;
  transferenciaRecaudoEnCuentaRai: boolean;
  conciliacionAutomaticaHabilitada: boolean;
  transferenciaExigeVerificadoParaFinalizar: boolean;
  qrRecaudoPopularHabilitado: boolean;
  pagosConTarjetaAzulHabilitados: boolean;
  recargaPrepagoAzulHabilitados: boolean;
  azulEcommerceValidacionActiva: boolean;
  azulEcommerceValidacionUids: string[];
}> {
  const now = Date.now();
  if (_financeCfgCache && now - _financeCfgCache.loadedAt < COMISION_PREPAGO_CONFIG_TTL_MS) {
    return {
      excluirEfectivoDePagoSemanal: _financeCfgCache.excluirEfectivoDePagoSemanal,
      useLiquidacionesSemanales: _financeCfgCache.useLiquidacionesSemanales,
      escrituraPagosTaxistasLegacy: _financeCfgCache.escrituraPagosTaxistasLegacy,
      generarLiquidacionesSemanalesAuto: _financeCfgCache.generarLiquidacionesSemanalesAuto,
      transferenciaRecaudoEnCuentaRai: _financeCfgCache.transferenciaRecaudoEnCuentaRai,
      conciliacionAutomaticaHabilitada: _financeCfgCache.conciliacionAutomaticaHabilitada,
      transferenciaExigeVerificadoParaFinalizar:
        _financeCfgCache.transferenciaExigeVerificadoParaFinalizar,
      qrRecaudoPopularHabilitado: _financeCfgCache.qrRecaudoPopularHabilitado,
      pagosConTarjetaAzulHabilitados: _financeCfgCache.pagosConTarjetaAzulHabilitados,
      recargaPrepagoAzulHabilitados: _financeCfgCache.recargaPrepagoAzulHabilitados,
      azulEcommerceValidacionActiva: _financeCfgCache.azulEcommerceValidacionActiva,
      azulEcommerceValidacionUids: _financeCfgCache.azulEcommerceValidacionUids,
    };
  }
  try {
    const snap = await db().collection("config").doc("finance").get();
    const data = (snap.data() ?? {}) as AnyMap;
    const cfg = {
      excluirEfectivoDePagoSemanal: financeBool(data.excluirEfectivoDePagoSemanal, true),
      useLiquidacionesSemanales: financeBool(data.useLiquidacionesSemanales, false),
      escrituraPagosTaxistasLegacy: financeBool(data.escrituraPagosTaxistasLegacy, true),
      generarLiquidacionesSemanalesAuto: financeBool(data.generarLiquidacionesSemanalesAuto, false),
      transferenciaRecaudoEnCuentaRai: financeBool(data.transferenciaRecaudoEnCuentaRai, false),
      conciliacionAutomaticaHabilitada: financeBool(data.conciliacionAutomaticaHabilitada, false),
      transferenciaExigeVerificadoParaFinalizar: financeBool(
        data.transferenciaExigeVerificadoParaFinalizar,
        false,
      ),
      qrRecaudoPopularHabilitado: financeBool(data.qrRecaudoPopularHabilitado, false),
      pagosConTarjetaAzulHabilitados: financeBool(data.pagosConTarjetaAzulHabilitados, false),
      recargaPrepagoAzulHabilitados: financeBool(data.recargaPrepagoAzulHabilitados, false),
      azulEcommerceValidacionActiva: financeBool(data.azulEcommerceValidacionActiva, false),
      azulEcommerceValidacionUids: Array.isArray(data.azulEcommerceValidacionUids)
        ? (data.azulEcommerceValidacionUids as unknown[])
            .map((x) => String(x ?? "").trim())
            .filter((x) => x.length > 0)
        : [],
    };
    _financeCfgCache = { loadedAt: now, ...cfg };
    return cfg;
  } catch (e) {
    console.error("[getFinanceConfig]", e);
    return {
      excluirEfectivoDePagoSemanal: true,
      useLiquidacionesSemanales: false,
      escrituraPagosTaxistasLegacy: true,
      generarLiquidacionesSemanalesAuto: false,
      transferenciaRecaudoEnCuentaRai: false,
      conciliacionAutomaticaHabilitada: false,
      transferenciaExigeVerificadoParaFinalizar: false,
      qrRecaudoPopularHabilitado: false,
      pagosConTarjetaAzulHabilitados: false,
      recargaPrepagoAzulHabilitados: false,
      azulEcommerceValidacionActiva: false,
      azulEcommerceValidacionUids: [],
    };
  }
}

/** PR2: bloquea approve/reject legacy cuando liquidaciones semanales está activo. */
async function assertLegacyPagosTaxistasFlowsDisabled(): Promise<void> {
  const { useLiquidacionesSemanales } = await getFinanceConfig();
  if (useLiquidacionesSemanales) {
    throw new HttpsError(
      "failed-precondition",
      "El flujo legacy pagos_taxistas está deshabilitado. Use aprobarLiquidacionSemanal.",
    );
  }
}

export async function getComisionPrepagoConfig(): Promise<{
  minimoOperativoRd: number;
  umbralPreventivoRd: number;
  permitirViajeConPrepagoParcial: boolean;
}> {
  const now = Date.now();
  if (_cfgCache && now - _cfgCache.loadedAt < COMISION_PREPAGO_CONFIG_TTL_MS) {
    return {
      minimoOperativoRd: _cfgCache.minimoOperativoRd,
      umbralPreventivoRd: _cfgCache.umbralPreventivoRd,
      permitirViajeConPrepagoParcial: _cfgCache.permitirViajeConPrepagoParcial,
    };
  }
  try {
    const snap = await db().collection("config").doc("comision_prepago").get();
    const data = (snap.data() ?? {}) as AnyMap;
    const minimoOperativoRd = numOr(data.minimoOperativoRd, MIN_SALDO_PREPAGO_COMISION_RD);
    const umbralPreventivoRd = numOr(data.umbralPreventivoRd, UMBRAL_AVISO_PREVENTIVO_PREPAGO_RD);
    // Prepago estricto por defecto: solo ADM puede abrir el modo parcial poniendo
    // explícitamente `permitirViajeConPrepagoParcial: true`.
    const permitirViajeConPrepagoParcial = data.permitirViajeConPrepagoParcial === true;
    _cfgCache = {
      loadedAt: now,
      minimoOperativoRd,
      umbralPreventivoRd,
      permitirViajeConPrepagoParcial,
    };
    return { minimoOperativoRd, umbralPreventivoRd, permitirViajeConPrepagoParcial };
  } catch (e) {
    console.error("[getComisionPrepagoConfig]", e);
    // Ante fallo de lectura el valor seguro es el estricto (no regalar comisión).
    return {
      minimoOperativoRd: MIN_SALDO_PREPAGO_COMISION_RD,
      umbralPreventivoRd: UMBRAL_AVISO_PREVENTIVO_PREPAGO_RD,
      permitirViajeConPrepagoParcial: false,
    };
  }
}

/**
 * Pool / aceptar viaje: bloqueo operativo prepago.
 * - Cualquier `comisionPendiente` > 0 → bloqueo inmediato.
 * - Modo estricto: saldo < mínimo operativo (RD$200) → bloqueo.
 * - Modo parcial (`permitirViajeConPrepagoParcial`): solo bloquea si saldo disponible = 0.
 */
function bloqueoOperativoPrepago(
  data: AnyMap | undefined,
  minimoOperativoRd: number = MIN_SALDO_PREPAGO_COMISION_RD,
  permitirViajeConPrepagoParcial: boolean = false,
): boolean {
  const pend = comisionPendienteRdFromBilletera(data);
  if (pend > 1e-6) return true;
  if (data?.primerViajeComisionGratisConsumido !== true) return false;
  const disp = saldoDisponiblePrepagoRdFromBilletera(data);
  if (permitirViajeConPrepagoParcial) {
    return disp <= 1e-9;
  }
  return disp + 1e-9 < minimoOperativoRd;
}

function comisionPendienteDesdeSnap(snap: DocumentSnapshot | undefined): number {
  if (!snap?.exists) return 0;
  return comisionPendienteRdFromBilletera(snap.data() as AnyMap | undefined);
}

function toDateFromUnknown(v: unknown): Date | null {
  if (v && typeof v === "object" && typeof (v as { toDate?: unknown }).toDate === "function") {
    try {
      return (v as { toDate: () => Date }).toDate();
    } catch (_) {
      return null;
    }
  }
  if (v instanceof Date) return v;
  if (typeof v === "string" || typeof v === "number") {
    const d = new Date(v);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  return null;
}

/** FCM a tokens en push_tokens/{uid} (misma convención que scheduled_pool_notify). No lanza si no hay tokens. */
async function enviarPushComisionTaxista(
  uid: string,
  title: string,
  body: string,
  dataType: string,
  extraData?: Record<string, string>,
): Promise<void> {
  const tokSnap = await db().collection("push_tokens").doc(uid).get();
  const raw = tokSnap.data()?.tokens;
  const tokens = Array.isArray(raw)
    ? raw.filter((t): t is string => typeof t === "string" && t.length > 10)
    : [];
  if (tokens.length === 0) return;

  await messaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    data: {
      type: dataType,
      click_action: "FLUTTER_NOTIFICATION_CLICK",
      ...(extraData ?? {}),
    },
    android: {
      notification: {
        channelId: ANDROID_CHANNEL_TAXISTA,
        sound: "default",
      },
    },
    apns: {
      payload: {
        aps: { sound: "default" },
      },
    },
  });
}

async function enviarPushAdminsComision(
  title: string,
  body: string,
  data: Record<string, string>,
): Promise<void> {
  const adminsSnap = await db().collection("usuarios").where("rol", "==", "admin").limit(80).get();
  if (adminsSnap.empty) return;

  for (const admin of adminsSnap.docs) {
    const uid = admin.id.trim();
    if (!uid) continue;
    try {
      const tokSnap = await db().collection("push_tokens").doc(uid).get();
      const raw = tokSnap.data()?.tokens;
      const tokens = Array.isArray(raw)
        ? raw.filter((t): t is string => typeof t === "string" && t.length > 10)
        : [];
      if (tokens.length === 0) continue;
      await messaging().sendEachForMulticast({
        tokens,
        notification: { title, body },
        data: {
          ...data,
          click_action: "FLUTTER_NOTIFICATION_CLICK",
        },
        android: {
          notification: {
            channelId: ANDROID_CHANNEL_TAXISTA,
            sound: "default",
          },
        },
        apns: {
          payload: {
            aps: { sound: "default" },
          },
        },
      });
    } catch (e) {
      console.error("[enviarPushAdminsComision]", uid, e);
    }
  }
}

function saldoPrepagoDesdeSnap(snap: DocumentSnapshot | undefined): number {
  if (!snap?.exists) return 0;
  return saldoPrepagoRdFromBilletera(snap.data() as AnyMap | undefined);
}

/** Aviso al cruzar por debajo del mínimo de saldo prepago (solo si ya no hay deuda legacy). */
async function notificarSaldoPrepagoInsuficiente(
  uid: string,
  pendDespues: number,
  saldoAntes: number,
  saldoDespues: number,
): Promise<void> {
  const eps = 1e-6;
  try {
    const cfg = await getComisionPrepagoConfig();
    const minimo = cfg.minimoOperativoRd;
    if (pendDespues > eps) return;
    if (saldoAntes + eps < minimo) return;
    if (saldoDespues + eps >= minimo) return;
    const pct = await getComisionViajePorcentajeCached();
    const pctLabel = Number.isInteger(pct) ? `${pct}` : pct.toFixed(1);
    await enviarPushComisionTaxista(
      uid,
      "Falta crédito prepago",
      `Tu saldo de comisión quedó en RD$${saldoDespues.toFixed(2)}. Recarga RD$${minimo.toFixed(0)} o más desde Mis pagos para seguir en pool y tomar viajes (el ${pctLabel}% de cada viaje RAI se descuenta de tu saldo).`,
      "taxista_prepago_comision_bajo_min",
    );
  } catch (e) {
    console.error("[notificarSaldoPrepagoInsuficiente]", uid, e);
  }
}

/** Aviso preventivo al taxista cuando cruza debajo del umbral de alerta (aún sin bloqueo). */
async function notificarSaldoPrepagoPreventivo(
  uid: string,
  pendDespues: number,
  saldoAntes: number,
  saldoDespues: number,
  prepagoActivo: boolean,
): Promise<void> {
  const eps = 1e-6;
  try {
    const cfg = await getComisionPrepagoConfig();
    const minimo = cfg.minimoOperativoRd;
    const umbralPreventivo = cfg.umbralPreventivoRd;
    if (!prepagoActivo) return;
    if (pendDespues > eps) return;
    if (saldoAntes + eps < umbralPreventivo) return;
    if (saldoDespues + eps >= umbralPreventivo) return;
    if (saldoDespues + eps < minimo) return;
    await enviarPushComisionTaxista(
      uid,
      "Tu saldo prepago está por agotarse",
      `Te quedan RD$${saldoDespues.toFixed(2)} de saldo prepago. Recarga pronto desde Mis pagos para evitar bloqueo (mínimo operativo RD$${minimo.toFixed(0)}).`,
      "taxista_prepago_comision_preventivo",
    );
  } catch (e) {
    console.error("[notificarSaldoPrepagoPreventivo]", uid, e);
  }
}

async function notificarComisionPendienteInmediata(
  uid: string,
  pendAntes: number,
  pendDespues: number,
): Promise<void> {
  const eps = 1e-6;
  try {
    if (pendAntes > eps || pendDespues <= eps) return;
    await enviarPushComisionTaxista(
      uid,
      "Cuenta suspendida — comisión pendiente",
      `Quedó RD$${pendDespues.toFixed(2)} en comisión pendiente. Deposita y envía comprobante en Mis pagos; al verificar el admin podrás volver a operar.`,
      "taxista_comision_pendiente_bloqueo",
    );
  } catch (e) {
    console.error("[notificarComisionPendienteInmediata]", uid, e);
  }
}

async function notificarLegacyComisionTope(uid: string, pendAntes: number, pendDespues: number): Promise<void> {
  const eps = 1e-6;
  try {
    if (pendAntes + eps < UMBRAL_COMISION_LEGACY_RD && pendDespues + eps >= UMBRAL_COMISION_LEGACY_RD) {
      await enviarPushComisionTaxista(
        uid,
        "Tope de comisión (histórico)",
        `Tienes RD$${pendDespues.toFixed(2)} en comisión pendiente (tope RD$${UMBRAL_COMISION_LEGACY_RD.toFixed(0)}). Deposita y envía comprobante en Mis pagos; al verificar el admin se regulariza.`,
        "taxista_comision_legacy_bloqueo_500",
      );
    }
  } catch (e) {
    console.error("[notificarLegacyComisionTope]", uid, e);
  }
}

/** Devuelve el valor final de `tienePagoPendiente` escrito en `usuarios`. */
async function syncTienePagoPendiente(uidTaxista: string): Promise<boolean> {
  const uid = uidTaxista.trim();
  if (!uid) {
    logger.warn("[syncTienePagoPendiente] uid vacío; omitido");
    return false;
  }
  const prepagoCfg = await getComisionPrepagoConfig();
  const billeSnap = await db().collection("billeteras_taxista").doc(uid).get();
  const bloqueoComision = bloqueoOperativoPrepago(
    billeSnap.data() as AnyMap | undefined,
    prepagoCfg.minimoOperativoRd,
    prepagoCfg.permitirViajeConPrepagoParcial,
  );
  // Deuda de pool pendiente de validación admin (acumulada por taxista).
  let deudaPoolPendienteRd = 0;
  try {
    deudaPoolPendienteRd = await sumarDeudaPoolPendienteRd(uid);
  } catch (e) {
    logger.warn("[syncTienePagoPendiente] consulta pool omitida", { uid, err: e });
  }
  const bloqueoPool = deudaPoolPendienteRd + 1e-9 >= UMBRAL_DEUDA_POOL_RD;
  // Misma regla + deuda pool: prepago bajo/legacy o deuda pool acumulada >= tope.
  const tienePagoPendiente = bloqueoComision || bloqueoPool;
  await db().collection("usuarios").doc(uid).set(
    {
      tienePagoPendiente,
      deudaPoolPendienteRd: Number(deudaPoolPendienteRd.toFixed(2)),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  return tienePagoPendiente;
}

/** Misma lógica que `refundGiraReservaPagoSemanal` / `cancelPoolTrip`, inlined para sync servidor. */
function numOr0Gira(v: unknown): number {
  if (typeof v === "number" && Number.isFinite(v)) return v;
  if (typeof v === "string") {
    const n = Number.parseFloat(v);
    return Number.isFinite(n) ? n : 0;
  }
  return 0;
}

async function devolverPrepagoGiraReservadaSiAplica(
  tx: Transaction,
  poolId: string,
  pool: AnyMap,
  motivoLedger: string,
): Promise<number> {
  const reserved = Math.max(0, numOr0Gira(pool.comisionGiraEstimadaRd));
  const etapa = String(pool.prepagoComisionEtapa ?? "").trim().toLowerCase();
  if (reserved <= 1e-9 || etapa !== "reservada_creacion") return 0;
  const owner = String(pool.ownerTaxistaId ?? "").trim();
  if (!owner) return 0;

  const billeRef = db().collection("billeteras_taxista").doc(owner);
  const bs = await tx.get(billeRef);
  const bille = (bs.data() ?? {}) as AnyMap;
  const prep = Math.max(0, numOr0Gira(bille.saldoPrepagoComisionRd));
  const reserv = Math.max(0, numOr0Gira(bille.saldoReservadoParaGiras));
  if (reserv + 1e-9 < reserved) {
    logger.warn("[GIRA_PREPAGO] sync pago semanal: reserv insuficiente", { poolId, reserv, reserved });
    return 0;
  }

  tx.set(
    billeRef,
    {
      saldoPrepagoComisionRd: Number((prep + reserved).toFixed(2)),
      saldoReservadoParaGiras: Number((reserv - reserved).toFixed(2)),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  tx.update(db().collection("viajes_pool").doc(poolId), {
    prepagoComisionEtapa: "devuelta_pago_semanal",
    comisionGiraEstimadaRd: 0,
    updatedAt: FieldValue.serverTimestamp(),
  });
  const led = db().collection("ledger_giras").doc();
  tx.set(led, {
    tipo: "devolucion_reserva",
    poolId,
    uidTaxista: owner,
    monto: reserved,
    motivo: motivoLedger,
    createdAt: FieldValue.serverTimestamp(),
  });
  return reserved;
}

/** Misma lógica que `PoolRepo.syncPoolsPorPagoSemanal` en la app (cierra pools si comisión ≥ tope). */
async function syncPoolsPorPagoSemanal(ownerTaxistaId: string, tienePagoPendiente: boolean): Promise<void> {
  const trimmed = ownerTaxistaId.trim();
  if (!trimmed) return;
  const snap = await db().collection("viajes_pool").where("ownerTaxistaId", "==", trimmed).get();
  if (snap.empty) return;

  for (const docSnap of snap.docs) {
    const d = (docSnap.data() ?? {}) as AnyMap;
    const estadoActual = String(d.estado ?? "abierto");
    const canceladoPorPagoSemanal = d.canceladoPorPagoSemanal === true;
    const estadoPrevio = String(d.estadoPrevioPorPagoSemanal ?? estadoActual);

    if (tienePagoPendiente) {
      if (estadoActual === "cancelado" && canceladoPorPagoSemanal) continue;
      if (estadoActual === "cancelado" && !canceladoPorPagoSemanal) continue;
      try {
        await db().runTransaction(async (tx) => {
          const fresh = await tx.get(docSnap.ref);
          if (!fresh.exists) return;
          const p = (fresh.data() ?? {}) as AnyMap;
          const est = String(p.estado ?? "abierto");
          if (est === "cancelado" && p.canceladoPorPagoSemanal === true) return;
          if (est === "cancelado" && p.canceladoPorPagoSemanal !== true) return;

          await devolverPrepagoGiraReservadaSiAplica(
            tx,
            docSnap.id,
            p,
            "pago_semanal_cierra_pool",
          );

          tx.update(docSnap.ref, {
            estado: "cancelado",
            canceladoPorPagoSemanal: true,
            estadoPrevioPorPagoSemanal: est,
            canceladoPorPagoSemanalEn: FieldValue.serverTimestamp(),
            updatedAt: FieldValue.serverTimestamp(),
          });
        });
      } catch (e) {
        logger.error("[syncPoolsPorPagoSemanal] cancel+refund pool", { poolId: docSnap.id, e });
      }
    } else if (estadoActual === "cancelado" && canceladoPorPagoSemanal) {
      try {
        await db().runTransaction(async (tx) => {
          const fresh = await tx.get(docSnap.ref);
          if (!fresh.exists) return;
          const p = (fresh.data() ?? {}) as AnyMap;
          if (p.estado !== "cancelado" || p.canceladoPorPagoSemanal !== true) return;
          const prev = String(p.estadoPrevioPorPagoSemanal ?? "").trim();
          tx.update(docSnap.ref, {
            estado: prev.length > 0 ? prev : "abierto",
            canceladoPorPagoSemanal: false,
            estadoPrevioPorPagoSemanal: FieldValue.delete(),
            canceladoPorPagoSemanalEn: FieldValue.delete(),
            updatedAt: FieldValue.serverTimestamp(),
          });
        });
      } catch (e) {
        logger.error("[syncPoolsPorPagoSemanal] restore pool", { poolId: docSnap.id, e });
      }
    }
  }
}

/** Tras sumar comisión por bola finalizada (Cloud Function `finalizarBolaPueblo`). */
export async function syncTaxistaComisionTrasBola(uidTaxista: string): Promise<void> {
  const uid = uidTaxista.trim();
  if (!uid) return;
  const tienePagoPendiente = await syncTienePagoPendiente(uid);
  await syncPoolsPorPagoSemanal(uid, tienePagoPendiente);
}

/** Recalcula y aplica bloqueo operativo completo (bandera + pools). */
export async function syncTaxistaBloqueoOperativo(uidTaxista: string): Promise<boolean> {
  const uid = uidTaxista.trim();
  if (!uid) return false;
  const tienePagoPendiente = await syncTienePagoPendiente(uid);
  await syncPoolsPorPagoSemanal(uid, tienePagoPendiente);
  return tienePagoPendiente;
}

async function sumarDeudaPoolPendienteRd(uidTaxista: string): Promise<number> {
  const uid = uidTaxista.trim();
  if (!uid) return 0;
  let deudaPoolPendienteRd = 0;
  try {
    const poolsPendSnap = await db()
      .collection("viajes_pool")
      .where("ownerTaxistaId", "==", uid)
      .where("comisionPendientePagoAdmin", "==", true)
      .limit(500)
      .get();
    for (const doc of poolsPendSnap.docs) {
      const d = (doc.data() ?? {}) as AnyMap;
      const v = d.montoComisionPendienteAdmin ?? d.montoComision;
      if (typeof v === "number" && Number.isFinite(v)) deudaPoolPendienteRd += v;
      else if (typeof v === "string") {
        const n = Number(v);
        if (Number.isFinite(n)) deudaPoolPendienteRd += n;
      }
    }
  } catch (e) {
    logger.warn("[deudaPoolPendienteRd] consulta pool omitida", { uid, err: e });
  }
  return Number(deudaPoolPendienteRd.toFixed(2));
}

/** `true` si `usuarios.tienePagoPendiente` / deuda pool no coincide con billetera + pools. */
async function taxistaBloqueoPrepagoDesalineado(uidTaxista: string): Promise<boolean> {
  const uid = uidTaxista.trim();
  if (!uid) return false;
  const [uSnap, prepagoCfg] = await Promise.all([
    db().collection("usuarios").doc(uid).get(),
    getComisionPrepagoConfig(),
  ]);
  const u = (uSnap.data() ?? {}) as AnyMap;
  const actualFlag = u.tienePagoPendiente === true;
  const actualDeuda = typeof u.deudaPoolPendienteRd === "number" && Number.isFinite(u.deudaPoolPendienteRd)
    ? Number(u.deudaPoolPendienteRd.toFixed(2))
    : 0;
  const billeSnap = await db().collection("billeteras_taxista").doc(uid).get();
  const bloqueoComision = bloqueoOperativoPrepago(
    billeSnap.data() as AnyMap | undefined,
    prepagoCfg.minimoOperativoRd,
    prepagoCfg.permitirViajeConPrepagoParcial,
  );
  const deudaPool = await sumarDeudaPoolPendienteRd(uid);
  const bloqueoPool = deudaPool + 1e-9 >= UMBRAL_DEUDA_POOL_RD;
  const esperadoFlag = bloqueoComision || bloqueoPool;
  if (actualFlag !== esperadoFlag) return true;
  if (Math.abs(actualDeuda - deudaPool) > 0.02) return true;
  return false;
}

async function getRole(uid: string): Promise<string> {
  const snap = await db().collection("usuarios").doc(uid).get();
  const uData = (snap.data() ?? {}) as AnyMap;
  let rolUsuario = roleFromUserDoc(uData).trim().toLowerCase();
  if (rolUsuario === "administrador") rolUsuario = "admin";
  // Misma convención que Firestore rules / app: chofer legacy "driver" = taxista.
  if (rolUsuario === "driver") rolUsuario = "taxista";

  const rolSnap = await db().collection("roles").doc(uid).get();
  let rolRoles = String((rolSnap.data() as AnyMap | undefined)?.rol ?? "").trim().toLowerCase();
  if (rolRoles === "administrador") rolRoles = "admin";
  if (rolRoles === "driver") rolRoles = "taxista";

  // App unificada: usuarios.rol puede ser "cliente" pero opera como chofer aprobado.
  if (uData.registroTaxistaCompleto === true) {
    if (rolRoles === "taxista" || rolUsuario === "taxista") return "taxista";
    if (taxistaAprobadoParaOperarPool(uData) || uData.puedeRecibirViajes === true) {
      return "taxista";
    }
  }

  if (rolUsuario) return rolUsuario;
  return rolRoles;
}

/** Alineado con ViajesRepo.uidClienteDesdeDocViaje (Flutter): `??` no cae a clienteId si uidCliente es ''. */
function uidClienteDesdeViajeDoc(d: AnyMap): string {
  const u = String(d.uidCliente ?? "").trim();
  if (u) return u;
  const c = String(d.clienteId ?? "").trim();
  if (c) return c;
  return String(d.uid ?? "").trim();
}

/** Alineado con EstadosViaje.normalizar (Flutter): alias legacy y espacios. */
function normalizeEstadoViajeDoc(raw: unknown): string {
  const s = String(raw ?? "").trim().toLowerCase().replace(/\s+/g, "_");
  if (s === "asignado") return "aceptado";
  if (s === "encurso" || s === "en_curso" || s === "en_curzo") return "en_curso";
  if (
    s === "a_bordo" ||
    s === "abordo" ||
    s === "a_bordo_pickup" ||
    s === "cliente_a_bordo"
  ) {
    return "a_bordo";
  }
  if (
    s === "en_camino_pickup" ||
    s === "en_camino" ||
    s === "encaminopickup" ||
    s === "encamino_pickup" ||
    s === "encamino" ||
    s === "encaminopick-up" ||
    s === "encaminopick_up"
  ) {
    return "en_camino_pickup";
  }
  if (s === "finalizado" || s === "completado") return "completado";
  if (
    s === "cancelado" ||
    s === "cancelled" ||
    s === "cancelado_cliente" ||
    s === "cancelado_por_tiempo" ||
    s === "cancelado_gira" ||
    s === "cancelado_admin" ||
    s === "cancelado_por_admin" ||
    s.startsWith("cancelado")
  ) {
    return "cancelado";
  }
  return s;
}

/** Alineado con EstadosViaje.estadosCancelablesAntesAbordarApp (Flutter). */
const ESTADOS_CANCELABLES_ANTES_ABORDAR_APP = new Set([
  "pendiente",
  "pendiente_pago",
  "pendiente_admin",
  "buscando",
  "disponible",
  "aceptado",
  "en_camino_pickup",
  "en_origen_esperando_codigo",
  "esperando_codigo_encargado",
  "pendiente_codigo",
]);

function viajeCancelableAntesAbordarApp(estadoNorm: string): boolean {
  return ESTADOS_CANCELABLES_ANTES_ABORDAR_APP.has(estadoNorm);
}

/** Taxista puede cerrar contablemente si ya va al destino o quedó a bordo con PIN (sin bug de estado). */
function estadoPermiteFinalizarTaxista(estadoNorm: string): boolean {
  return estadoNorm === "en_curso" || estadoNorm === "a_bordo";
}

/** Pool estándar: exige PIN verificado antes de finalizar; corporativo informativo queda exento. */
export function assertCodigoVerificadoParaFinalizarViaje(d: AnyMap): void {
  if (esCorporativoModoInformativo(d)) return;
  if (d.codigoVerificado === true) return;
  throw new HttpsError(
    "failed-precondition",
    "Debes verificar el código PIN del cliente antes de finalizar el viaje.",
  );
}

/**
 * Reglas de cancelación taxista (pool). Retorna motivo de auditoría si aplica;
 * lanza si el cierre no está permitido.
 */
export function resolverMotivoCancelacionTaxistaSeguro(d: AnyMap): string | null {
  const estadoNorm = normalizeEstadoViajeDoc(d.estado);
  if (estadoNorm === "completado" || estadoNorm === "cancelado") {
    throw new HttpsError("failed-precondition", "El viaje ya está cerrado");
  }
  if (estadoNorm === "en_curso") {
    throw new HttpsError(
      "failed-precondition",
      "No se puede cancelar después de abordar o con el viaje en curso",
    );
  }
  if (estadoNorm === "a_bordo") {
    if (d.codigoVerificado === true) {
      throw new HttpsError(
        "failed-precondition",
        "No se puede cancelar: el código PIN ya fue verificado.",
      );
    }
    return "sin_pin_abordo";
  }
  if (!viajeCancelableAntesAbordarApp(estadoNorm)) {
    throw new HttpsError("failed-precondition", "No se puede cancelar en este estado");
  }
  return null;
}

/** Viaje espejo Bola Ahorro (`tipoServicio == bola_ahorro`): alinea tablero `bolas_pueblo`. */
function bolaIdDesdeViajeEspejo(d: AnyMap): string {
  if (String(d.tipoServicio ?? "").trim() !== "bola_ahorro") return "";
  return String(d.bolaPuebloId ?? d.bolaId ?? "").trim();
}

function metodoPagoBolaDesdeViajeEspejo(viajeData: AnyMap): "efectivo" | "transferencia" | "tarjeta" {
  const metodo = String(viajeData.metodoPago ?? "").toLowerCase().trim();
  if (metodo.includes("tarjeta") || metodo.includes("card")) return "tarjeta";
  if (metodo.includes("transfer")) return "transferencia";
  return "efectivo";
}

function patchBolaPuebloTrasViajeEspejoFinalizado(
  viajeId: string,
  viajeData: AnyMap,
  facturaSaldoPrepagoComisionRd: number | null,
  /** Solo true si ya se debitó ledger/billetera (o ledger previo existía). */
  comisionAplicada: boolean,
): Record<string, unknown> | null {
  const bolaId = bolaIdDesdeViajeEspejo(viajeData);
  if (!bolaId) return null;

  const metodoBola = metodoPagoBolaDesdeViajeEspejo(viajeData);
  const esEfectivo = metodoBola === "efectivo";
  const paymentObj = (viajeData.payment ?? {}) as AnyMap;
  const epRaw = String(viajeData.estadoPago ?? "").trim().toLowerCase();
  const tarjetaCapturada =
    metodoBola === "tarjeta" &&
    (epRaw === "verificado" || String(paymentObj.status ?? "").trim().toLowerCase() === "captured");
  const estadoPago = String(viajeData.estadoPago ?? "").trim() ||
    (esEfectivo ? "pagado" : tarjetaCapturada ? "verificado" : "pendiente");

  const patch: Record<string, unknown> = {
    estado: "finalizada",
    estadoViajeBola: "finalizada",
    finalizadaEn: FieldValue.serverTimestamp(),
    comisionAplicada,
    viajeCompletadoId: viajeId,
    updatedAt: FieldValue.serverTimestamp(),
    metodoPago: metodoBola,
    estadoPago,
    confirmacionTaxistaFinal: true,
    confirmacionClienteFinal: true,
  };

  const saldo =
    facturaSaldoPrepagoComisionRd ?? viajeData.facturaSaldoPrepagoComisionRd;
  if (typeof saldo === "number" && Number.isFinite(saldo)) {
    patch.facturaSaldoPrepagoComisionRd = saldo;
  }
  const comp = String(viajeData.comprobanteTransferenciaUrl ?? "").trim();
  if (comp) patch.comprobanteTransferenciaUrl = comp;
  if (viajeData.transferenciaConfirmada === true) {
    patch.transferenciaConfirmada = true;
  }
  return patch;
}

async function syncBolaPuebloTrasViajeEspejoFinalizado(
  viajeId: string,
  viajeData: AnyMap,
): Promise<void> {
  const bolaId = bolaIdDesdeViajeEspejo(viajeData);
  if (!bolaId) return;

  const metodo = String(viajeData.metodoPago ?? "").toLowerCase().trim();
  const esEfectivo = metodo.length === 0 || metodo.includes("efectivo");
  const uidTaxista = String(
    viajeData.uidTaxista ?? viajeData.taxistaId ?? "",
  ).trim();

  await db().runTransaction(async (tx) => {
    const bolaRef = db().collection("bolas_pueblo").doc(bolaId);
    const bolaSnap = await tx.get(bolaRef);
    if (!bolaSnap.exists) return;
    const bd = (bolaSnap.data() ?? {}) as AnyMap;

    let comisionOk = bd.comisionAplicada === true;
    let saldoFactura: number | null =
      typeof bd.facturaSaldoPrepagoComisionRd === "number" &&
      Number.isFinite(bd.facturaSaldoPrepagoComisionRd)
        ? (bd.facturaSaldoPrepagoComisionRd as number)
        : typeof viajeData.facturaSaldoPrepagoComisionRd === "number" &&
            Number.isFinite(viajeData.facturaSaldoPrepagoComisionRd)
          ? (viajeData.facturaSaldoPrepagoComisionRd as number)
          : null;

    if (!comisionOk && uidTaxista) {
      const billeRef = db().collection("billeteras_taxista").doc(uidTaxista);
      const billeSnap = await tx.get(billeRef);
      const ledgerSnap = await tx.get(
        comisionBolaPuebloLedgerRef(uidTaxista, bolaId),
      );
      const comision = Number(bd.comisionRd ?? 0);
      const deb = await debitarComisionBolaPuebloEnTx(tx, {
        uidTaxista,
        bolaId,
        comisionRd: comision,
        fuente: "heal_sync_viaje_espejo_bola_cf",
        billeData: (billeSnap.data() ?? {}) as Record<string, unknown>,
        existingMovSnap: ledgerSnap,
      });
      comisionOk = deb.appliedNow || deb.alreadyHadLedger;
      if (comisionOk) {
        saldoFactura = deb.saldoPrepagoDespues;
      }
    }

    const patch = patchBolaPuebloTrasViajeEspejoFinalizado(
      viajeId,
      viajeData,
      saldoFactura,
      comisionOk,
    );
    if (patch) tx.set(bolaRef, patch, { merge: true });
  });
  logger.info("[BOLA_AHORRO] sync bola finalizada desde viaje espejo", {
    viajeId,
    bolaId,
  });
}

/**
 * Viajes cerrados bajo reglas viejas (p. ej. transferencia sin ledger prepago):
 * aplica comisión idempotente y actualiza snapshot de factura.
 */
export async function sanarPrepagoComisionViajeCerradoSiFalta(
  viajeId: string,
  viajeData: AnyMap,
): Promise<{ healed: boolean; saldoPrepagoDespues?: number }> {
  const vid = viajeId.trim();
  const uidTaxista = String(viajeData.uidTaxista ?? viajeData.taxistaId ?? "").trim();
  if (!vid || !uidTaxista) return { healed: false };
  if (!viajeAplicaComisionPrepago(viajeData)) return { healed: false };
  if (viajeData.pagoRegistrado !== true) return { healed: false };
  if (viajeData.negocioAliadoPromoGratis === true) return { healed: false };

  const comisionCentsDb =
    typeof viajeData.comision_cents === "number" ? Math.trunc(viajeData.comision_cents) : null;
  let comisionRd = 0;
  if (comisionCentsDb !== null && comisionCentsDb >= 0) {
    comisionRd = fromCents(comisionCentsDb);
  } else {
    const raw = viajeData.comision ?? viajeData.comisionFlygo ?? 0;
    comisionRd = typeof raw === "number" && Number.isFinite(raw) ? raw : Number(raw);
  }
  if (!Number.isFinite(comisionRd) || comisionRd <= 1e-6) return { healed: false };

  const ledgerRef = comisionViajeEfectivoLedgerRef(uidTaxista, vid);
  const preSnap = await ledgerRef.get();
  if (preSnap.exists) return { healed: false };

  let healed = false;
  let saldoDespues: number | undefined;
  await db().runTransaction(async (tx) => {
    const movSnap = await tx.get(ledgerRef);
    if (movSnap.exists) return;

    const billeRef = db().collection("billeteras_taxista").doc(uidTaxista);
    const billeSnap = await tx.get(billeRef);
    const billeData = (billeSnap.data() ?? {}) as Record<string, unknown>;
    const eximePrimerGratis = negocioAliadoEximePrimerEfectivoGratis(viajeData);

    const deb = await debitarComisionViajePrepagoEnTx(tx, {
      uidTaxista,
      viajeId: vid,
      comisionRd,
      fuente: "heal_prepago_viaje_cerrado_cf",
      billeData,
      eximePrimerGratis,
      existingMovSnap: movSnap,
    });
    if (!deb.appliedNow && !deb.alreadyHadLedger) return;

    healed = true;
    saldoDespues = deb.saldoPrepagoDespues;
    tx.set(
      db().collection("viajes").doc(vid),
      {
        facturaSaldoPrepagoComisionRd: deb.saldoPrepagoDespues,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
    tx.set(
      billeRef,
      {
        ultimoViajeId: vid,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  });

  if (healed) {
    logger.info("[PREPAGO_HEAL] comisión prepago aplicada a viaje ya cerrado", {
      viajeId: vid,
      uidTaxista,
      saldoPrepagoDespues: saldoDespues,
    });
  }
  return { healed, saldoPrepagoDespues: saldoDespues };
}

/** Repara ledgers prepago faltantes en viajes completados del taxista (reglas viejas). */
export async function sanearPrepagoViajesTaxistaCompletados(
  uidTaxista: string,
  opts?: { limit?: number },
): Promise<{ viajesRevisados: number; viajesSanados: number }> {
  const uid = uidTaxista.trim();
  if (!uid) return { viajesRevisados: 0, viajesSanados: 0 };
  const limit = Math.min(Math.max(opts?.limit ?? 30, 1), 100);
  const snap = await db()
    .collection("viajes")
    .where("uidTaxista", "==", uid)
    .where("completado", "==", true)
    .orderBy("finalizadoEn", "desc")
    .limit(limit)
    .get()
    .catch(async () => {
      const fallback = await db()
        .collection("viajes")
        .where("uidTaxista", "==", uid)
        .where("completado", "==", true)
        .limit(limit)
        .get();
      return fallback;
    });

  let viajesSanados = 0;
  for (const doc of snap.docs) {
    const r = await sanarPrepagoComisionViajeCerradoSiFalta(doc.id, (doc.data() ?? {}) as AnyMap);
    if (r.healed) viajesSanados += 1;
  }
  return { viajesRevisados: snap.size, viajesSanados };
}

async function ensureIdempotencyStart(
  key: string,
  op: string,
  uid: string,
): Promise<{ done: boolean; result?: AnyMap; ref: FirebaseFirestore.DocumentReference<FirebaseFirestore.DocumentData> }> {
  const ref = db().collection("idempotency_keys").doc(`${op}_${key}`);
  const snap = await ref.get();
  if (snap.exists) {
    const data = (snap.data() ?? {}) as AnyMap;
    if (data.status === "done" && typeof data.result === "object" && data.result) {
      return { done: true, result: data.result as AnyMap, ref };
    }
  }
  await ref.set(
    {
      op,
      uid,
      status: "started",
      startedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  return { done: false, ref };
}

async function markIdempotencyDone(
  ref: FirebaseFirestore.DocumentReference<FirebaseFirestore.DocumentData>,
  result: AnyMap,
): Promise<void> {
  await ref.set(
    {
      status: "done",
      result,
      doneAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
}

export const finalizarViajeSeguro = onCall(async (request) => {
  try {
    if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const viajeIdRaw = request.data?.viajeId;
  const idemRaw = request.data?.idempotencyKey;
  const viajeId = typeof viajeIdRaw === "string" ? viajeIdRaw.trim() : "";
  const idemKey = typeof idemRaw === "string" ? idemRaw.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  if (!idemKey) throw new HttpsError("invalid-argument", "Falta idempotencyKey");

  const role = await getRole(uidActor);
  if (role !== "taxista" && role !== "admin") {
    throw new HttpsError("permission-denied", "Rol no autorizado");
  }

  const idem = await ensureIdempotencyStart(idemKey, "finalizar_viaje_seguro", uidActor);
  if (idem.done) return idem.result;

  const comisionViajePct = await getComisionViajePorcentajeCached();
  const comisionCorporativoPct =
    await getComisionCorporativoPorcentajeCached(comisionViajePct);
  const incentivosCfg = await getComisionIncentivosTaxistaConfigCached();

  const viajeRef = db().collection("viajes").doc(viajeId);
  const result = await db().runTransaction(async (tx) => {
    const vSnap = await tx.get(viajeRef);
    if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no existe");
    const d = (vSnap.data() ?? {}) as AnyMap;

    const uidTaxista = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
    const uidCliente = String(d.uidCliente ?? d.clienteId ?? "").trim();
    const estado = normalizeEstadoViajeDoc(d.estado);
    const completado = d.completado === true;
    if (!uidTaxista) {
      throw new HttpsError(
        "failed-precondition",
        "El viaje no tiene conductor asignado (uidTaxista vacío). Revisá el documento en Firestore o reasigná el viaje.",
      );
    }
    if (role === "taxista" && uidTaxista !== uidActor) {
      throw new HttpsError("permission-denied", "No autorizado para este viaje");
    }

    if (completado || estado === "completado") {
      return { ok: true, viajeId, alreadyCompleted: true, uidTaxista };
    }
    assertMultiparadaCompletaParaFinalizar(d);

    const financeCfg = await getFinanceConfig();
    const metodoPre = String(d.metodoPago ?? "").toLowerCase().trim();
    const esTransferPre = metodoPre.includes("transfer");
    const usaRecaudoRai =
      String(d.referenciaRecaudo ?? "").trim().length > 0 ||
      String(d.recaudoDestino ?? "").trim().toLowerCase() === "rai";
    const esCorporativoEmpresa = d.corporativo === true;
    const corpModoInformativo = esCorporativoModoInformativo(d);
    if (
      esCorporativoEmpresa &&
      d.codigoVerificado !== true &&
      !corpModoInformativo
    ) {
      throw new HttpsError(
        "failed-precondition",
        "Viaje corporativo: debes ingresar el código de verificación para iniciar/cobrar la ruta. "
          + "Sin código no se cuenta el día (feriado, cancelación o sin laborar).",
      );
    }
    assertCodigoVerificadoParaFinalizarViaje(d);
    if (
      !esCorporativoEmpresa &&
      financeCfg.transferenciaExigeVerificadoParaFinalizar &&
      esTransferPre &&
      usaRecaudoRai
    ) {
      const ep = String(d.estadoPago ?? "").trim().toLowerCase();
      if (ep !== "verificado" && d.transferenciaConfirmada !== true) {
        throw new HttpsError(
          "failed-precondition",
          "No se puede finalizar: la transferencia a cuenta RAI aún no está verificada por conciliación bancaria.",
        );
      }
    }

    // Tarjeta: el cliente paga en la factura tras finalizar (igual que transferencia/efectivo).
    // No bloquear al taxista; AZUL actualiza estadoPago cuando captura el pago.

    if (!estadoPermiteFinalizarTaxista(estado)) {
      const corpOk =
        corpModoInformativo &&
        (() => {
          const pas = d.corporativoPasajeros;
          if (!Array.isArray(pas) || pas.length === 0) return true;
          const total = pas.length;
          const hechas = Array.isArray(d.corporativoParadasHechas)
            ? (d.corporativoParadasHechas as unknown[]).length
            : typeof d.multiparadaLegCompletadas === "number"
              ? Math.trunc(d.multiparadaLegCompletadas as number)
              : 0;
          return d.multiparadaCompleta === true || hechas >= total;
        })();
      if (!corpOk) {
      const rawEst = String(d.estado ?? "");
      logger.warn("[FINALIZAR_ERROR] finalizarViajeSeguro estado no finalizable", {
        viajeId,
        uidActor,
        estadoRaw: rawEst,
        estadoNorm: estado,
        completado,
        codigoVerificado: d.codigoVerificado === true,
      });
      throw new HttpsError(
        "failed-precondition",
        `No se puede finalizar ahora: el viaje está en estado "${rawEst || estado}". ` +
          "Tenés que tener el cliente a bordo con código verificado e iniciar la ruta al destino, o ya estar en ruta. Si ya lo hiciste, esperá un segundo y reintentá.",
      );
      }
    }

    const precioCentsDb = typeof d.precio_cents === "number" ? Math.trunc(d.precio_cents) : null;
    const comisionCentsDb = typeof d.comision_cents === "number" ? Math.trunc(d.comision_cents) : null;
    const gananciaCentsDb = typeof d.ganancia_cents === "number" ? Math.trunc(d.ganancia_cents) : null;

    const metodo = String(d.metodoPago ?? "").toLowerCase().trim();
    const esEfectivo = metodo.includes("efectivo");
    const esTransferencia = metodo.includes("transfer");
    const esTarjeta =
      !esEfectivo &&
      !esTransferencia &&
      (metodo.includes("tarjeta") || metodo.includes("card"));
    const metodoAsiento = esEfectivo ? "efectivo" : (esTransferencia ? "transferencia" : "tarjeta");
    const pagoRegistrado = d.pagoRegistrado === true;
    const aplicaPrepagoComision = viajeAplicaComisionPrepago(d);
    const esPromoGratisQr = d.negocioAliadoPromoGratis === true;

    const precioCentsAcordado = (precioCentsDb !== null && precioCentsDb > 0)
      ? precioCentsDb
      : toCents(d.precioFinal ?? d.precio ?? d.total ?? 0);

    // Ida y vuelta cerrado sin haber hecho el regreso (típicamente un chofer con
    // app vieja que no vio el botón): se devuelve el recargo ×1.8 y se cobra la
    // ida sola. Sin esto el cliente pagaría un regreso que nunca ocurrió.
    const regresoQuedoPendiente =
      d.idaYVuelta === true && d.regresoPendiente === true;
    const precioSoloIdaPorRegresoOmitido = regresoQuedoPendiente
      ? precioSoloIdaCents({
          precioActualCents: precioCentsAcordado,
          precioSoloIdaGuardadoCents: d.precioSoloIdaCents,
        })
      : null;
    const regresoOmitidoPatch: AnyMap = regresoQuedoPendiente
      ? {
          regresoPendiente: false,
          regresoEnCurso: false,
          regresoNoRealizado: true,
          regresoCanceladoEn: FieldValue.serverTimestamp(),
          ...(precioSoloIdaPorRegresoOmitido != null
            ? { precioAntesRegresoCanceladoCents: precioCentsAcordado }
            : {}),
        }
      : {};
    const precioCents =
      precioSoloIdaPorRegresoOmitido ?? precioCentsAcordado;

    const billeRef = db().collection("billeteras_taxista").doc(uidTaxista);
    const asientoRef = db().collection("pagos").doc(`viaje_${viajeId}_asiento`);
    const userTaxRef = db().collection("usuarios").doc(uidTaxista);
    const clienteRef = uidCliente ? db().collection("usuarios").doc(uidCliente) : null;
    const statsRef = statsDocRef(uidTaxista);

    // Firestore: todas las lecturas de la transacción antes de cualquier escritura.
    const uSnap = await tx.get(userTaxRef);
    const billeSnapPre = await tx.get(billeRef);
    const statsSnap = await tx.get(statsRef);
    let clienteSnapPre: DocumentSnapshot | null = null;
    if (clienteRef && viajeEsNegocioAliadoReferido(d)) {
      clienteSnapPre = await tx.get(clienteRef);
    }
    let negocioGratisLedgerSnapPre: DocumentSnapshot | null = null;
    if (aplicaPrepagoComision && esPromoGratisQr && viajeEsNegocioAliadoReferido(d)) {
      negocioGratisLedgerSnapPre = await tx.get(
        negocioAliadoViajeGratisLedgerRef(uidTaxista, viajeId),
      );
    }
    let asientoSnapPre: DocumentSnapshot | null = null;
    let ledgerMovSnapPre: DocumentSnapshot | null = null;
    if (!pagoRegistrado) {
      asientoSnapPre = await tx.get(asientoRef);
      if (aplicaPrepagoComision) {
        ledgerMovSnapPre = await tx.get(comisionViajeEfectivoLedgerRef(uidTaxista, viajeId));
      }
    }

    const bolaIdFinalize = bolaIdDesdeViajeEspejo(d);
    let bolaSnapPre: DocumentSnapshot | null = null;
    let bolaLedgerSnapPre: DocumentSnapshot | null = null;
    if (bolaIdFinalize) {
      bolaSnapPre = await tx.get(db().collection("bolas_pueblo").doc(bolaIdFinalize));
      bolaLedgerSnapPre = await tx.get(
        comisionBolaPuebloLedgerRef(uidTaxista, bolaIdFinalize),
      );
    }

    const aplicaCreditoPrepagoGratis =
      esPromoGratisQr &&
      aplicaPrepagoComision &&
      clienteSnapPre?.exists === true &&
      promoNegocioAliadoVigente((clienteSnapPre.data() ?? {}) as AnyMap);

    let comisionPctAplicada =
      esCorporativoEmpresa ? comisionCorporativoPct : await getComisionPorMetodoCached(metodoAsiento);
    const negocioPct = resolverComisionPctNegocioAliado(d, comisionPctAplicada);
    comisionPctAplicada = negocioPct.pct;
    let incentivoViajePatch: AnyMap = {};
    if (!esCorporativoEmpresa && !pagoRegistrado && negocioPct.usarIncentivos) {
      const inc = aplicarIncentivoComisionEnFinalizar({
        cfg: incentivosCfg,
        globalPct: comisionPctAplicada,
        statsData: (statsSnap.data() ?? {}) as AnyMap,
        now: new Date(),
      });
      comisionPctAplicada = inc.pctEfectiva;
      incentivoViajePatch = inc.viajePatch;
      tx.set(statsRef, inc.statsPatch, { merge: true });
    }

    const precioNominalCents = viajeEsNegocioAliadoReferido(d)
      ? precioNominalCentsDesdeViaje(d)
      : precioCents;
    const comisionBaseCents = viajeEsNegocioAliadoReferido(d) ? precioNominalCents : precioCents;

    // Tras `pagoRegistrado`, conservar partidas ya cerradas (idempotencia).
    let comisionCents =
      pagoRegistrado && comisionCentsDb !== null && comisionCentsDb >= 0
        ? comisionCentsDb
        : comisionCentsDesdePrecioCents(comisionBaseCents, comisionPctAplicada);
    let gananciaCents =
      pagoRegistrado && gananciaCentsDb !== null && gananciaCentsDb >= 0
        ? gananciaCentsDb
        : viajeEsNegocioAliadoReferido(d)
          ? Math.max(0, precioNominalCents - comisionCents)
          : Math.max(0, precioCents - comisionCents);

    if (!pagoRegistrado && esCorporativoEmpresa) {
      const corpLiq = liquidacionCentsCorporativoDesdeViaje(
        d as Record<string, unknown>,
        comisionPctAplicada,
      );
      if (corpLiq) {
        comisionCents = corpLiq.comisionCents;
        gananciaCents = corpLiq.gananciaCents;
      }
    }

    const uData = (uSnap.data() ?? {}) as AnyMap;
    const perfilFacturaSnap = snapshotPerfilTaxistaParaFactura(uData);

    /** Saldo prepago comisión tras este cierre; `null` = no aplica (bola ahorro, gira recaudo central). */
    let facturaSaldoPrepagoComisionRd: number | null = null;
    if (aplicaPrepagoComision) {
      facturaSaldoPrepagoComisionRd = Number.parseFloat(
        saldoPrepagoRdFromBilletera((billeSnapPre.data() ?? {}) as AnyMap).toFixed(2),
      );
    }

    if (!pagoRegistrado) {
      const paymentObj = (d.payment ?? {}) as AnyMap;
      const payStatusActual = String(paymentObj.status ?? "").trim().toLowerCase();
      const epActual = String(d.estadoPago ?? "").trim().toLowerCase();
      const tarjetaCapturada =
        epActual === "verificado" || payStatusActual === "captured";

      const cierrePago: AnyMap = {
        metodoPago: esEfectivo ? "Efectivo" : (esTransferencia ? "Transferencia" : "Tarjeta"),
        estadoPago: esEfectivo
          ? "pendiente"
          : (esTarjeta && tarjetaCapturada ? "verificado" : "pendiente"),
        precio_cents: precioCents,
        comision_cents: comisionCents,
        ganancia_cents: gananciaCents,
        precio: fromCents(precioCents),
        total: fromCents(precioCents),
        comision: fromCents(comisionCents),
        comisionFlygo: fromCents(comisionCents),
        gananciaTaxista: fromCents(gananciaCents),
        pagoRegistrado: true,
        liquidado: false,
        pagoDetalle: {
          taxistaId: uidTaxista,
          metodo: metodoAsiento,
          total_cents: precioCents,
          comision_cents: comisionCents,
          ganancia_cents: gananciaCents,
          createdAt: FieldValue.serverTimestamp(),
        },
        "settlement.commission": fromCents(comisionCents),
        "settlement.driverAmount": fromCents(gananciaCents),
        "settlement.status": "pending",
        updatedAt: FieldValue.serverTimestamp(),
        actualizadoEn: FieldValue.serverTimestamp(),
      };

      if (esEfectivo) {
        cierrePago.pagoEfectivoConfirmadoPorTaxista = false;
        cierrePago["payment.status"] = "cash_pending_driver_confirm";
        cierrePago["payment.provider"] = "cash";
        cierrePago["payment.updatedAt"] = FieldValue.serverTimestamp();
      } else if (esTarjeta) {
        if (!String(paymentObj.provider ?? "").trim()) {
          cierrePago["payment.provider"] = "azul";
        }
        if (!payStatusActual) {
          cierrePago["payment.status"] = tarjetaCapturada ? "captured" : "pending";
        }
        cierrePago["payment.updatedAt"] = FieldValue.serverTimestamp();
        if (!tarjetaCapturada && uidCliente) {
          const montoRd = fromCents(precioCents);
          cierrePago.cobroClientePendiente = true;
          cierrePago.cobroClienteEstado = "pendiente";
          cierrePago.cobroClienteMontoRd = montoRd;
        }
      } else {
        cierrePago["payment.status"] = "bank_transfer_received";
        cierrePago["payment.provider"] = "transfer";
        cierrePago["payment.updatedAt"] = FieldValue.serverTimestamp();
      }

      tx.update(viajeRef, cierrePago);

      if (esTarjeta && !tarjetaCapturada && uidCliente) {
        const montoRd = fromCents(precioCents);
        tx.set(
          db().collection("usuarios").doc(uidCliente),
          {
            tieneCobroViajePendiente: true,
            deudaViajesClienteRd: FieldValue.increment(montoRd),
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true },
        );
      }

      const bData = (billeSnapPre.data() ?? {}) as AnyMap;
      const billePatch: Record<string, unknown> = {
        ultimoViajeId: viajeId,
        ultimaComisionCents: comisionCents,
        ultimaGananciaCents: gananciaCents,
        updatedAt: FieldValue.serverTimestamp(),
      };
      if (aplicaPrepagoComision) {
        const pend = comisionPendienteRdFromBilletera(bData);
        const saldoIni = saldoPrepagoRdFromBilletera(bData);
        if (aplicaCreditoPrepagoGratis) {
          // 6.º viaje gratis QR vigente: RAI acredita prepago; no debitar comisión aquí.
          facturaSaldoPrepagoComisionRd = Number.parseFloat(saldoIni.toFixed(2));
        } else {
        const flag = bData.primerViajeComisionGratisConsumido === true;
        const comisionRd = fromCents(comisionCents);
        const eximePrimerGratis = negocioAliadoEximePrimerEfectivoGratis(d);
        if (!eximePrimerGratis && !flag && pend < 1e-6) {
          billePatch.primerViajeComisionGratisConsumido = true;
          facturaSaldoPrepagoComisionRd = Number.parseFloat(saldoIni.toFixed(2));
          await ledgerComisionViajeEfectivoCf(tx, {
            uidTaxista,
            viajeId,
            fuente: "finalizar_viaje_seguro_cf",
            comisionTotalRd: comisionRd,
            pendienteAntes: pend,
            saldoPrepagoAntes: saldoIni,
            pendienteDespues: pend,
            saldoPrepagoDespues: saldoIni,
            primerEfectivoSinDescuento: true,
            existingMovSnap: ledgerMovSnapPre ?? undefined,
          });
        } else {
          let p = pend;
          let saldo = saldoIni;
          const fromPend = Math.min(p, comisionRd);
          p = Number.parseFloat((p - fromPend).toFixed(2));
          const rem = Number.parseFloat((comisionRd - fromPend).toFixed(2));
          const prepagoLibreIni = saldoDisponiblePrepagoRdFromBilletera(bData);
          const cubiertoPrepago = rem <= prepagoLibreIni ? rem : prepagoLibreIni;
          const faltantePrepago = Number.parseFloat((rem - cubiertoPrepago).toFixed(2));
          saldo = Number.parseFloat((saldo - cubiertoPrepago).toFixed(2));
          p = Number.parseFloat((p + faltantePrepago).toFixed(2));
          billePatch.comisionPendiente = p;
          billePatch.saldoPrepagoComisionRd = saldo;
          billePatch.primerViajeComisionGratisConsumido = true;
          facturaSaldoPrepagoComisionRd = Number.parseFloat(saldo.toFixed(2));
          await ledgerComisionViajeEfectivoCf(tx, {
            uidTaxista,
            viajeId,
            fuente: "finalizar_viaje_seguro_cf",
            comisionTotalRd: comisionRd,
            pendienteAntes: pend,
            saldoPrepagoAntes: saldoIni,
            pendienteDespues: p,
            saldoPrepagoDespues: saldo,
            primerEfectivoSinDescuento: false,
            existingMovSnap: ledgerMovSnapPre ?? undefined,
          });
        }
        }
      }
      tx.set(billeRef, billePatch, { merge: true });

      if (asientoSnapPre && !asientoSnapPre.exists) {
        tx.set(asientoRef, {
          tipo: "taxista",
          viajeId,
          uidTaxista,
          monto: esEfectivo ? -fromCents(comisionCents) : fromCents(gananciaCents),
          totalCents: precioCents,
          comisionCents,
          gananciaCents,
          comisionPlataformaPct: comisionPctAplicada,
          fuenteAsiento: "finalizar_viaje_seguro_cf",
          metodo: metodoAsiento,
          estado: esEfectivo ? "comision_pendiente" : "por_liquidar",
          fecha: new Date().toISOString(),
          provider: esEfectivo ? "cash" : (esTarjeta ? "azul" : "transfer"),
          createdAt: FieldValue.serverTimestamp(),
        });
      }
    }

    const metodoNorm = metodoPagoNormalizado(
      pagoRegistrado ? String(d.metodoPago ?? metodo) : metodo,
    );
    const estadoPagoCierre = esEfectivo
      ? "pagado"
      : String(d.estadoPago ?? (pagoRegistrado ? d.estadoPago : "pendiente") ?? "pendiente");
    const elegibilidadSemanal = {
      metodoPagoNormalizado: metodoNorm,
      estadoPago: estadoPagoCierre,
      liquidado: d.liquidado === true,
    };

    // Bola Ahorro: debitar comisión ANTES del snapshot de factura en el viaje.
    let bolaComisionAplicada = false;
    if (bolaIdFinalize && bolaSnapPre?.exists) {
      const bd = (bolaSnapPre.data() ?? {}) as AnyMap;
      if (bd.comisionAplicada === true) {
        bolaComisionAplicada = true;
        if (
          typeof bd.facturaSaldoPrepagoComisionRd === "number" &&
          Number.isFinite(bd.facturaSaldoPrepagoComisionRd)
        ) {
          facturaSaldoPrepagoComisionRd = bd.facturaSaldoPrepagoComisionRd as number;
        }
      } else {
        let billeDataBola = (billeSnapPre.data() ?? {}) as Record<string, unknown>;
        if (aplicaPrepagoComision && facturaSaldoPrepagoComisionRd != null) {
          billeDataBola = {
            ...billeDataBola,
            saldoPrepagoComisionRd: facturaSaldoPrepagoComisionRd,
          };
        }
        const deb = await debitarComisionBolaPuebloEnTx(tx, {
          uidTaxista,
          bolaId: bolaIdFinalize,
          comisionRd: Number(bd.comisionRd ?? 0),
          fuente: "finalizar_viaje_espejo_bola_cf",
          billeData: billeDataBola,
          existingMovSnap: bolaLedgerSnapPre ?? undefined,
        });
        bolaComisionAplicada = deb.appliedNow || deb.alreadyHadLedger;
        if (bolaComisionAplicada) {
          facturaSaldoPrepagoComisionRd = deb.saldoPrepagoDespues;
        }
      }
    } else if (!aplicaPrepagoComision && bolaIdFinalize) {
      // Viaje espejo sin doc bola aún: no fingir comisión aplicada.
      bolaComisionAplicada = false;
    }

    const negocioAliadoPatch =
      clienteSnapPre && uidCliente
        ? aplicarCierreNegocioAliadoEnTx({
            tx,
            viajeData: d,
            uidCliente,
            clienteSnap: clienteSnapPre,
            precioNominalCents,
          })
        : {};

    let prepagoGratisPatch: AnyMap = {};
    if (aplicaCreditoPrepagoGratis) {
      const billeDataCred = {
        ...((billeSnapPre.data() ?? {}) as AnyMap),
        ...(facturaSaldoPrepagoComisionRd != null
          ? { saldoPrepagoComisionRd: facturaSaldoPrepagoComisionRd }
          : {}),
      };
      const cred = await acreditarPrepagoViajeGratisNegocioAliadoEnTx({
        tx,
        uidTaxista,
        viajeId,
        viajeData: d,
        clienteSnap: clienteSnapPre,
          gananciaCents,
          precioCents,
          billeData: billeDataCred,
        fuente: "finalizar_viaje_seguro_cf",
        existingLedgerSnap: negocioGratisLedgerSnapPre ?? undefined,
      });
      if (cred.applied || cred.alreadyCredited) {
        facturaSaldoPrepagoComisionRd = cred.saldoPrepagoDespues;
      }
      prepagoGratisPatch = cred.patchViaje;
    }

    tx.update(viajeRef, {
      estado: "completado",
      completado: true,
      activo: false,
      precio_cents: precioCents,
      comision_cents: comisionCents,
      ganancia_cents: gananciaCents,
      comisionPorcentaje: comisionPctAplicada,
      ...incentivoViajePatch,
      ...negocioAliadoPatch,
      ...prepagoGratisPatch,
      ...regresoOmitidoPatch,
      precio: fromCents(precioCents),
      comision: fromCents(comisionCents),
      gananciaTaxista: fromCents(gananciaCents),
      comisionCalculada: true,
      comisionCalculadaEn: FieldValue.serverTimestamp(),
      finalizadoEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
      metodoPagoNormalizado: metodoNorm,
      elegibleLiquidacionSemanal: elegibleLiquidacionSemanalCache(elegibilidadSemanal),
      // Snapshot perfil + saldo prepago post-cierre (factura inmutable).
      bancoTaxista: perfilFacturaSnap.bancoTaxista,
      numeroCuentaTaxista: perfilFacturaSnap.numeroCuentaTaxista,
      tipoCuentaTaxista: perfilFacturaSnap.tipoCuentaTaxista,
      titularCuentaTaxista: perfilFacturaSnap.titularCuentaTaxista,
      ciTaxista: perfilFacturaSnap.ciTaxista,
      facturaSaldoPrepagoComisionRd,
    });

    const taxistaUserPatch: AnyMap = {
      viajeActivoId: "",
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    };
    if (String(uData.siguienteViajeId ?? "").trim() === viajeId) {
      taxistaUserPatch.siguienteViajeId = "";
    }
    if (String(uData.viajeEncoladoId ?? "").trim() === viajeId) {
      taxistaUserPatch.viajeEncoladoId = "";
    }
    tx.set(db().collection("usuarios").doc(uidTaxista), taxistaUserPatch, {
      merge: true,
    });
    if (uidCliente) {
      tx.set(
        db().collection("usuarios").doc(uidCliente),
        {
          viajeActivoId: "",
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }

    const bolaPatch = patchBolaPuebloTrasViajeEspejoFinalizado(
      viajeId,
      d,
      facturaSaldoPrepagoComisionRd,
      bolaComisionAplicada,
    );
    if (bolaPatch) {
      const bolaId = bolaIdDesdeViajeEspejo(d);
      tx.set(db().collection("bolas_pueblo").doc(bolaId), bolaPatch, { merge: true });
    }

    return { ok: true, viajeId, alreadyCompleted: false, uidTaxista };
  });

  if ((result as AnyMap).alreadyCompleted === true) {
    try {
      const vHeal = await viajeRef.get();
      const vd = (vHeal.data() ?? {}) as AnyMap;
      if (vHeal.exists && (vd.completado === true || normalizeEstadoViajeDoc(vd.estado) === "completado")) {
        await syncBolaPuebloTrasViajeEspejoFinalizado(viajeId, vd);
        await sanarPrepagoComisionViajeCerradoSiFalta(viajeId, vd);
      }
    } catch (healErr: unknown) {
      logger.warn("[BOLA_AHORRO] sync bola heal post-alreadyCompleted falló", { viajeId, healErr });
    }
  }

  const uidT = String((result as AnyMap).uidTaxista ?? "").trim();
  if (uidT) {
    try {
      await syncTaxistaBloqueoOperativo(uidT);
    } catch (syncErr: unknown) {
      logger.error("[FINALIZAR_WARN] syncTaxistaBloqueoOperativo falló (viaje ya cerrado en tx)", {
        uidT,
        viajeId,
        syncErr,
      });
    }
  }
  if (uidT && (result as AnyMap).alreadyCompleted !== true) {
    try {
      const vPost = await viajeRef.get();
      const vdPost = (vPost.data() ?? {}) as AnyMap;
      const uidClientePost = String(vdPost.uidCliente ?? vdPost.clienteId ?? "").trim();
      if (uidClientePost && vdPost.corporativo !== true) {
        const { enviarPushUid } = await import("./corporativo_notificaciones.js");
        void enviarPushUid(
          uidClientePost,
          "Viaje finalizado",
          "Tu factura está lista. Toca para ver el resumen.",
          { type: "viaje_completado", viajeId },
        ).catch((e) =>
          logger.warn("notificarClienteViajeCompletado", { viajeId, uidClientePost, e }),
        );
      }
      if (vdPost.corporativo === true) {
        const { acumularViajeCorporativoEnPeriodo } = await import(
          "./corporativo_billing.js"
        );
        await acumularViajeCorporativoEnPeriodo(viajeId, vdPost);
        const { notificarViajeCorporativoCompletado } = await import(
          "./corporativo_abordaje.js"
        );
        void notificarViajeCorporativoCompletado(viajeId, vdPost).catch(
          (e) => logger.warn("notificarViajeCorporativoCompletado", { viajeId, e }),
        );
        try {
          const { refrescarChoferOperacionCorporativa } = await import(
            "./corporativo_rutas.js"
          );
          await refrescarChoferOperacionCorporativa(uidT);
        } catch (opErr: unknown) {
          logger.warn("[FINALIZAR_WARN] refrescarChoferOperacionCorporativa falló", {
            viajeId,
            uidT,
            opErr,
          });
        }
      }
    } catch (corpErr: unknown) {
      logger.error("[FINALIZAR_WARN] acumularViajeCorporativoEnPeriodo falló", {
        viajeId,
        corpErr,
      });
    }
  }

  try {
    await markIdempotencyDone(idem.ref, result as AnyMap);
  } catch (idemErr: unknown) {
    logger.error("[FINALIZAR_WARN] markIdempotencyDone falló", { viajeId, idemErr });
  }
  } catch (e: unknown) {
    if (e instanceof HttpsError) throw e;
    const msg = e instanceof Error ? e.message : String(e);
    logger.error("[FINALIZAR_FATAL] finalizarViajeSeguro", e);
    throw new HttpsError(
      "internal",
      `Error interno al finalizar: ${msg}`,
    );
  }
});
export const reportarTransferenciaClienteSeguro = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "cliente" && role !== "admin") {
    throw new HttpsError("permission-denied", "Rol no autorizado");
  }

  const viajeId = String(request.data?.viajeId ?? "").trim();
  const comprobanteUrl = String(request.data?.comprobanteUrl ?? "").trim();
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  if (!comprobanteUrl) throw new HttpsError("invalid-argument", "Falta comprobanteUrl");

  const viajeRef = db().collection("viajes").doc(viajeId);
  await db().runTransaction(async (tx) => {
    const snap = await tx.get(viajeRef);
    if (!snap.exists) throw new HttpsError("not-found", "Viaje no existe");
    const d = (snap.data() ?? {}) as AnyMap;
    const uidCliente = String(d.uidCliente ?? d.clienteId ?? "").trim();
    if (role !== "admin" && uidCliente !== uidActor) {
      throw new HttpsError("permission-denied", "No autorizado para este viaje");
    }
    tx.update(viajeRef, {
      comprobanteTransferenciaUrl: comprobanteUrl,
      transferenciaConfirmada: false,
      estadoPago: "pagado",
      "payment.status": "pending_admin_confirmation",
      "payment.provider": "transfer",
      "payment.updatedAt": FieldValue.serverTimestamp(),
      transferenciaReportadaEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    });
  });
  return { ok: true, viajeId };
});

// Admin valida transferencia sin tocar estado del viaje.
export const confirmarTransferenciaAdminSeguro = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "admin") throw new HttpsError("permission-denied", "Solo admin");

  const viajeId = String(request.data?.viajeId ?? "").trim();
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");

  const viajeRef = db().collection("viajes").doc(viajeId);
  const viajeSnap = await viajeRef.get();
  if (!viajeSnap.exists) throw new HttpsError("not-found", "Viaje no existe");
  const viajeData = (viajeSnap.data() ?? {}) as AnyMap;
  const metodoNorm = metodoPagoNormalizadoDesde(viajeData);
  const elegibilidadSemanal = {
    metodoPagoNormalizado: metodoNorm,
    estadoPago: "verificado",
    liquidado: viajeData.liquidado === true,
  };
  await viajeRef.set({
    transferenciaConfirmada: true,
    estadoPago: "verificado",
    metodoPagoNormalizado: metodoNorm,
    elegibleLiquidacionSemanal: elegibleLiquidacionSemanalCache(elegibilidadSemanal),
    "payment.status": "bank_transfer_validated",
    "payment.provider": "transfer",
    "payment.updatedAt": FieldValue.serverTimestamp(),
    pagoATaxistaPendiente: false,
    pagoTaxistaPendiente: false,
    updatedAt: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
  }, { merge: true });
  return { ok: true, viajeId };
});

// Taxista confirma que recibió la transferencia del cliente.
// Misma escritura que `confirmarTransferenciaAdminSeguro`, pero validando
// que el actor sea precisamente el `uidTaxista` del viaje. El admin sigue
// pudiendo validar como respaldo (la CF de admin no se ha tocado).
export const confirmarTransferenciaTaxistaSeguro = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "No autenticado");
  }
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "taxista" && role !== "admin") {
    throw new HttpsError("permission-denied", "Rol no autorizado");
  }

  const viajeId = String(request.data?.viajeId ?? "").trim();
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");

  const viajeRef = db().collection("viajes").doc(viajeId);
  await db().runTransaction(async (tx) => {
    const snap = await tx.get(viajeRef);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Viaje no existe");
    }
    const d = (snap.data() ?? {}) as AnyMap;

    // El admin puede confirmar cualquiera; el taxista solo el suyo.
    const uidTaxistaDoc = String(d.uidTaxista ?? "").trim();
    if (role !== "admin" && uidTaxistaDoc !== uidActor) {
      throw new HttpsError(
        "permission-denied",
        "No autorizado para este viaje"
      );
    }

    // Solo tiene sentido confirmar si ya hay comprobante reportado por el cliente.
    const comprobante = String(d.comprobanteTransferenciaUrl ?? "").trim();
    if (!comprobante) {
      throw new HttpsError(
        "failed-precondition",
        "Aún no hay comprobante reportado por el cliente"
      );
    }

    // Idempotencia básica: si ya estaba confirmada, devolver ok sin reescribir.
    if (d.transferenciaConfirmada === true) {
      return;
    }

    const metodoNorm = metodoPagoNormalizadoDesde(d);
    const elegibilidadSemanal = {
      metodoPagoNormalizado: metodoNorm,
      estadoPago: "verificado",
      liquidado: d.liquidado === true,
    };
    tx.update(viajeRef, {
      transferenciaConfirmada: true,
      transferenciaConfirmadaPor: role === "admin" ? "admin" : "taxista",
      transferenciaConfirmadaAt: FieldValue.serverTimestamp(),
      estadoPago: "verificado",
      metodoPagoNormalizado: metodoNorm,
      elegibleLiquidacionSemanal: elegibleLiquidacionSemanalCache(elegibilidadSemanal),
      "payment.status": "bank_transfer_validated",
      "payment.provider": "transfer",
      "payment.updatedAt": FieldValue.serverTimestamp(),
      pagoATaxistaPendiente: false,
      pagoTaxistaPendiente: false,
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    });
  });
  return { ok: true, viajeId };
});

/** Taxista: confirmó que recibió el efectivo del cliente (post-cierre o cambio desde tarjeta). */
export const confirmarCobroEfectivoTaxistaSeguro = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "No autenticado");
  }
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);

  const viajeId = String(request.data?.viajeId ?? "").trim();
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");

  const viajeRef = db().collection("viajes").doc(viajeId);
  let sinCambios = false;

  await db().runTransaction(async (tx) => {
    const snap = await tx.get(viajeRef);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Viaje no existe");
    }
    const d = (snap.data() ?? {}) as AnyMap;

    const val = validarActorConfirmarCobroEfectivo({ uidActor, role, viaje: d });
    if (!val.ok) {
      throw new HttpsError(val.code, val.message);
    }

    if (!metodoViajeEsEfectivo(d)) {
      throw new HttpsError("failed-precondition", "Este viaje no está en efectivo");
    }

    const plan = calcularPatchConfirmarCobroEfectivo(d, role);
    if (plan.yaConfirmado) {
      sinCambios = true;
      return;
    }

    tx.update(viajeRef, plan.viajePatch);

    if (plan.limpiaDeuda && plan.uidCliente) {
      const userRef = db().collection("usuarios").doc(plan.uidCliente);
      const uSnap = await tx.get(userRef);
      const u = (uSnap.data() ?? {}) as AnyMap;
      const next = simularLimpiezaDeudaCliente(u, plan.montoRd);
      tx.set(
        userRef,
        {
          tieneCobroViajePendiente: next.tieneCobroViajePendiente,
          deudaViajesClienteRd: next.deudaViajesClienteRd,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }
  });

  return { ok: true, viajeId, sinCambios };
});

export const rechazarTransferenciaAdminSeguro = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "admin") throw new HttpsError("permission-denied", "Solo admin");

  const viajeId = String(request.data?.viajeId ?? "").trim();
  const motivo = String(request.data?.motivo ?? "").trim();
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");

  const viajeRef = db().collection("viajes").doc(viajeId);
  await viajeRef.set({
    transferenciaConfirmada: false,
    estadoPago: "pendiente",
    "payment.status": "bank_transfer_rejected",
    "payment.provider": "transfer",
    "payment.updatedAt": FieldValue.serverTimestamp(),
    pagoATaxistaPendiente: false,
    pagoTaxistaPendiente: false,
    motivoRechazoTransferencia: motivo,
    transferenciaRechazadaEn: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
  }, { merge: true });
  return { ok: true, viajeId };
});

export const approvePayment = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uid = request.auth.uid;
  if ((await getRole(uid)) !== "admin") throw new HttpsError("permission-denied", "Solo admin");
  await assertLegacyPagosTaxistasFlowsDisabled();

  const pagoId = typeof request.data?.pagoId === "string" ? request.data.pagoId.trim() : "";
  const notaAdmin = typeof request.data?.notaAdmin === "string" ? request.data.notaAdmin.trim() : "";
  const idemKey = typeof request.data?.idempotencyKey === "string" ? request.data.idempotencyKey.trim() : "";
  if (!pagoId) throw new HttpsError("invalid-argument", "Falta pagoId");
  if (!idemKey) throw new HttpsError("invalid-argument", "Falta idempotencyKey");

  const idem = await ensureIdempotencyStart(idemKey, "approve_payment", uid);
  if (idem.done) return idem.result;

  const { excluirEfectivoDePagoSemanal } = await getFinanceConfig();

  const pagoRef = db().collection("pagos_taxistas").doc(pagoId);
  const result = await db().runTransaction(async (tx) => {
    const snap = await tx.get(pagoRef);
    if (!snap.exists) throw new HttpsError("not-found", "Pago no encontrado");
    const data = (snap.data() ?? {}) as AnyMap;
    const estado = String(data.estado ?? "").trim().toLowerCase();
    const uidTaxista = String(data.uidTaxista ?? "");
    if (!uidTaxista) throw new HttpsError("failed-precondition", "Pago sin uidTaxista");
    const fechaInicioSemana =
      toDateFromUnknown(data.fechaInicioSemana) ??
      toDateFromUnknown(data.fechaInicio);
    const fechaFinSemana =
      toDateFromUnknown(data.fechaFinSemana) ??
      toDateFromUnknown(data.fechaFin);

    if (estado === "pagado") return { ok: true, pagoId, alreadyProcessed: true, estado: "pagado" };
    if (estado === "rechazado") throw new HttpsError("failed-precondition", "Pago ya rechazado");
    if (estado !== "pendiente" && estado !== "pendiente_verificacion") {
      throw new HttpsError("failed-precondition", `Estado no válido: ${estado}`);
    }

    let viajesLiquidados: string[] = [];
    let viajesDocs: DocumentSnapshot[] = [];
    if (fechaInicioSemana && fechaFinSemana) {
      const viajesSnap = await tx.get(
        db()
          .collection("viajes")
          .where("uidTaxista", "==", uidTaxista)
          .where("completado", "==", true)
          .where("finalizadoEn", ">=", fechaInicioSemana)
          .where("finalizadoEn", "<=", fechaFinSemana)
          .orderBy("finalizadoEn", "desc")
          .limit(200),
      );
      viajesDocs = viajesSnap.docs;
      viajesLiquidados = excluirEfectivoDePagoSemanal
        ? viajesDocs
            .filter((doc) => esElegibleLiquidacionSemanal((doc.data() ?? {}) as AnyMap))
            .map((doc) => doc.id)
        : viajesDocs.map((doc) => doc.id);
    }

    const now = FieldValue.serverTimestamp();
    for (const doc of viajesDocs) {
      if (!viajesLiquidados.includes(doc.id)) continue;
      const vd = (doc.data() ?? {}) as AnyMap;
      if (vd.liquidado === true) continue;
      tx.update(doc.ref, {
        liquidado: true,
        liquidacionSemanalId: `legacy_pago_taxista:${pagoId}`,
        liquidadoEn: now,
        liquidadoPorUid: uid,
        updatedAt: now,
        actualizadoEn: now,
      });
    }

    tx.update(pagoRef, {
      estado: "pagado",
      fechaPago: FieldValue.serverTimestamp(),
      verificadoPor: uid,
      verificadoEn: FieldValue.serverTimestamp(),
      notaAdmin,
      fechaInicioSemana: fechaInicioSemana ?? null,
      fechaFinSemana: fechaFinSemana ?? null,
      viajesLiquidados,
      updatedAt: FieldValue.serverTimestamp(),
    });

    tx.set(
      db().collection("usuarios").doc(uidTaxista),
      {
        semanaPendiente: null,
        ultimoPago: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    return { ok: true, pagoId, alreadyProcessed: false, estado: "pagado" };
  });

  const pagoSnap = await pagoRef.get();
  const uidTaxista = String((pagoSnap.data() ?? {}).uidTaxista ?? "");
  if (uidTaxista) {
    const tiene = await syncTienePagoPendiente(uidTaxista);
    await syncPoolsPorPagoSemanal(uidTaxista, tiene);
  }
  await markIdempotencyDone(idem.ref, result);
  logAdminAudit({
    action: "approve_payment",
    actorUid: uid,
    resourceType: "pago_taxista",
    resourceId: pagoId,
    metadata: {
      notaAdminLen: notaAdmin.length,
      result: result as AnyMap,
    },
  });
  return result;
});

export const rejectPayment = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uid = request.auth.uid;
  if ((await getRole(uid)) !== "admin") throw new HttpsError("permission-denied", "Solo admin");
  await assertLegacyPagosTaxistasFlowsDisabled();

  const pagoId = typeof request.data?.pagoId === "string" ? request.data.pagoId.trim() : "";
  const notaAdminRaw = typeof request.data?.notaAdmin === "string" ? request.data.notaAdmin.trim() : "";
  const notaAdmin = notaAdminRaw || "Comprobante no válido";
  const idemKey = typeof request.data?.idempotencyKey === "string" ? request.data.idempotencyKey.trim() : "";
  if (!pagoId) throw new HttpsError("invalid-argument", "Falta pagoId");
  if (!idemKey) throw new HttpsError("invalid-argument", "Falta idempotencyKey");

  const idem = await ensureIdempotencyStart(idemKey, "reject_payment", uid);
  if (idem.done) return idem.result;

  const pagoRef = db().collection("pagos_taxistas").doc(pagoId);
  const result = await db().runTransaction(async (tx) => {
    const snap = await tx.get(pagoRef);
    if (!snap.exists) throw new HttpsError("not-found", "Pago no encontrado");
    const data = (snap.data() ?? {}) as AnyMap;
    const estado = String(data.estado ?? "").trim().toLowerCase();

    if (estado === "rechazado") return { ok: true, pagoId, alreadyProcessed: true, estado: "rechazado" };
    if (estado === "pagado") throw new HttpsError("failed-precondition", "Pago ya aprobado");
    if (estado !== "pendiente" && estado !== "pendiente_verificacion") {
      throw new HttpsError("failed-precondition", `Estado no válido: ${estado}`);
    }

    tx.update(pagoRef, {
      estado: "rechazado",
      notaAdmin,
      verificadoPor: uid,
      verificadoEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    return { ok: true, pagoId, alreadyProcessed: false, estado: "rechazado" };
  });

  const pagoSnap = await pagoRef.get();
  const uidTaxista = String((pagoSnap.data() ?? {}).uidTaxista ?? "");
  if (uidTaxista) {
    const tiene = await syncTienePagoPendiente(uidTaxista);
    await syncPoolsPorPagoSemanal(uidTaxista, tiene);
  }
  await markIdempotencyDone(idem.ref, result);
  logAdminAudit({
    action: "reject_payment",
    actorUid: uid,
    resourceType: "pago_taxista",
    resourceId: pagoId,
    metadata: {
      notaAdminLen: notaAdmin.length,
      result: result as AnyMap,
    },
  });
  return result;
});

type PoolModoConductor = "motor" | "vehiculo";

function poolModoConductorFromUser(u: AnyMap): PoolModoConductor {
  let raw = String(u.tipoServicio ?? "").trim().toLowerCase();
  if (!raw && u.vehiculo && typeof u.vehiculo === "object") {
    raw = String((u.vehiculo as AnyMap).tipoServicio ?? "").trim().toLowerCase();
  }
  return raw === "motor" ? "motor" : "vehiculo";
}

function viajeCoincideModoConductor(viajeTipo: string, modo: PoolModoConductor): boolean {
  const t = viajeTipo.trim().toLowerCase() || "normal";
  if (modo === "motor") return t === "motor";
  return t !== "motor" && t !== "turismo";
}

const CANAL_TURISMO_POOL = "turismo_pool";

function esTurismoPoolTomable(d: AnyMap): boolean {
  const tipo = String(d.tipoServicio ?? "").trim().toLowerCase();
  const canal = String(d.canalAsignacion ?? "").trim().toLowerCase();
  if (tipo !== "turismo" || canal !== CANAL_TURISMO_POOL) return false;
  if (String(d.uidTaxista ?? d.taxistaId ?? "").trim()) return false;
  const estado = String(d.estado ?? "").trim().toLowerCase();
  const estadosOk = new Set([
    "pendiente",
    "pendiente_pago",
    "pendiente_admin",
    "pendienteadmin",
    "buscando",
    "disponible",
  ]);
  return estadosOk.has(estado);
}

function choferTurismoEstadoOperativo(estadoRaw: unknown): boolean {
  const e = String(estadoRaw ?? "").trim().toLowerCase();
  return e === "aprobado" || e === "activo";
}

/** Pool claim: solo bloquea si el viaje referido está operativamente en curso (no corp informativo ni terminal). */
function viajeOperativoBloqueanteParaClaimPool(
  v: AnyMap,
  choferUid: string,
): boolean {
  const tx = String(v.uidTaxista ?? v.taxistaId ?? "").trim();
  if (!tx || tx !== choferUid) return false;
  if (v.activo !== true || v.completado === true) return false;
  if (esCorporativoModoInformativo(v)) return false;
  const estado = String(v.estado ?? "").toLowerCase();
  if (
    estado === "pendiente" ||
    estado === "pendiente_pago" ||
    estado === "completado" ||
    estado === "cancelado" ||
    estado === "finalizado" ||
    estado === "rechazado"
  ) {
    return false;
  }
  return (
    estado === "aceptado" ||
    estado === "en_camino_pickup" ||
    estado === "encaminopickup" ||
    estado === "a_bordo" ||
    estado === "abordo" ||
    estado === "en_origen_esperando_codigo" ||
    estado === "esperando_codigo_encargado" ||
    estado === "pendiente_codigo" ||
    estado === "en_curso" ||
    estado === "encurso"
  );
}

export const aceptarViajeSeguro = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "taxista" && role !== "admin") {
    throw new HttpsError("permission-denied", "Rol no autorizado");
  }

  const viajeId = typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
  const nombreTaxista = typeof request.data?.nombreTaxista === "string" ? request.data.nombreTaxista.trim() : "";
  const telefono = typeof request.data?.telefono === "string" ? request.data.telefono.trim() : "";
  const placa = typeof request.data?.placa === "string" ? request.data.placa.trim() : "";
  const tipoVehiculo = typeof request.data?.tipoVehiculo === "string" ? request.data.tipoVehiculo.trim() : "";
  const idemKey = typeof request.data?.idempotencyKey === "string" ? request.data.idempotencyKey.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  if (!idemKey) throw new HttpsError("invalid-argument", "Falta idempotencyKey");

  const idem = await ensureIdempotencyStart(idemKey, "aceptar_viaje_seguro", uidActor);
  if (idem.done) return idem.result;

  const prepagoCfg = await getComisionPrepagoConfig();
  const comisionPctGlobal = await getComisionViajePorcentajeCached();

  const viajeRef = db().collection("viajes").doc(viajeId);
  const userRef = db().collection("usuarios").doc(uidActor);
  const result = await db().runTransaction(async (tx) => {
    const vSnap = await tx.get(viajeRef);
    if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no existe");
    const d = (vSnap.data() ?? {}) as AnyMap;

    const estado = String(d.estado ?? "");
    const uidTaxistaActual = String(d.uidTaxista ?? "");
    const taxistaIdActual = String(d.taxistaId ?? "");
    const now = new Date();

    const estadoPermitido = estado === "pendiente" || estado === "pendiente_pago" || estado === "pendiente_admin" || estado === "buscando" || estado === "disponible";
    if (!estadoPermitido) throw new HttpsError("failed-precondition", "estado-no-pendiente");

    if (uidTaxistaActual || taxistaIdActual) {
      if (uidTaxistaActual === uidActor || taxistaIdActual === uidActor) {
        // Reentrada / alreadyTaken: asegurar activo + viajeActivoId (multiparada/claim parcial).
        tx.set(
          viajeRef,
          {
            activo: true,
            estado: "aceptado",
            actualizadoEn: FieldValue.serverTimestamp(),
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true },
        );
        tx.set(
          userRef,
          {
            viajeActivoId: viajeId,
            actualizadoEn: FieldValue.serverTimestamp(),
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true },
        );
        return { ok: true, viajeId, alreadyTaken: true };
      }
      throw new HttpsError("failed-precondition", "ya-asignado");
    }

    const acceptAfter = d.acceptAfter;
    if (acceptAfter && typeof (acceptAfter as { toDate?: () => Date }).toDate === "function") {
      const aa = (acceptAfter as { toDate: () => Date }).toDate();
      if (aa > now) throw new HttpsError("failed-precondition", "acceptAfter-futuro");
    }

    const reservadoPor = String(d.reservadoPor ?? "");
    const reservadoHastaRaw = d.reservadoHasta;
    if (reservadoPor && reservadoPor !== uidActor) {
      const reservadoHasta = reservadoHastaRaw && typeof (reservadoHastaRaw as { toDate?: () => Date }).toDate === "function"
        ? (reservadoHastaRaw as { toDate: () => Date }).toDate()
        : null;
      const vigente = !reservadoHasta || reservadoHasta > now;
      if (vigente) throw new HttpsError("failed-precondition", "reservado-otro");
    }

    const uSnap = await tx.get(userRef);
    const uData = (uSnap.data() ?? {}) as AnyMap;
    assertTaxistaAptoParaClaimPool(uData);
    if (uData.tienePagoPendiente === true) {
      throw new HttpsError("failed-precondition", "bloqueado-pago-semanal");
    }
    const billeSnap = await tx.get(db().collection("billeteras_taxista").doc(uidActor));
    if (bloqueoOperativoPrepago(
      billeSnap.data() as AnyMap | undefined,
      prepagoCfg.minimoOperativoRd,
      prepagoCfg.permitirViajeConPrepagoParcial,
    )) {
      throw new HttpsError("failed-precondition", "bloqueado-comision-efectivo");
    }
    if (prepagoInsuficienteParaViajeEfectivo({
      billeData: billeSnap.data() as AnyMap | undefined,
      viajeData: d,
      globalComisionPct: comisionPctGlobal,
      permitirViajeConPrepagoParcial: prepagoCfg.permitirViajeConPrepagoParcial,
    })) {
      throw new HttpsError("failed-precondition", PREPAGO_INSUFICIENTE_COMISION_VIAJE);
    }
    const viajeActivoId = String(uData.viajeActivoId ?? "").trim();
    if (viajeActivoId && viajeActivoId !== viajeId) {
      const bloqueanteSnap = await tx.get(
        db().collection("viajes").doc(viajeActivoId),
      );
      if (bloqueanteSnap.exists) {
        const bv = (bloqueanteSnap.data() ?? {}) as AnyMap;
        if (viajeOperativoBloqueanteParaClaimPool(bv, uidActor)) {
          throw new HttpsError("failed-precondition", "taxista-ocupado");
        }
      }
      tx.set(
        userRef,
        {
          viajeActivoId: "",
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }

    const poolModo = poolModoConductorFromUser(uData);
    const viajeTipo = String(d.tipoServicio ?? "normal");
    const esTurismoPool = esTurismoPoolTomable(d);
    let vehiculoTurismoClaim: AnyMap | null = null;
    if (esTurismoPool) {
      const choferSnap = await tx.get(db().collection("choferes_turismo").doc(uidActor));
      const choferData = (choferSnap.data() ?? {}) as AnyMap;
      if (!choferTurismoEstadoOperativo(choferData.estado)) {
        throw new HttpsError("failed-precondition", "chofer-turismo-no-aprobado");
      }
      const evalVeh = evaluarVehiculoTurismoEnChofer({ choferData, vData: d });
      if (!evalVeh.ok) {
        throw new HttpsError(
          "failed-precondition",
          evalVeh.mensaje ?? "vehiculo-turismo-no-compatible",
        );
      }
      vehiculoTurismoClaim = evalVeh.vehiculo;
    } else if (!viajeCoincideModoConductor(viajeTipo, poolModo)) {
      throw new HttpsError("failed-precondition", "tipo-servicio-no-coincide");
    }

    const uidCliente = String(d.uidCliente ?? d.clienteId ?? "").trim();

    const tipoCondClaim = tipoVehiculo || String(uData.tipoVehiculo ?? "");
    if (!esTurismoPool && viajeTipo === "normal") {
      if (!conductorPuedeTomarPorVehiculo(d, tipoCondClaim)) {
        throw new HttpsError("failed-precondition", "vehiculo-no-compatible");
      }
    }

    const tel = telefono || String(uData.telefono ?? "");
    const placaFinal =
      placa ||
      String(vehiculoTurismoClaim?.placa ?? uData.placa ?? "");
    const tipo =
      tipoVehiculo ||
      String(
        vehiculoTurismoClaim?.tipo ??
          uData.tipoVehiculo ??
          "",
      );
    const marca = String(
      vehiculoTurismoClaim?.marca ?? uData.marca ?? uData.vehiculoMarca ?? "",
    );
    const modelo = String(
      vehiculoTurismoClaim?.modelo ??
        uData.modelo ??
        uData.vehiculoModelo ??
        "",
    );
    const color = String(
      vehiculoTurismoClaim?.color ?? uData.color ?? uData.vehiculoColor ?? "",
    );

    const tipoServicio = String(d.tipoServicio ?? "normal");
    let tipoVehiculoFormateado = tipo;
    if (tipoServicio === "motor") tipoVehiculoFormateado = "🛵 MOTOR 🛵";
    else if (tipoServicio === "turismo") tipoVehiculoFormateado = "🏝️ TURISMO 🏝️";
    else if (tipoServicio === "normal") tipoVehiculoFormateado = "🚗 NORMAL";

    const perfilBancoSnap = snapshotPerfilTaxistaParaFactura(uData);

    const pinExistente = String(d.codigoVerificacion ?? "")
      .replace(/\D/g, "")
      .trim();
    const pinPatch =
      pinExistente.length === 6
        ? {}
        : {
            codigoVerificacion: uidCliente
              ? resolverPinCliente(uidCliente, uData)
              : String(100000 + Math.floor(Math.random() * 900000)),
            codigoVerificado: false,
          };

    tx.update(viajeRef, {
      uidTaxista: uidActor,
      taxistaId: uidActor,
      nombreTaxista: nombreTaxista || String(uData.nombre ?? uData.displayName ?? "taxista"),
      telefono: tel,
      placa: placaFinal,
      tipoVehiculo: tipoVehiculoFormateado,
      tipoVehiculoOriginal: tipo,
      marca,
      modelo,
      color,
      latTaxista: 0.0,
      lonTaxista: 0.0,
      driverLat: 0.0,
      driverLon: 0.0,
      bancoTaxista: perfilBancoSnap.bancoTaxista,
      numeroCuentaTaxista: perfilBancoSnap.numeroCuentaTaxista,
      tipoCuentaTaxista: perfilBancoSnap.tipoCuentaTaxista,
      titularCuentaTaxista: perfilBancoSnap.titularCuentaTaxista,
      ciTaxista: perfilBancoSnap.ciTaxista,
      estado: "aceptado",
      aceptado: true,
      rechazado: false,
      activo: true,
      aceptadoEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
      reservadoPor: "",
      reservadoHasta: null,
      ignoradosPor: FieldValue.delete(),
      ...pinPatch,
    });

    tx.set(userRef, {
      viajeActivoId: viajeId,
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    }, { merge: true });

    if (esTurismoPool) {
      tx.set(
        db().collection("choferes_turismo").doc(uidActor),
        {
          disponible: false,
          viajeActualId: viajeId,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
      if (uidCliente) {
        tx.set(
          db().collection("usuarios").doc(uidCliente),
          {
            viajeActivoId: viajeId,
            updatedAt: FieldValue.serverTimestamp(),
            actualizadoEn: FieldValue.serverTimestamp(),
          },
          { merge: true },
        );
      }
    }

    return { ok: true, viajeId, alreadyTaken: false, esTurismoPool };
  });

  await markIdempotencyDone(idem.ref, result as AnyMap);
  return result;
});

/** Taxista ignora un viaje del pool (misma intención que update client-side de `ignoradosPor`). */
export const ignorarViajePoolSeguro = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "taxista" && role !== "admin") {
    throw new HttpsError("permission-denied", "Rol no autorizado");
  }

  const viajeId = typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
  const idemKey = typeof request.data?.idempotencyKey === "string" ? request.data.idempotencyKey.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  if (!idemKey) throw new HttpsError("invalid-argument", "Falta idempotencyKey");

  const idem = await ensureIdempotencyStart(idemKey, "ignorar_viaje_pool_seguro", uidActor);
  if (idem.done) return idem.result;

  const viajeRef = db().collection("viajes").doc(viajeId);
  const result = await db().runTransaction(async (tx) => {
    const vSnap = await tx.get(viajeRef);
    if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no existe");
    const d = (vSnap.data() ?? {}) as AnyMap;
    const uidAsignado = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
    if (uidAsignado && uidAsignado !== uidActor) {
      throw new HttpsError("permission-denied", "Viaje asignado a otro chofer");
    }
    tx.update(viajeRef, {
      ignoradosPor: FieldValue.arrayUnion(uidActor),
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    });
    return { ok: true, viajeId };
  });

  await markIdempotencyDone(idem.ref, result as AnyMap);
  return result;
});

export const cancelarViajeTaxistaSeguro = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);

  const viajeId = typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
  const idemKey = typeof request.data?.idempotencyKey === "string" ? request.data.idempotencyKey.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  if (!idemKey) throw new HttpsError("invalid-argument", "Falta idempotencyKey");

  const idem = await ensureIdempotencyStart(idemKey, "cancelar_viaje_taxista_seguro", uidActor);
  if (idem.done) return idem.result;

  const viajeRef = db().collection("viajes").doc(viajeId);
  const userRef = db().collection("usuarios").doc(uidActor);

  const result = await db().runTransaction(async (tx) => {
    const vSnap = await tx.get(viajeRef);
    if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no existe");
    const d = (vSnap.data() ?? {}) as AnyMap;

    const uidTxRaw = String(d.uidTaxista ?? "");
    const taxistaIdRaw = String(d.taxistaId ?? "");
    const uidTx = uidTxRaw.trim() ? uidTxRaw.trim() : taxistaIdRaw.trim();
    const esChoferDelViaje = !!uidTx && uidTx === uidActor;

    const uSnap = await tx.get(userRef);
    const uData = (uSnap.data() ?? {}) as AnyMap;
    const viajeActivoId = String(uData.viajeActivoId ?? "").trim();
    const esViajeActivoDelUsuario = viajeActivoId === viajeId;

    const choferTurismoRef = db().collection("choferes_turismo").doc(uidActor);
    const choferTurismoSnap = await tx.get(choferTurismoRef);
    const choferTurismoData = (choferTurismoSnap.data() ?? {}) as AnyMap;
    const esChoferTurismoEnViaje =
      choferTurismoSnap.exists &&
      String(choferTurismoData.viajeActualId ?? "").trim() === viajeId;

    // Autoriza: admin, chofer del doc, viajeActivoId del usuario o chofer turismo activo.
    // Sin exigir rol taxista (choferes turismo pueden no tener rol en usuarios/).
    const autorizado =
      role === "admin" ||
      esChoferDelViaje ||
      esViajeActivoDelUsuario ||
      esChoferTurismoEnViaje;

    if (!autorizado) {
      throw new HttpsError(
        "permission-denied",
        "No autorizado para cancelar este viaje (no eres el conductor asignado).",
      );
    }

    const motivoCancelacionTaxista = resolverMotivoCancelacionTaxistaSeguro(d);

    const uidCliente = uidClienteDesdeViajeDoc(d);
    const esTurismo = String(d.tipoServicio ?? "").trim() === "turismo";
    const uidChoferLimpieza = uidTx || uidActor;

    // Firestore exige todas las lecturas antes de cualquier escritura.
    let choferTurismoLimpiezaSnap = choferTurismoSnap;
    if (esTurismo && uidChoferLimpieza && uidChoferLimpieza !== uidActor) {
      choferTurismoLimpiezaSnap = await tx.get(
        db().collection("choferes_turismo").doc(uidChoferLimpieza),
      );
    }

    // Cancelación total (antes de abordar): limpia viaje en curso del cliente también.
    const cancelPatch: Record<string, unknown> = {
      estado: "cancelado",
      aceptado: false,
      rechazado: true,
      activo: false,
      uidTaxista: "",
      taxistaId: "",
      nombreTaxista: "",
      telefono: "",
      placa: "",
      marca: "",
      modelo: "",
      color: "",
      republicado: false,
      canceladoPor: "taxista",
      canceladoTaxistaEn: FieldValue.serverTimestamp(),
      ...(motivoCancelacionTaxista
        ? { canceladoMotivo: motivoCancelacionTaxista }
        : {}),
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
      pickupConfirmadoEn: FieldValue.delete(),
      inicioEnRutaEn: FieldValue.delete(),
      finalizadoEn: FieldValue.delete(),
      reservadoPor: "",
      reservadoHasta: null,
      ignoradosPor: FieldValue.arrayUnion(uidActor),
    };
    if (esTurismo) {
      cancelPatch.codigoVerificado = false;
      cancelPatch.codigoVerificadoEn = FieldValue.delete();
      cancelPatch.asignacionAutomatica = FieldValue.delete();
      cancelPatch.asignadoPor = FieldValue.delete();
      cancelPatch.asignadoEn = FieldValue.delete();
      cancelPatch.aceptadoEn = FieldValue.delete();
    }

    tx.update(viajeRef, cancelPatch);

    tx.set(userRef, {
      viajeActivoId: "",
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    }, { merge: true });

    if (uidCliente) {
      tx.set(db().collection("usuarios").doc(uidCliente), {
        viajeActivoId: "",
        siguienteViajeId: "",
        updatedAt: FieldValue.serverTimestamp(),
        actualizadoEn: FieldValue.serverTimestamp(),
      }, { merge: true });
    }

    if (esTurismo && uidChoferLimpieza && choferTurismoLimpiezaSnap.exists) {
      const choferData = (choferTurismoLimpiezaSnap.data() ?? {}) as AnyMap;
      const viajeActual = String(choferData.viajeActualId ?? "").trim();
      if (viajeActual === viajeId || viajeActual === "") {
        tx.update(choferTurismoLimpiezaSnap.ref, {
          disponible: true,
          viajeActualId: "",
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        });
      }
    }

    return { ok: true, viajeId, uidCliente };
  });

  const uidClienteNotify = String((result as AnyMap).uidCliente ?? "").trim();
  if (uidClienteNotify) {
    try {
      await enviarPushComisionTaxista(
        uidClienteNotify,
        "Viaje cancelado",
        "El conductor canceló el viaje.",
        "viaje_cancelado_taxista",
        { viajeId },
      );
    } catch (e) {
      logger.warn("[cancelarViajeTaxistaSeguro] FCM cliente", e);
    }
  }

  await markIdempotencyDone(idem.ref, result as AnyMap);
  return result;
});

/**
 * Cliente cancela antes de abordar (sin código / sin a_bordo|en_curso).
 * Admin SDK: marca cancelado y limpia viajeActivoId de cliente y taxista.
 */
export const cancelarViajeClienteSeguro = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;

  const viajeId = typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
  const motivo =
    typeof request.data?.motivo === "string" ? request.data.motivo.trim().slice(0, 500) : "";
  const idemKey =
    typeof request.data?.idempotencyKey === "string" ? request.data.idempotencyKey.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  if (!idemKey) throw new HttpsError("invalid-argument", "Falta idempotencyKey");

  const idem = await ensureIdempotencyStart(idemKey, "cancelar_viaje_cliente_seguro", uidActor);
  if (idem.done) return idem.result;

  const viajeRef = db().collection("viajes").doc(viajeId);

  const result = await db().runTransaction(async (tx) => {
    const vSnap = await tx.get(viajeRef);
    if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no existe");
    const d = (vSnap.data() ?? {}) as AnyMap;

    const uidCliente = uidClienteDesdeViajeDoc(d);
    if (!uidCliente || uidCliente !== uidActor) {
      throw new HttpsError("permission-denied", "No autorizado para este viaje");
    }

    const estadoNorm = normalizeEstadoViajeDoc(d.estado);
    if (estadoNorm === "completado") {
      throw new HttpsError("failed-precondition", "El viaje ya finalizó");
    }
    if (estadoNorm === "cancelado") {
      return { ok: true, viajeId, alreadyCancelled: true };
    }
    if (estadoNorm === "a_bordo" || estadoNorm === "en_curso") {
      throw new HttpsError(
        "failed-precondition",
        "No se puede cancelar después de abordar o con el viaje en curso",
      );
    }

    if (!viajeCancelableAntesAbordarApp(estadoNorm)) {
      throw new HttpsError("failed-precondition", "No se puede cancelar en este estado");
    }

    const uidTx = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
    const esTurismo = String(d.tipoServicio ?? "").trim() === "turismo";

    // Firestore exige todas las lecturas antes de cualquier escritura.
    let choferTurismoSnap: DocumentSnapshot | null = null;
    if (esTurismo && uidTx) {
      choferTurismoSnap = await tx.get(db().collection("choferes_turismo").doc(uidTx));
    }

    tx.update(viajeRef, {
      estado: "cancelado",
      aceptado: false,
      rechazado: true,
      activo: false,
      uidTaxista: "",
      taxistaId: "",
      nombreTaxista: "",
      telefono: "",
      placa: "",
      marca: "",
      modelo: "",
      color: "",
      republicado: false,
      canceladoPor: "cliente",
      motivoCancelacion: motivo,
      canceladoClienteEn: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
      pickupConfirmadoEn: FieldValue.delete(),
      inicioEnRutaEn: FieldValue.delete(),
      finalizadoEn: FieldValue.delete(),
      reservadoPor: "",
      reservadoHasta: null,
    });

    tx.set(
      db().collection("usuarios").doc(uidActor),
      {
        viajeActivoId: "",
        siguienteViajeId: "",
        updatedAt: FieldValue.serverTimestamp(),
        actualizadoEn: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    if (uidTx) {
      tx.set(
        db().collection("usuarios").doc(uidTx),
        {
          viajeActivoId: "",
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        },
        { merge: true },
      );
    }

    if (choferTurismoSnap?.exists) {
      const choferData = (choferTurismoSnap.data() ?? {}) as AnyMap;
      const viajeActual = String(choferData.viajeActualId ?? "").trim();
      if (viajeActual === viajeId || viajeActual === "") {
        tx.update(choferTurismoSnap.ref, {
          disponible: true,
          viajeActualId: "",
          updatedAt: FieldValue.serverTimestamp(),
          actualizadoEn: FieldValue.serverTimestamp(),
        });
      }
    }

    return { ok: true, viajeId, uidTaxista: uidTx };
  });

  await markIdempotencyDone(idem.ref, result as AnyMap);
  return result;
});

/** Tras cualquier cambio en la billetera, re-sincroniza bandera y pools (prepago / legacy). */
export const onBilleteraTaxistaWritten = onDocumentWritten("billeteras_taxista/{uid}", async (event) => {
  const uid = String(event.params?.uid ?? "").trim();
  if (!uid) return;
  const afterData = (event.data?.after.data() ?? {}) as AnyMap;
  const pendAntes = comisionPendienteDesdeSnap(event.data?.before);
  const pendDespues = comisionPendienteDesdeSnap(event.data?.after);
  const saldoAntes = saldoPrepagoDesdeSnap(event.data?.before);
  const saldoDespues = saldoPrepagoDesdeSnap(event.data?.after);
  const prepagoActivo = afterData.primerViajeComisionGratisConsumido === true;
  try {
    const tiene = await syncTienePagoPendiente(uid);
    await syncPoolsPorPagoSemanal(uid, tiene);
  } catch (e) {
    console.error("[onBilleteraTaxistaWritten]", uid, e);
  }
  await notificarSaldoPrepagoPreventivo(uid, pendDespues, saldoAntes, saldoDespues, prepagoActivo);
  await notificarSaldoPrepagoInsuficiente(uid, pendDespues, saldoAntes, saldoDespues);
  await notificarComisionPendienteInmediata(uid, pendAntes, pendDespues);
  await notificarLegacyComisionTope(uid, pendAntes, pendDespues);
});

/** Re-sincroniza bloqueo operativo cuando cambian deudas/comisión en pools del taxista. */
export const onViajesPoolCommissionWritten = onDocumentWritten("viajes_pool/{poolId}", async (event) => {
  const before = (event.data?.before.data() ?? {}) as AnyMap;
  const after = (event.data?.after.data() ?? {}) as AnyMap;
  const ownerBefore = String(before.ownerTaxistaId ?? "").trim();
  const ownerAfter = String(after.ownerTaxistaId ?? "").trim();

  const changedRelevant =
    ownerBefore !== ownerAfter ||
    before.comisionPendientePagoAdmin !== after.comisionPendientePagoAdmin ||
    before.montoComision !== after.montoComision ||
    before.comisionEstado !== after.comisionEstado;
  if (!changedRelevant) return;

  const owners = new Set<string>();
  if (ownerBefore) owners.add(ownerBefore);
  if (ownerAfter) owners.add(ownerAfter);
  if (owners.size === 0) return;

  for (const uid of owners) {
    try {
      const tiene = await syncTienePagoPendiente(uid);
      await syncPoolsPorPagoSemanal(uid, tiene);
    } catch (e) {
      console.error("[onViajesPoolCommissionWritten]", uid, e);
    }
  }
});

/** Avisa a admins cuando un taxista pasa a bloqueado por comisión (`tienePagoPendiente: true`). */
export const onUsuarioTaxistaBloqueoComision = onDocumentWritten("usuarios/{uid}", async (event) => {
  const uid = String(event.params?.uid ?? "").trim();
  if (!uid) return;
  const before = (event.data?.before.data() ?? {}) as AnyMap;
  const after = (event.data?.after.data() ?? {}) as AnyMap;

  const rol = String(after.rol ?? before.rol ?? "").trim().toLowerCase();
  if (rol !== "taxista" && rol !== "driver") return;

  const antes = before.tienePagoPendiente === true;
  const despues = after.tienePagoPendiente === true;
  if (antes || !despues) return; // Solo transición false -> true.

  const nombre = String(after.nombre ?? "").trim() || uid;
  const telefono = String(after.telefono ?? "").trim();
  const billeSnap = await db().collection("billeteras_taxista").doc(uid).get();
  const bille = (billeSnap.data() ?? {}) as AnyMap;
  const pend = comisionPendienteRdFromBilletera(bille);
  const saldo = saldoPrepagoRdFromBilletera(bille);

  const title = "Taxista bloqueado por comisión";
  const body =
    `${nombre} (${uid}) quedó bloqueado. ` +
    `Saldo prepago RD$${saldo.toFixed(2)}, pendiente RD$${pend.toFixed(2)}.` +
    (telefono ? ` Tel: ${telefono}.` : "");

  await enviarPushAdminsComision(title, body, {
    type: "admin_taxista_bloqueado_comision",
    uidTaxista: uid,
    nombreTaxista: nombre,
    saldoPrepagoRd: saldo.toFixed(2),
    comisionPendienteRd: pend.toFixed(2),
  });
});

/** Taxista (propio uid) o admin: escribe `usuarios.tienePagoPendiente` vía Admin SDK. */
export const sincronizarBloqueoOperativoTaxista = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const actorUid = request.auth.uid;
  const targetRaw = request.data?.uidTaxista;
  const targetUid =
    typeof targetRaw === "string" && targetRaw.trim() ? targetRaw.trim() : actorUid;

  if (targetUid !== actorUid) {
    const actorRole = await getRole(actorUid);
    if (actorRole !== "admin") {
      throw new HttpsError("permission-denied", "Solo admin puede sincronizar otro taxista");
    }
  } else {
    const selfRole = await getRole(actorUid);
    if (selfRole !== "taxista" && selfRole !== "admin") {
      throw new HttpsError("permission-denied", "Solo taxista o admin");
    }
  }

  const tienePagoPendiente = await syncTaxistaBloqueoOperativo(targetUid);
  return { ok: true, uidTaxista: targetUid, tienePagoPendiente };
});

/** Endpoint liviano para escritorio: valida sesión admin y entrega resumen sin usar Firestore SDK en cliente. */
export const desktopAdminSessionInfo = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uid = request.auth.uid;
  const role = await getRole(uid);
  const isAdmin = role === "admin" || role === "administrador";
  if (!isAdmin) {
    throw new HttpsError("permission-denied", "Solo admin");
  }

  const [pendientesSnap, pagadosHoySnap, bloqueadosSnap, comisionPendienteSnap] = await Promise.all([
    db().collection("pagos_taxistas").where("estado", "in", ["pendiente", "pendiente_verificacion"]).limit(200).get(),
    db().collection("pagos_taxistas").where("estado", "==", "pagado").limit(200).get(),
    db().collection("usuarios").where("tienePagoPendiente", "==", true).limit(200).get(),
    db().collection("billeteras_taxista").where("comisionPendiente", ">", 0).limit(200).get(),
  ]);

  const payload = {
    ok: true,
    uid,
    role,
    resumen: {
      pagosPendientes: pendientesSnap.size,
      pagosPagadosMuestra: pagadosHoySnap.size,
      bloqueosActivosMuestra: bloqueadosSnap.size,
      comisionPorVencerMuestra: comisionPendienteSnap.size,
    },
    serverTimeMs: Date.now(),
  };

  logAdminAudit({
    action: "desktop_admin_session_info",
    actorUid: uid,
    resourceType: "session",
    resourceId: uid,
    metadata: {
      resumen: payload.resumen,
    },
  });

  return payload;
});

/** Limpia viajeActivoId solo si sigue apuntando a este viaje. */
async function clearViajeActivoSiCoincide(uid: string, viajeId: string): Promise<void> {
  const u = uid.trim();
  const vid = viajeId.trim();
  if (!u || !vid) return;
  const ref = db().collection("usuarios").doc(u);
  await db().runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return;
    const cur = String((snap.data() as AnyMap | undefined)?.viajeActivoId ?? "").trim();
    if (cur && cur !== vid) return;
    tx.set(
      ref,
      {
        viajeActivoId: "",
        updatedAt: FieldValue.serverTimestamp(),
        actualizadoEn: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  });
}

async function liberarChoferTurismoSiAplica(uidTx: string, viajeId: string): Promise<void> {
  const u = uidTx.trim();
  if (!u) return;
  const choferRef = db().collection("choferes_turismo").doc(u);
  const snap = await choferRef.get();
  if (!snap.exists) return;
  const viajeActual = String((snap.data() as AnyMap | undefined)?.viajeActualId ?? "").trim();
  if (viajeActual && viajeActual !== viajeId) return;
  await choferRef.set(
    {
      disponible: true,
      viajeActualId: "",
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
}

/**
 * Cliente cancela antes de abordar → mensaje al chofer + limpia viaje en curso en ambos.
 * Lee uidTaxista del snapshot ANTERIOR (el update del cliente lo vacía).
 */
export const onViajeCanceladoPorCliente = onDocumentWritten("viajes/{viajeId}", async (event) => {
  const viajeId = String(event.params?.viajeId ?? "").trim();
  if (!viajeId) return;

  const before = (event.data?.before?.data() ?? undefined) as AnyMap | undefined;
  const after = (event.data?.after?.data() ?? undefined) as AnyMap | undefined;

  // Pedido borrado en los primeros 60s (sin conductor): solo limpia cliente si hace falta.
  if (!after) {
    const uidTxDel = String(before?.uidTaxista ?? before?.taxistaId ?? "").trim();
    const uidCliDel = String(
      before?.uidCliente ?? before?.clienteId ?? before?.uid ?? "",
    ).trim();
    if (uidCliDel) {
      try {
        await clearViajeActivoSiCoincide(uidCliDel, viajeId);
      } catch (e) {
        logger.warn("[onViajeCanceladoPorCliente] clear cliente delete", e);
      }
    }
    if (uidTxDel) {
      try {
        await clearViajeActivoSiCoincide(uidTxDel, viajeId);
        await enviarPushComisionTaxista(
          uidTxDel,
          "Viaje cancelado",
          "El cliente canceló el viaje.",
          "viaje_cancelado_cliente",
          { viajeId },
        );
      } catch (e) {
        logger.warn("[onViajeCanceladoPorCliente] notify delete", e);
      }
    }
    return;
  }

  const estAfter = normalizeEstadoViajeDoc(after.estado);
  const estBefore = normalizeEstadoViajeDoc(before?.estado);
  if (estAfter !== "cancelado") return;
  if (estBefore === "cancelado") return;

  const canceladoPor = String(after.canceladoPor ?? "").trim().toLowerCase();
  const porCliente = canceladoPor === "cliente";
  const porTaxista =
    canceladoPor === "taxista" || canceladoPor === "taxista_forzado";
  if (!porCliente && !porTaxista) return;

  // Evita doble push si el trigger reintenta.
  if (porCliente && after.cancelacionClienteNotificada === true) return;
  if (porTaxista && after.cancelacionTaxistaNotificada === true) return;

  const uidCliente = String(
    after.uidCliente ?? after.clienteId ?? before?.uidCliente ?? before?.clienteId ?? "",
  ).trim();
  const uidTx = String(
    before?.uidTaxista ??
      before?.taxistaId ??
      after.uidTaxista ??
      after.taxistaId ??
      "",
  ).trim();
  const esTurismo = String(after.tipoServicio ?? before?.tipoServicio ?? "").trim() === "turismo";

  try {
    if (uidCliente) await clearViajeActivoSiCoincide(uidCliente, viajeId);
  } catch (e) {
    logger.warn("[onViajeCanceladoPorCliente] clear cliente", e);
  }

  if (uidTx) {
    try {
      await clearViajeActivoSiCoincide(uidTx, viajeId);
    } catch (e) {
      logger.warn("[onViajeCanceladoPorCliente] clear taxista", e);
    }
    if (esTurismo) {
      try {
        await liberarChoferTurismoSiAplica(uidTx, viajeId);
      } catch (e) {
        logger.warn("[onViajeCanceladoPorCliente] liberar turismo", e);
      }
    }
  }

  if (porCliente && uidTx) {
    try {
      await enviarPushComisionTaxista(
        uidTx,
        "Viaje cancelado",
        "El cliente canceló el viaje antes de abordar.",
        "viaje_cancelado_cliente",
        { viajeId },
      );
    } catch (e) {
      logger.warn("[onViajeCanceladoPorCliente] FCM taxista", e);
    }
  }

  if (porTaxista && uidCliente) {
    try {
      await enviarPushComisionTaxista(
        uidCliente,
        "Viaje cancelado",
        "El conductor canceló el viaje.",
        "viaje_cancelado_taxista",
        { viajeId },
      );
    } catch (e) {
      logger.warn("[onViajeCanceladoPorCliente] FCM cliente", e);
    }
  }

  try {
    const mark: Record<string, unknown> = {
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (porCliente) {
      mark.cancelacionClienteNotificada = true;
      mark.cancelacionClienteNotificadaEn = FieldValue.serverTimestamp();
    }
    if (porTaxista) {
      mark.cancelacionTaxistaNotificada = true;
      mark.cancelacionTaxistaNotificadaEn = FieldValue.serverTimestamp();
    }
    await event.data?.after?.ref.set(mark, { merge: true });
  } catch (e) {
    logger.warn("[onViajeCanceladoPorCliente] mark notified", e);
  }
});

/** Alias HTTPS: misma implementación que `finalizarViajeSeguro` (callable `completarViajePorTaxista` en cliente). */
export const completarViajePorTaxista = finalizarViajeSeguro;

/**
 * Taxista: registra que el pasajero no pudo pagar (sin efectivo ni tarjeta).
 * No bloquea al conductor; marca deuda al cliente en RAI.
 */
export const registrarImpagoPasajeroViaje = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const viajeId =
    typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");

  const role = await getRole(uidActor);
  if (role !== "taxista" && role !== "admin") {
    throw new HttpsError("permission-denied", "Solo el conductor asignado");
  }

  const viajeRef = db().collection("viajes").doc(viajeId);
  const motivoRaw = String(request.data?.motivo ?? "").trim();

  let uidTaxistaSync = "";
  let syncBloqueoPrepago = false;

  await db().runTransaction(async (tx) => {
    const vSnap = await tx.get(viajeRef);
    if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no encontrado");
    const d = (vSnap.data() ?? {}) as AnyMap;

    const uidTaxista = String(d.uidTaxista ?? d.taxistaId ?? "").trim();
    const uidCliente = String(d.uidCliente ?? d.clienteId ?? "").trim();
    if (!uidTaxista || !uidCliente) {
      throw new HttpsError("failed-precondition", "Viaje sin participantes");
    }
    if (role === "taxista" && uidTaxista !== uidActor) {
      throw new HttpsError("permission-denied", "No autorizado para este viaje");
    }

    const estado = normalizeEstadoViajeDoc(d.estado);
    const completado = d.completado === true || estado === "completado";
    if (estado === "cancelado") {
      throw new HttpsError("failed-precondition", "El viaje está cancelado");
    }
    if (!completado && estado !== "a_bordo" && estado !== "en_curso") {
      throw new HttpsError(
        "failed-precondition",
        "Solo podés registrar impago con el cliente a bordo, en ruta o al finalizar.",
      );
    }

    const metodo = String(d.metodoPago ?? "").toLowerCase().trim();
    const esEfectivo = metodo.includes("efectivo");
    const esTarjeta =
      !esEfectivo &&
      !metodo.includes("transfer") &&
      (metodo.includes("tarjeta") || metodo.includes("card"));
    const ep = String(d.estadoPago ?? "").trim().toLowerCase();
    const payStatus = String(((d.payment ?? {}) as AnyMap).status ?? "")
      .trim()
      .toLowerCase();
    const tarjetaPagada = ep === "verificado" || payStatus === "captured";
    const cobroEstado = String(d.cobroClienteEstado ?? "").trim().toLowerCase();

    if (d.incidenciaPago === true || cobroEstado === "impago_registrado") {
      return;
    }
    uidTaxistaSync = uidTaxista;
    if (esTarjeta && tarjetaPagada) {
      throw new HttpsError("failed-precondition", "La tarjeta ya fue cobrada por AZUL");
    }
    if (esEfectivo && payStatus === "cash_collected" && ep === "pagado") {
      throw new HttpsError(
        "failed-precondition",
        "El viaje figura como efectivo cobrado. Si hubo un error, contactá soporte RAI.",
      );
    }

    const precioCents =
      typeof d.precio_cents === "number" && d.precio_cents > 0
        ? Math.trunc(d.precio_cents)
        : toCents(d.precioFinal ?? d.precio ?? d.total ?? 0);
    const montoRd = fromCents(precioCents);
    const esTransferencia = !esEfectivo && !esTarjeta && metodo.includes("transfer");

    let cobroComisionPrepago: Awaited<ReturnType<typeof cobrarComisionViajePrepagoEnImpagoEnTx>> | null =
      null;
    if (viajeAplicaComisionPrepago(d)) {
      const billeRef = db().collection("billeteras_taxista").doc(uidTaxista);
      const billeSnap = await tx.get(billeRef);
      const billeData = (billeSnap.exists ? billeSnap.data() : {}) as AnyMap;
      const ledgerSnap = await tx.get(comisionViajeEfectivoLedgerRef(uidTaxista, viajeId));
      cobroComisionPrepago = await cobrarComisionViajePrepagoEnImpagoEnTx(tx, {
        viajeData: d,
        uidTaxista,
        viajeId,
        billeData,
        existingMovSnap: ledgerSnap,
      });
      if (cobroComisionPrepago.appliedNow) {
        syncBloqueoPrepago = true;
      }
    }

    // Efectivo/transferencia: el taxista verifica el cobro; no bloqueamos al cliente.
    // Solo tarjeta sin cobrar AZUL bloquea nuevos pedidos (cobro RAI automático).
    const viajePatch: AnyMap = {
      incidenciaPago: true,
      incidenciaPagoEn: FieldValue.serverTimestamp(),
      incidenciaPagoPor: uidActor,
      incidenciaResuelta: false,
      cobroClienteEstado: "impago_registrado",
      cobroClienteMontoRd: montoRd,
      cobroClienteRegistradoPor: uidActor,
      cobroClienteRegistradoEn: FieldValue.serverTimestamp(),
      cobroClienteMotivo:
        motivoRaw ||
        (esTarjeta
          ? "Pasajero sin fondos en tarjeta al finalizar"
          : esTransferencia
            ? "Taxista no confirmó la transferencia del pasajero"
            : "Taxista reportó que el pasajero no entregó efectivo"),
      cobroClientePendiente: esTarjeta,
      pagoATaxistaPendiente: false,
      pagoTaxistaPendiente: false,
      updatedAt: FieldValue.serverTimestamp(),
      actualizadoEn: FieldValue.serverTimestamp(),
    };
    if (cobroComisionPrepago) {
      viajePatch.incidenciaComisionPrepagoRd = cobroComisionPrepago.comisionRd;
      viajePatch.incidenciaComisionPrepagoEstado = cobroComisionPrepago.estado;
      viajePatch.incidenciaComisionPrepagoEn = FieldValue.serverTimestamp();
      if (cobroComisionPrepago.facturaSaldoPrepagoComisionRd !== undefined) {
        viajePatch.facturaSaldoPrepagoComisionRd = cobroComisionPrepago.facturaSaldoPrepagoComisionRd;
      }
    }
    tx.update(viajeRef, viajePatch);

    if (esTarjeta) {
      const yaTeníaDeuda = d.cobroClientePendiente === true;
      const userPatch: AnyMap = {
        tieneCobroViajePendiente: true,
        updatedAt: FieldValue.serverTimestamp(),
      };
      if (!yaTeníaDeuda) {
        userPatch.deudaViajesClienteRd = FieldValue.increment(montoRd);
      }
      tx.set(db().collection("usuarios").doc(uidCliente), userPatch, { merge: true });
    }
  });

  if (syncBloqueoPrepago && uidTaxistaSync) {
    try {
      await syncTaxistaBloqueoOperativo(uidTaxistaSync);
    } catch (e) {
      logger.error("[registrarImpagoPasajeroViaje] syncTaxistaBloqueoOperativo falló", {
        viajeId,
        uidTaxista: uidTaxistaSync,
        e,
      });
    }
  }

  logger.info("[registrarImpagoPasajeroViaje] ok", { viajeId, uidActor });
  return { ok: true, viajeId };
});

/**
 * Admin: el cliente ya pagó (efectivo/transferencia/tarjeta fuera de app) o fue error del taxista.
 * Libera `tieneCobroViajePendiente` cuando la deuda queda en cero.
 */
export const adminRegularizarCobroClienteViaje = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "admin") throw new HttpsError("permission-denied", "Solo admin");

  const viajeId =
    typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  const nota = String(request.data?.nota ?? "").trim();

  const viajeRef = db().collection("viajes").doc(viajeId);
  const vSnap = await viajeRef.get();
  if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no encontrado");
  const d = (vSnap.data() ?? {}) as AnyMap;

  const uidCliente = String(d.uidCliente ?? d.clienteId ?? "").trim();
  if (!uidCliente) {
    throw new HttpsError("failed-precondition", "Viaje sin cliente");
  }

  const cobroEstado = String(d.cobroClienteEstado ?? "").trim().toLowerCase();
  const cobroPendiente = d.cobroClientePendiente === true;
  if (
    !cobroPendiente &&
    cobroEstado !== "impago_registrado" &&
    cobroEstado !== "pendiente"
  ) {
    throw new HttpsError(
      "failed-precondition",
      "Este viaje no tiene cobro pendiente al cliente",
    );
  }

  const montoRd =
    typeof d.cobroClienteMontoRd === "number" && Number.isFinite(d.cobroClienteMontoRd)
      ? Number(d.cobroClienteMontoRd)
      : fromCents(
          typeof d.precio_cents === "number" && d.precio_cents > 0
            ? Math.trunc(d.precio_cents)
            : toCents(d.precioFinal ?? d.precio ?? d.total ?? 0),
        );

  const viajePatch: AnyMap = {
    cobroClientePendiente: false,
    cobroClienteEstado: "regularizado",
    cobroClienteRegularizadoPor: uidActor,
    cobroClienteRegularizadoEn: FieldValue.serverTimestamp(),
    incidenciaResuelta: true,
    incidenciaPago: false,
    incidenciaResueltaEn: FieldValue.serverTimestamp(),
    incidenciaResueltaPor: uidActor,
    updatedAt: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
  };
  if (nota) viajePatch.cobroClienteNotaAdmin = nota;

  const userRef = db().collection("usuarios").doc(uidCliente);
  const uSnap = await userRef.get();
  const u = (uSnap.data() ?? {}) as AnyMap;
  const deudaActual =
    typeof u.deudaViajesClienteRd === "number" && Number.isFinite(u.deudaViajesClienteRd)
      ? Math.max(0, Number(u.deudaViajesClienteRd))
      : 0;
  const nuevaDeuda = Math.max(0, Number.parseFloat((deudaActual - montoRd).toFixed(2)));

  // Admin regulariza → siempre libera bloqueo de pedir viaje (incl. legacy efectivo).
  const userPatch: AnyMap = {
    deudaViajesClienteRd: nuevaDeuda,
    tieneCobroViajePendiente: false,
    updatedAt: FieldValue.serverTimestamp(),
  };

  await db().runTransaction(async (tx) => {
    tx.update(viajeRef, viajePatch);
    tx.set(userRef, userPatch, { merge: true });
  });

  logger.info("[adminRegularizarCobroClienteViaje] ok", {
    viajeId,
    uidActor,
    uidCliente,
    montoRd,
  });
  return { ok: true, viajeId, uidCliente, montoRd };
});

/** Admin cierra cola `incidenciaPago` sin regularizar cobro al cliente. */
export const adminResolverIncidenciaPagoViaje = onCall(async (request) => {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "No autenticado");
  const uidActor = request.auth.uid;
  const role = await getRole(uidActor);
  if (role !== "admin") throw new HttpsError("permission-denied", "Solo admin");

  const viajeId =
    typeof request.data?.viajeId === "string" ? request.data.viajeId.trim() : "";
  if (!viajeId) throw new HttpsError("invalid-argument", "Falta viajeId");
  const nota = String(request.data?.nota ?? "").trim();

  const viajeRef = db().collection("viajes").doc(viajeId);
  const vSnap = await viajeRef.get();
  if (!vSnap.exists) throw new HttpsError("not-found", "Viaje no encontrado");

  const patch: AnyMap = {
    incidenciaResuelta: true,
    incidenciaPago: false,
    incidenciaResueltaEn: FieldValue.serverTimestamp(),
    incidenciaResueltaPor: uidActor,
    updatedAt: FieldValue.serverTimestamp(),
    actualizadoEn: FieldValue.serverTimestamp(),
  };
  if (nota) patch.incidenciaNotaAdmin = nota;

  await viajeRef.set(patch, { merge: true });

  logger.info("[adminResolverIncidenciaPagoViaje] ok", { viajeId, uidActor });
  return { ok: true, viajeId };
});

/** Red de seguridad: corrige desalineaciones `tienePagoPendiente` / deuda pool (p. ej. CF caída). */
export const scheduledReconcileBloqueoPrepagoTaxistas = onSchedule(
  {
    schedule: "every 6 hours",
    timeZone: "America/Santo_Domingo",
  },
  async () => {
    const uids = new Set<string>();
    const [billeSnap, blockedSnap] = await Promise.all([
      db().collection("billeteras_taxista").where("comisionPendiente", ">", 0).limit(200).get(),
      db().collection("usuarios").where("tienePagoPendiente", "==", true).limit(200).get(),
    ]);
    for (const d of billeSnap.docs) uids.add(d.id);
    for (const d of blockedSnap.docs) uids.add(d.id);

    let revisados = 0;
    let corregidos = 0;
    for (const uid of uids) {
      revisados += 1;
      try {
        if (!(await taxistaBloqueoPrepagoDesalineado(uid))) continue;
        await syncTaxistaBloqueoOperativo(uid);
        corregidos += 1;
      } catch (e) {
        logger.error("[scheduledReconcileBloqueoPrepago] sync falló", { uid, e });
      }
    }
    logger.info("[scheduledReconcileBloqueoPrepago] listo", { revisados, corregidos });
  },
);
