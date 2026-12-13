# Corporativo compartido — contrato (cerebro Fase 1)

Transporte recurrente: plantilla fija, varios pasajeros, conductor RAI, viaje diario en `viajes` (multiparada corporativa). Distinto del tab pool «COMPARTIDOS» (Bola).

## Modos (`ModoCorporativoCompartido`)

| Modo | Significado chofer |
|------|-------------------|
| `homeLibre` | Pool / shell normal; sin ruta corp. que requiera pantalla propia ahora. |
| `rutaCorporativaEnCurso` | Abrir o mantener ruta (informativa o viaje real según `corporativoModoInformativo`). |
| `esperaAsignacionCorp` | Plantilla/ruta de hoy publicada o no, pero ventana aún no abierta o sin viaje del día. |
| `terminalCorp` | Ruta de hoy completada/cerrada para el chofer. |
| `bloqueado` | Superseded, empresa retirada, no asignado, servicio off. |

Entrada única policy: `CorporativoCompartidoPolicy.resolver`.

## Contexto (`CorporativoCompartidoContext`)

Campos pensados para mapear desde `CorporativoTaxistaService` + `usuarios` + `chofer_operacion` **sin** acoplar Firestore a la policy:

- `viajeCorporativoPreferido` → snapshot del viaje candidato (flags alineados a gates actuales).
- `espera` → plantilla activa, publicación hoy, `listoSegunOperacion`.
- `poolNoCorporativoBloqueante` → viaje activo no corporativo (encolar en `siguienteViajeId`).
- `viajeActivoId` / `siguienteViajeId`.

## Coordinator (`CorporativoCompartidoCoordinator.planificar`)

Devuelve `CorporativoCompartidoPlan` con `AccionNavegacionCorporativoCompartido`:

- `abrirRutaCorporativa` → sustituirá `NavigationService.abrirViajeCorporativoTaxista`.
- `encolarRutaCorporativa` → sustituirá `encolarViajeCorporativoInformativo`.
- `irMisRutasCorporativas` → tras cierre / terminal.
- `permanecerEnPool` / `mostrarMensajeBloqueo`.

**Fase 1:** solo plan; **Fase 2+:** watcher, `NavigationService` y pantallas delegan aquí.

## Fuentes Firestore (referencia Fase 0)

`empresas_corporativas`, `plantillas_ruta`, `chofer_operacion`, `viajes` (corp.), `choferes_corporativos`, `usuarios.siguienteViajeId`.

## Tests

`test/corporativo_compartido_policy_test.dart` — matriz de modos con contexto sintético.

## Zona congelada

`.cursor/rules/corporativo-compartido-produccion-congelado.mdc`