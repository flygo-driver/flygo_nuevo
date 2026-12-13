# Multiparada pool — contrato de navegación y cierre (RAI)

**Estado:** Zona congelada producción. Regla Cursor: `.cursor/rules/multiparada-produccion-congelado.mdc`

Documento para humanos y para el agente: qué no romper al trabajar en otras features (Bola, cola, turismo, shell, etc.).

## Desbloqueo (obligatorio para editar)

- `Desbloqueo autorizado`
- `desbloqueo multiparada`
- Cambio **concreto** pedido por el usuario en esta feature

Sin una de esas frases → **solo lectura** de los archivos del contrato.

## Flujo de producto

1. Cliente arma ruta en `programar_viaje_multi.dart` → Firestore: `waypoints`, `extras.rutaPuntos`, `segmentos`, `multiparadaLegsTotal`.
2. Taxista en curso: recogida (origen) + tarjetas por leg → Waze/Maps → ✓ confirma (`marcarMultiparadaNavAbiertaSeguro`, `registrarLegMultiparadaSeguro`).
3. Último leg (destino final) → finalizar viaje → factura / comisión / prepago (cliente existente; **no** duplicar lógica fiscal en pantallas).

## Capas (orden de dependencia)

```
programar_viaje_multi (plan al crear)
        ↓
MultiparadaRutaHelper (normalización coords / rutaPuntos)
        ↓
ViajeNavegacionResolver (legs + origen + destino para UI y mapas)
        ↓
viaje_en_curso_cliente / viaje_en_curso_taxista (solo wiring UI)
        ↓
NavegacionExternaLauncher (URLs externas)
```

## Errores que ya se corrigieron (no reintroducir)

- Taxista resolviendo paradas solo con `v.waypoints` ignorando `rutaPuntos` cuando hay coords basura en waypoints.
- `multiparadaLegsTotal` del servidor **mayor** que legs en pantalla → conductor “nunca termina” la ruta.
- Mapa / fit bounds sin destino final cuando `latDestino == 0` pero `rutaPuntos` tiene `rol: destino`.
- Google Maps con más de 9 paradas sin recortar la lista correcta en `abrirGoogleMapsRutaConParadas`.

## Archivos que suelen romperse en refactors colaterales

| Archivo | Riesgo |
|---------|--------|
| `lib/utils/viaje_navegacion_resolver.dart` | Alto — cualquier cambio afecta cliente y taxista |
| `lib/pantallas/taxista/viaje_en_curso_taxista.dart` | Medio — `_destinosOrdenadosMultiparada`, factura auto, markers |
| `lib/pantallas/cliente/viaje_en_curso_cliente.dart` | Medio — tarjetas cliente, fit mapa |
| `lib/servicios/viajes_repo.dart` | Medio — creación multiparada, registrar leg |
| `functions/src/multiparada.ts` | Alto — índices de leg y `multiparadaCompleta` |

## Tests de regresión obligatorios (local / pre-Play)

| Comando | Qué protege |
|---------|-------------|
| `flutter test test/multiparada_ruta_helper_test.dart` | Fusion rutaPuntos/waypoints, legs, total UI |
| `flutter test test/multiparada_contrato_invariants_test.dart` | **Cerebro** — resolver == helper; totalLegsUi no inflado |
| `flutter test test/navegacion_viaje_test.dart` | Creación viaje → shell (opcional si no tocó navegación global) |

## Relación con otras zonas congeladas

- **Viaje en curso** (diseño PIN, sheet, hero): reglas `viaje-en-curso-produccion-congelado.mdc` — edits multiparada deben ser **mínimos** (solo bloques multiparada / navegación externa).
- **Fiscal / comisión / billetera**: `zona-congelada-fiscal-finanzas.mdc` — multiparada solo **abre** el flujo post-viaje; no mover cálculos de comisión en Dart/CF fiscal sin desbloqueo.

## Checklist release (solo cuando el usuario lo pida)

1. Probar en dispositivo: multi ≥3 legs, Waze tarjeta a tarjeta, ✓ todas, factura al final.
2. Tests: `multiparada_ruta_helper_test.dart` + `multiparada_contrato_invariants_test.dart` en verde.
3. Commit (código + cerebro).
4. **AAB / Play:** únicamente tras OK del usuario en prueba real — **no** adelantar AAB desde el agente.

---

*Última actualización: contrato alineado con `ViajeNavegacionResolver` como única resolución de legs en taxista y cliente.*