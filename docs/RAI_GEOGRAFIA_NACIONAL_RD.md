# RAI — Geografía nacional (República Dominicana)

Capa de **diagnóstico** (Fase 3B+). No altera cotizaciones.

## Qué hace mejor que una app genérica global

| Capacidad | RAI | App global típica |
|-----------|-----|-------------------|
| Tramos nacionales 5 bandas + umbral 50 km | Motor `TarifaModeloNacionalRd` | Tarifa plana o ciudad aislada |
| Aeropuertos SDQ/JBQ (pisos y radio calibrados) | `ZonasPremiumRd` | Recargo opaco |
| Barrios difíciles solo con mal tiempo | `ZonasDificilesRd` | Sin distinción |
| Clasificación admin sin inventar por GPS | `TarifaTrayectoClasificador` + catálogo 32 provincias | “Ciudad” sin municipio/sector |
| Metro SD (DN + provincia Santo Domingo) | Flag `granAreaMetropolitana` en desglose | Tratado como “otra ciudad” |

## Piezas

- `lib/modelo/geo_admin_rd.dart` — 32 provincias + bbox territorial RD.
- `lib/servicios/geo_admin_rd_normalizador.dart` — alias Google → provincia oficial.
- `lib/servicios/tarifa_trayecto_geo_parser.dart` — Places / Placemark.
- `lib/servicios/tarifa_trayecto_clasificador.dart` — tipo de trayecto + `interurbanoLargo`.
- `lib/servicios/tarifa_trayecto_geo_orquestador.dart` — cotización (coords + opcional admin).
- Cada cotización con coords incluye `desglose.trayectoGeo` (solo lectura).

## Próximo paso (3c, con autorización)

Inyectar `origenEstructurado` / `destinoEstructurado` desde Place Details cuando el cliente confirma viaje, sin tocar el total hasta que producto apruebe multiplicadores geo.