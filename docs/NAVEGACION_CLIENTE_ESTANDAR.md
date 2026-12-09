# Navegación cliente estándar (mapa + sheet)

Referencia para QA en dispositivo y para extender el kit sin romper viaje en curso.

**Sign-off producción (refactor `cf065ad`):** auditoría forense, matriz fiscal intacta y checklist Motorola → [`AUDITORIA_NAVEGACION_PRODUCCION.md`](AUDITORIA_NAVEGACION_PRODUCCION.md).

## Piezas del kit (`lib/widgets/cliente/`)

| Widget | Rol |
|--------|-----|
| `ClienteSheetMapPointerGate` | `IgnorePointer` en mapa al arrastrar sheet |
| `ClienteSheetScrollPointerListener` | Conecta scroll del sheet al gate |
| `ClienteViajeSheetHandle` | Barrita gris + hint |
| `ClienteViajeCtaPrimary` | Botón azul principal (52px, radio 14) |
| `ClienteMapDraggableSheetScaffold` | Stack mapa + `DraggableScrollableSheet` |
| `ClienteEvidenciaPresenter` | Modal evidencia + fallback fullscreen |

Política numérica: `ClienteViajeSheetPolicy` (snaps, `ClampingScrollPhysics`).

## Flujos que deben alinearse

- Viaje en curso (taxi, motor, programado en pool) → `ViajeEnCursoCliente`
- Turismo espera chofer → `EsperaAsignacionTurismo`
- Multiparada reserva → `ProgramarViajeMulti`
- Programar taxi/motor/turismo → `ProgramarViaje` (sheet)
- Programado seguimiento → `ViajeProgramadoConfirmacion` (CTA azul)

## Evidencia de seguridad

1. **Viaje en curso (producción):** `EvidenciaSeguridadPinButton` → `ClienteEvidenciaPresenter.abrirModalConFallback` (bottom sheet ~85 %; el PIN sigue visible detrás).
2. **Fallback automático:** si `CameraController` no inicializa en modal (p. ej. Moto g06 con viaje activo), `EvidenciaSeguridadGrabarPanel` llama a fullscreen `EvidenciaSeguridadGrabarScreen` una sola vez (idempotente).
3. **Sin fallback en permiso:** cámara denegada → mensaje en modal / ir a Ajustes; no saltar a pantalla completa.
4. Pantalla completa directa solo vía fallback o `ClienteEvidenciaPresenter.abrirPantallaCompleta` (soporte).
5. No quitar `ClienteEvidenciaSeguridadHost` ni pausa sync PIN.

## Checklist manual (celular)

| # | Prueba | OK |
|---|--------|----|
| 1 | Taxi ahora: sheet sube/baja, mapa no “roba” toque al arrastrar | ☐ |
| 2 | Abordo + PIN: evidencia abre **modal** (mapa/PIN visibles arriba) | ☐ |
| 2b | Moto g06 (o init fallido): modal breve → **solo** fullscreen automático → grabar OK | ☐ |
| 2c | Denegar cámara: queda en modal con aviso, **sin** fullscreen | ☐ |
| 3 | Evidencia: grabar y subir sin regresión vs build anterior | ☐ |
| 4 | Motor programar: mismo handle/scroll en sheet | ☐ |
| 5 | Multi paradas: mapa bloqueado al arrastrar tarjeta | ☐ |
| 6 | Turismo espera: sheet + mapa, CTA azul donde aplica | ☐ |
| 7 | Viaje programado: botón principal azul consistente | ☐ |

## Candado

Ver `REGLAS_PROYECTO.md` §5 y `.cursor/rules/navegacion-diseno-cliente-congelado.mdc`. Desbloqueo: **`Desbloqueo autorizado`**.

## Creación de viaje (anti-rebote al Home)

- `ActiveTripService.marcarClienteCreandoViaje()` desde Confirmar hasta fin de navegación.
- Tras `crearViajePendiente`: `ClienteEntradaViajeCursoCoordinator.completarTrasCrearViaje` (o `sembrarTrasCrearViaje` + navegación equivalente). **No** recalcular ventanas en el coordinador; pasar `viajeOverlayInmediato` / `viajeInmediato` desde la pantalla.
- El shell no debe bajar overlay si `clienteCreandoViaje` o blindaje de entrada están activos.
- En Firestore: confirmar debe dejar `usuarios/{uid}.viajeActivoId` = el nuevo `viajes/{id}` (o `siguienteViajeId` si ya hay uno operativo). Si solo existe el doc en `viajes/` sin vínculo en `usuarios`, el stream tarda y la app usa sembrado + blindaje; `ViajesRepo.asegurarVinculoViajeActivoCliente` reintenta el enlace.
- Regresión: `flutter test test/navegacion_viaje_test.dart test/cliente_modo_viaje_policy_test.dart test/trip_publish_windows_test.dart`.
- Política única: `lib/servicios/cliente_modo_viaje_policy.dart`; funnel confirmar: `lib/servicios/cliente_entrada_viaje_curso_coordinator.dart` (**único** `sembrarTrasCrearViaje` desde UI).