import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { logger } from "firebase-functions";
import { onDocumentCreated } from "firebase-functions/v2/firestore";

import {
  montoDentroDeRangoBola,
  type AnyMap,
} from "./bola_pueblo_acuerdo_logic.js";
import { resolverDestinatarioPushBolaOferta } from "./bola_pueblo_push_logic.js";

const db = () => getFirestore();
const messaging = () => getMessaging();

const ANDROID_CHANNEL = "rai_driver_notifications";

async function tokensForUser(uid: string): Promise<string[]> {
  const tokSnap = await db().collection("push_tokens").doc(uid).get();
  const raw = tokSnap.data()?.tokens;
  const fromArr = Array.isArray(raw)
    ? raw.filter((t): t is string => typeof t === "string" && t.length > 12)
    : [];
  if (fromArr.length > 0) return [...new Set(fromArr)];
  const uSnap = await db().collection("usuarios").doc(uid).get();
  const single = String(uSnap.data()?.pushToken ?? "").trim();
  return single.length > 12 ? [single] : [];
}

async function sendBolaPush(
  uid: string,
  title: string,
  body: string,
  data: Record<string, string>,
): Promise<void> {
  const tokens = await tokensForUser(uid);
  if (tokens.length === 0) {
    logger.info("[BOLA_PUSH] sin tokens", { uid, type: data.type });
    return;
  }
  const res = await messaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    data: {
      ...data,
      click_action: "FLUTTER_NOTIFICATION_CLICK",
    },
    android: {
      notification: { channelId: ANDROID_CHANNEL, sound: "default" },
    },
    apns: {
      payload: { aps: { sound: "default", badge: 1 } },
    },
  });
  logger.info("[BOLA_PUSH] enviado", {
    uid,
    type: data.type,
    ok: res.successCount,
    fail: res.failureCount,
  });
}

/**
 * FCM al crear oferta/contraoferta (tras validación de monto en doc válido).
 */
export const onBolaOfertaCreatedPush = onDocumentCreated(
  {
    document: "bolas_pueblo/{bolaId}/ofertas/{ofertaId}",
    region: "us-central1",
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const bolaId = String(event.params.bolaId ?? "").trim();
    const ofertaId = snap.id;
    const ofData = snap.data() as AnyMap;

    const pubSnap = await db().collection("bolas_pueblo").doc(bolaId).get();
    if (!pubSnap.exists) return;
    const pub = pubSnap.data() as AnyMap;

    const montoRd = Number(ofData.montoRd ?? 0);
    const minRd = Number(pub.ofertaMinRd ?? 0);
    const maxRd = Number(pub.ofertaMaxRd ?? 0);
    if (!montoDentroDeRangoBola(montoRd, minRd, maxRd)) return;

    const destino = resolverDestinatarioPushBolaOferta(pub, ofData);
    if (!destino) return;

    const montoStr =
      montoRd > 0 && Number.isFinite(montoRd) ? montoRd.toFixed(2) : "";

    try {
      await sendBolaPush(destino.uid, destino.title, destino.body, {
        type: destino.type,
        bolaId,
        ofertaId,
        montoRd: montoStr,
      });
    } catch (e) {
      logger.warn("[BOLA_PUSH] error", { bolaId, ofertaId, e });
    }
  },
);