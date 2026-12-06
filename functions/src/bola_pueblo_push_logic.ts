import type { AnyMap } from "./bola_pueblo_acuerdo_logic.js";

export type BolaPushDestino = {
  uid: string;
  type: string;
  title: string;
  body: string;
};

function str(v: unknown): string {
  return String(v ?? "").trim();
}

function esRolTaxista(r: string): boolean {
  const x = r.toLowerCase();
  return x === "taxista" || x === "driver";
}

function resumenRuta(pub: AnyMap): string {
  const o = str(pub.origen).slice(0, 36);
  const d = str(pub.destino).slice(0, 36);
  if (o && d) return `${o} → ${d}`;
  return o || d || "tu publicación Bola";
}

function montoEtiqueta(ofData: AnyMap): string {
  const monto = Number(ofData.montoRd ?? 0);
  if (!(monto > 0) || !Number.isFinite(monto)) return "";
  return `RD$${monto.toFixed(0)}`;
}

/** Lógica pura: quién recibe push por una oferta/contraoferta nueva. */
export function resolverDestinatarioPushBolaOferta(
  pub: AnyMap,
  ofData: AnyMap,
): BolaPushDestino | null {
  if (str(ofData.estado) !== "pendiente") return null;
  if (str(pub.estado) !== "abierta") return null;

  const fromUid = str(ofData.fromUid);
  const fromRol = str(ofData.fromRol).toLowerCase();
  const tipoPub = str(pub.tipo).toLowerCase();
  const createdByUid = str(pub.createdByUid);
  const esContraC = ofData.esContraofertaCliente === true;
  const esContraT = ofData.esContraofertaConductor === true;
  const monto = montoEtiqueta(ofData);
  const ruta = resumenRuta(pub);

  if (esContraT) {
    const uid = str(ofData.contraOfertaParaUid);
    if (!uid || uid === fromUid) return null;
    return {
      uid,
      type: "bola_contraoferta_conductor",
      title: "Contraoferta Bola Ahorro",
      body: monto
        ? `El conductor propone ${monto} (${ruta}).`
        : `Tenés una contraoferta del conductor (${ruta}).`,
    };
  }

  if (esContraC) {
    const uid = str(ofData.contraOfertaParaUid);
    if (!uid || uid === fromUid) return null;
    return {
      uid,
      type: "bola_contraoferta_cliente",
      title: "Contraoferta Bola Ahorro",
      body: monto
        ? `El pasajero propone ${monto} (${ruta}).`
        : `Tenés una contraoferta del pasajero (${ruta}).`,
    };
  }

  if (tipoPub === "oferta") {
    const uid = createdByUid;
    if (!uid || uid === fromUid) return null;
    if (esRolTaxista(fromRol)) return null;
    return {
      uid,
      type: "bola_oferta_nueva",
      title: "Nueva propuesta Bola Ahorro",
      body: monto
        ? `Oferta ${monto} en tu ruta ${ruta}.`
        : `Nueva propuesta en tu ruta ${ruta}.`,
    };
  }

  if (tipoPub === "pedido") {
    const uid = createdByUid;
    if (!uid || uid === fromUid) return null;
    if (!esRolTaxista(fromRol)) return null;
    return {
      uid,
      type: "bola_oferta_nueva",
      title: "Nueva oferta Bola Ahorro",
      body: monto
        ? `Un conductor ofrece ${monto} por tu pedido (${ruta}).`
        : `Nueva oferta en tu pedido (${ruta}).`,
    };
  }

  return null;
}