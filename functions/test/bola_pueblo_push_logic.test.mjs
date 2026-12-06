import test from "node:test";
import assert from "node:assert/strict";
import { resolverDestinatarioPushBolaOferta } from "../lib/bola_pueblo_push_logic.js";

const pubPedido = {
  estado: "abierta",
  tipo: "pedido",
  createdByUid: "cli1",
  origen: "Santo Domingo",
  destino: "Santiago",
  ofertaMinRd: 100,
  ofertaMaxRd: 500,
};

const pubOferta = {
  estado: "abierta",
  tipo: "oferta",
  createdByUid: "txPub",
  origen: "A",
  destino: "B",
};

test("pedido: oferta de taxista notifica al cliente publicador", () => {
  const r = resolverDestinatarioPushBolaOferta(pubPedido, {
    estado: "pendiente",
    fromUid: "tx2",
    fromRol: "taxista",
    montoRd: 250,
  });
  assert.equal(r?.uid, "cli1");
  assert.equal(r?.type, "bola_oferta_nueva");
});

test("voy para: oferta de cliente notifica al conductor publicador", () => {
  const r = resolverDestinatarioPushBolaOferta(pubOferta, {
    estado: "pendiente",
    fromUid: "cli9",
    fromRol: "cliente",
    montoRd: 300,
  });
  assert.equal(r?.uid, "txPub");
  assert.equal(r?.type, "bola_oferta_nueva");
});

test("contraoferta conductor notifica al cliente destino", () => {
  const r = resolverDestinatarioPushBolaOferta(pubOferta, {
    estado: "pendiente",
    fromUid: "txPub",
    fromRol: "taxista",
    esContraofertaConductor: true,
    contraOfertaParaUid: "cli5",
    montoRd: 280,
  });
  assert.equal(r?.uid, "cli5");
  assert.equal(r?.type, "bola_contraoferta_conductor");
});

test("contraoferta cliente notifica al taxista destino", () => {
  const r = resolverDestinatarioPushBolaOferta(pubPedido, {
    estado: "pendiente",
    fromUid: "cli1",
    fromRol: "cliente",
    esContraofertaCliente: true,
    contraOfertaParaUid: "tx7",
    montoRd: 220,
  });
  assert.equal(r?.uid, "tx7");
  assert.equal(r?.type, "bola_contraoferta_cliente");
});

test("no notifica al mismo fromUid", () => {
  const r = resolverDestinatarioPushBolaOferta(pubPedido, {
    estado: "pendiente",
    fromUid: "cli1",
    fromRol: "taxista",
    montoRd: 200,
  });
  assert.equal(r, null);
});