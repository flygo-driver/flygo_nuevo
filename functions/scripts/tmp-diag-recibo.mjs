import { initializeApp, applicationDefault } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";

initializeApp({ credential: applicationDefault(), projectId: "flygo-rd" });
const db = getFirestore();

const snap = await db
  .collection("viajes")
  .orderBy("createdAt", "desc")
  .limit(12)
  .get();

for (const doc of snap.docs) {
  const d = doc.data();
  console.log(
    JSON.stringify({
      id: doc.id,
      estado: d.estado,
      completado: d.completado,
      tipoServicio: d.tipoServicio,
      uidCliente: d.uidCliente ?? null,
      clienteId: d.clienteId ?? null,
      uid: d.uid ?? null,
      uidTaxista: d.uidTaxista ?? null,
      metodoPago: d.metodoPago,
      metodoPagoNormalizado: d.metodoPagoNormalizado ?? null,
      calificado: d.calificado ?? null,
      vistaEn: d.clienteFacturaEfectivoVistaEn ? "si" : "no",
    }),
  );
}
process.exit(0);
