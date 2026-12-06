/**
 * Sondéo pool motores: taxistas motor + viajes motor pendientes en pool.
 * node functions/scripts/tmp-sondeo-pool-motor.mjs [--project flygo-rd]
 */
import { initializeApp, applicationDefault } from "firebase-admin/app";
import { getFirestore, Timestamp } from "firebase-admin/firestore";

const args = process.argv.slice(2);
const projectIdx = args.indexOf("--project");
const projectId =
  (projectIdx >= 0 ? args[projectIdx + 1] : null) ||
  process.env.GOOGLE_CLOUD_PROJECT ||
  "flygo-rd";

initializeApp({ credential: applicationDefault(), projectId });
const db = getFirestore();

const now = new Date();

function tipoServicioUsuario(d) {
  let raw = (d?.tipoServicio ?? "").toString().trim().toLowerCase();
  if (!raw && d?.vehiculo && typeof d.vehiculo === "object") {
    raw = (d.vehiculo.tipoServicio ?? "").toString().trim().toLowerCase();
  }
  return raw || "vehiculo";
}

async function main() {
  console.log(`\n=== SONDEO POOL MOTOR (${projectId}) ${now.toISOString()} ===\n`);

  const motoresSnap = await db
    .collection("usuarios")
    .where("rol", "==", "taxista")
    .where("tipoServicio", "==", "motor")
    .limit(20)
    .get();

  console.log(`Taxistas motor (tipoServicio=motor): ${motoresSnap.size}`);
  for (const doc of motoresSnap.docs) {
    const d = doc.data();
    const disp = d.disponible === true;
    const viajeAct = (d.viajeActivoId ?? "").toString();
    const prepago = d.prepagoSaldo ?? d.saldoPrepago ?? d.prepago ?? "?";
    console.log(
      `  • ${doc.id} | ${(d.nombre ?? d.displayName ?? "?").toString().slice(0, 30)} | disp=${disp} | viajeActivo=${viajeAct || "-"} | prepago=${prepago}`,
    );
  }

  const pendientesSnap = await db
    .collection("viajes")
    .where("tipoServicio", "==", "motor")
    .where("estado", "in", ["pendiente", "pendiente_pago", "buscando"])
    .limit(30)
    .get();

  const poolMotor = [];
  for (const doc of pendientesSnap.docs) {
    const d = doc.data();
    const uidTx = (d.uidTaxista ?? d.taxistaId ?? "").toString().trim();
    if (uidTx) continue;
    const canal = (d.canalAsignacion ?? "pool").toString();
    const pub = d.publishAt?.toDate?.() ?? null;
    const acc = d.acceptAfter?.toDate?.() ?? null;
    const fh = d.fechaHora?.toDate?.() ?? null;
    const ventanaOk =
      (!acc || now >= acc) && (!pub || now >= pub);
    poolMotor.push({
      id: doc.id,
      estado: d.estado,
      canal,
      esAhora: d.esAhora,
      programado: d.programado,
      ventanaOk,
      pub: pub?.toISOString?.() ?? null,
      acc: acc?.toISOString?.() ?? null,
      fh: fh?.toISOString?.() ?? null,
      cliente: (d.uidCliente ?? d.clienteId ?? "").toString().slice(0, 12),
    });
  }

  console.log(`\nViajes motor sin taxista (pendiente*): ${poolMotor.length}`);
  for (const v of poolMotor.slice(0, 15)) {
    console.log(
      `  • ${v.id} | ${v.estado} | ahora=${v.esAhora} | ventana=${v.ventanaOk} | canal=${v.canal} | cliente=${v.cliente}`,
    );
  }

  const taxistaLogs = "yoX43bWU1WQ8Q4Yd0px9HCXFBx03";
  const clienteLogs = "QjK6xYtoybXTtNsFDgF8M5JPO843";
  for (const uid of [taxistaLogs, clienteLogs]) {
    const u = await db.collection("usuarios").doc(uid).get();
    if (!u.exists) {
      console.log(`\nUsuario ${uid}: NO EXISTE`);
      continue;
    }
    const d = u.data();
    console.log(
      `\nUsuario sesión ${uid}:`,
      `\n  rol=${d.rol} tipoServicio=${tipoServicioUsuario(d)} disponible=${d.disponible}`,
      `\n  viajeActivoId=${d.viajeActivoId ?? "-"} docs=${d.docsEstado ?? "?"}`,
    );
  }

  const viajeCliente = "H0FbV1Bi8G0ckq0Fftyy";
  const vSnap = await db.collection("viajes").doc(viajeCliente).get();
  if (vSnap.exists) {
    const d = vSnap.data();
    console.log(
      `\nViaje reciente cliente ${viajeCliente}:`,
      `\n  tipoServicio=${d.tipoServicio} estado=${d.estado} taxista=${d.uidTaxista ?? d.taxistaId ?? "-"}`,
      `\n  esAhora=${d.esAhora} activo=${d.activo}`,
    );
  }

  console.log("\n=== FIN SONDEO ===\n");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
