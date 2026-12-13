# Viajes en cola — contrato (cerebro v2)

## Objetivo

Mientras el taxista lleva un viaje **en curso** (cliente a bordo), mostrar viajes pendientes **cerca del destino actual** y permitir **reservar uno como siguiente** sin salir del viaje activo. Al finalizar, la cola existente promueve ese viaje a activo (`promoverColaTrasFinalizarTaxista` + navegación).

## Modos (`ModoViajeEnCola`)

| Modo | Cuándo |
|------|--------|
| `sinViajeActivo` | Sin contexto válido (no hay viaje, cliente no en ruta, destino inválido). |
| `viajeActivoSinCercanos` | En ruta, radio 5 km sin candidatos. |
| `viajeActivoConCercanos` | En ruta, hay ≥1 candidato en radio. |
| `viajeActivoConSiguienteEncolado` | En ruta y `siguienteViajeId` (usuario) no vacío — prioriza sobre “solo cercanos”. |

Entrada única: `ViajesEnColaPolicy.resolver` en `lib/servicios/viajes_en_cola_policy.dart`.

Parámetros clave:

- `viajeActivo` → `ViajeEnColaActivoContext` (`clienteEnRuta`, `destinoLat/Lng`).
- `listaViajesDisponibles` → `ViajeCandidatoCola` con `distanciaKmDesdeDestino` precalculada.
- `siguienteViajeIdEncolado` → `ViajesCercanosTaxistaController.encoladoId` (`siguienteViajeId` / fallback `viajeEncoladoId` en usuario).

## Capas UI

```
Firestore viajes pendientes
        ↓
ViajesCercanosTaxistaLayer  — query, filtros pool, distancias
        ↓
ViajesEnColaPolicy.resolver  — modos + lista ordenada
        ↓
ViajesCercanosTaxistaController  — notifyListeners
        ↓
ViajesEnColaTaxistaBanner  — banner + bottom sheet (+ Encolar Fase B)
        ↓
ViajesRepo.reservarComoSiguiente  — CF `reservarSiguienteViaje`
```

Flag producción: `ViajesEnColaConfig.kViajesEnColaFaseASoloLectura` (`false` = Fase B).

## Encolado (existente, no duplicar)

- **Reservar:** `ViajesRepo.reservarComoSiguiente(viajeId, uidTaxista)`.
- **Estado usuario:** `usuarios.siguienteViajeId` (y legacy `viajeEncoladoId` solo lectura de compat).
- **Tras finalizar:** `TaxistaColaPostCompletar` → `promoverColaTrasFinalizarTaxista` → `clearAndGoViajeEnCursoTaxista` si hubo promoción.

## Distancia en UI

Cada candidato muestra distancia **desde el destino del viaje activo** (`distanciaKmDesdeDestino` → `FormatoDistanciaCercania.pickupCercaDeDestinoActual`).

## Tests

- `test/viajes_en_cola_policy_test.dart` — matriz de modos y radio.
- `test/viajes_en_cola_encolamiento_test.dart` — flujo activo → encolar → finalizar (policy).

## Zona congelada

`.cursor/rules/viajes-en-cola-produccion-congelado.mdc`