# Auditoría forense — navegación cliente (listo para producción)

| Campo | Valor |
|-------|--------|
| **Baseline pre-navegación** | `90be17d` — *release: 1.0.182+60 - cierre de riesgos pre-produccion y API 36* |
| **Commit auditado** | `cf065ad` — *feat: arquitectura navegacion blindada - politica unica + funnel + shell + producto* |
| **Alcance del diff** | 20 archivos (+`viaje_cliente_duplicado.ts`); **sin** tocar zona congelada fiscal/finanzas/Android legal |
| **Regresión automatizada** | `flutter test test/navegacion_viaje_test.dart test/cliente_modo_viaje_policy_test.dart test/trip_publish_windows_test.dart` → **40/40 OK** (verificado en CI local) |
| **Functions** | `npm test` en `functions/` incluye `viaje_cliente_duplicado.test.mjs` → **OK** |
| **Zonas congeladas** | `viaje_en_curso_cliente.dart`, hero taxista, cámara, `finance.ts`, DGII/billetera — **no** en el diff de `cf065ad` |

**Uso:** documento de sign-off antes de release que incluye esta refactorización. Solo lectura en código; no sustituye QA en dispositivo (§ Checklist Motorola).

---

## Veredicto ejecutivo

| Pregunta | Respuesta |
|----------|-----------|
| ¿Confirmar **Ahora** / **programado ≤45 min** entra al mapa sin mandar a “espera” por defecto? | **Sí**, por funnel `ClienteEntradaViajeCursoCoordinator` + `TripPublishWindows`, con blindaje en `ActiveTripService`. |
| ¿La refactorización rompió impago, términos, fiscal, recargas, API 36, billetera, DGII, giras? | **No** — diff `90be17d..cf065ad` = **0 líneas** en esos archivos. |
| ¿Hay cambio de producto fuera de navegación? | **Sí, acotado:** `crearViajePendienteCliente` + duplicados/reserva paralela refactorizados (misma intención, código reorganizado). Requiere **deploy** de esa callable si prod aún está en `90be17d`. |

**Conclusión:** **Apto para producción** en navegación + riesgos críticos de finanzas **intactos**, condicionado a: (1) checklist dispositivo § siguiente, (2) deploy Functions de creación de viaje al mismo SHA que la app.

---

## VERIFICACIÓN 1 — Confirmar viaje → viaje en curso

### Arquitectura (dos capas, misma intención)

```mermaid
flowchart TD
  A[Confirmar en ProgramarViaje / Multi / ConfirmarViaje] --> B[Calcular flags en pantalla]
  B --> C[ViajesRepo.crearViajePendiente]
  C --> D[ClienteEntradaViajeCursoCoordinator.completarTrasCrearViaje]
  D --> E{abrirViajeEnCurso?}
  E -->|sí| F[sembrarTrasCrearViaje]
  F --> G[mostrarViajeEnCursoEnShell + limpiar pila tab]
  G --> H[NavigationService.navegarTrasConfirmarViajeInmediatoCliente]
  H --> I[_abrirOverlayViajeEnCursoCliente mapa]
  E -->|no| J[prepararReservaTrasCrear / ViajeProgramadoConfirmacion]
  F --> K{docHint reserva lejana?}
  K -->|sí| L[skip overlay — policy vía ViajePoolTaxistaGate]
  K -->|no| G
```

| Componente | Rol |
|------------|-----|
| **`ClienteModoViajePolicy`** | `homeLibre` / `reservaEspera` / `operativoEnCurso` / `turismoEspera`; shell, stream, `abrirOverlaySiPolicyOperativo` (pool abierto). |
| **`ClienteEntradaViajeCursoCoordinator`** | **Único** lugar que sembra + navega tras `crearViajePendiente` (Fase B). |
| **`TripPublishWindows`** | Ventana **≤45 min** y regla tab Ahora vs Programar al confirmar. |
| **`ActiveTripService`** | Blindaje anti-rebote, supresión reserva lejana, `clientePrepararEntradaViajeEnCursoTrasConfirmar`. |

### 1.1 Tab **Ahora** (taxi/motor normal)

**Flags** (antes de crear el doc):

- `viajeInmediato` = recogida ≤45 min (en tab Ahora, fecha ≈ ahora → true).
- `viajeOverlayInmediato` = `modoAhora || viajeInmediato` → **true**.

**Decisión overlay** (`completarTrasCrearViaje`):

- `debeAbrirOverlayTrasCrearConPickup` → `tabAhora = viajeOverlayInmediato && !viajeInmediato` → **true** en tab Ahora puro.
- `TripPublishWindows.clienteDebeAbrirOverlayTrasConfirmar(..., tabAhora: true, tipoServicio: normal)` → **true** (siempre overlay).

**Navegación:**

- `sembrarTrasCrearViaje` → `navegarTrasConfirmarViajeInmediatoCliente` → `forzarViajeInmediato: true` → `_abrirOverlayViajeEnCursoCliente`.

**Policy (alineada):**

- Intención `confirmarTabAhora` → `operativoEnCurso`.
- Doc con `esAhora` → `operativoEnCurso`.

### 1.2 Programado **~30 minutos**

- `modoAhora == false`, `viajeInmediato == true`, `viajeOverlayInmediato == true`.
- `tabAhora = viajeOverlayInmediato && !viajeInmediato` → **false**.
- `clienteDebeAbrirOverlayTrasConfirmar` con `tabAhora: false` → **true** si `casiInmediata` (≤45 min).

**Policy:** test `programado +30 min → operativoEnCurso` (`cliente_modo_viaje_policy_test.dart`).

### 1.3 Programado **+2 días** (contraste)

- `viajeInmediato` / `viajeOverlayInmediato` → false.
- Rama `prepararReservaTrasCrear` + `ViajeProgramadoConfirmacion` (sin overlay operativo).
- Si alguien llamara sembrado con doc de reserva: `clienteDocIndicaConfirmacionReservaNoOverlay` → **skip** blindaje/overlay.

### 1.4 Fragmentos canónicos (decisión + navegación)

| Paso | Archivo | Símbolo |
|------|---------|---------|
| Flags en confirmar | `lib/pantallas/cliente/programar_viaje.dart` | `viajeInmediato`, `viajeOverlayInmediato` (~L2719–2729) |
| Decisión + sembrado + navegar | `lib/servicios/cliente_entrada_viaje_curso_coordinator.dart` | `completarTrasCrearViaje`, `debeAbrirOverlayTrasCrearConPickup` |
| Regla ≤45 min / tab Ahora | `lib/utils/trip_publish_windows.dart` | `clienteDebeAbrirOverlayTrasConfirmar` |
| Mapa full-screen | `lib/servicios/navigation_service.dart` | `navegarTrasConfirmarViajeInmediatoCliente`, `_abrirOverlayViajeEnCursoCliente` |
| Policy reserva vs operativo | `lib/servicios/cliente_modo_viaje_policy.dart` | `resolver`, `debeMostrarOverlayOperativo` |
| Protección al sembrar | `lib/servicios/active_trip_service.dart` | `clientePrepararEntradaViajeEnCursoTrasConfirmar` |

### 1.5 Matiz de mantenimiento (no bloqueante para release)

Tras confirmar, la **rama operativa** no invoca `ClienteModoViajePolicy.resolver()`; usa `TripPublishWindows`. La policy gobierna shell/stream/sembrado con doc. **Regla de equipo:** cambiar ventanas o modos solo con tests en `navegacion_viaje_test.dart` **y** `cliente_modo_viaje_policy_test.dart`.

### 1.6 Pool abierto en reserva (Fase D)

Cuando `publishAt` vence y el doc pasa a operativo en pool:

- Backend: `scheduledNotifyClienteViajeProgramadoEnPool` (FCM).
- App: `ClienteEntradaViajeCursoCoordinator.abrirOverlaySiPolicyOperativo` desde `viaje_programado_confirmacion.dart`.

---

## VERIFICACION 2 — Riesgos críticos pre-producción vs refactor

Comparación **`git diff 90be17d..cf065ad`** sobre archivos sensibles.

| # | Área | Archivo(s) | Estado | Notas |
|---|------|------------|--------|-------|
| 1 | Impago taxista | `functions/src/finance.ts` (`registrarImpagoPasajeroViaje`) | ✅ **Intacto** | Sin diff; prepago/comisión sin cambio en este commit |
| 2 | Términos fail-closed | `lib/legal/legal_acceptance_service.dart` | ✅ **Intacto** | `hasAccepted` → false en error; `saveAcceptance` lanza `StateError` si falla callable |
| 3 | Scheduler fiscal | `functions/src/facturacion/fiscal_scheduled_retry.ts` | ✅ **Intacto** | `every 15 minutes`, lotes **200** viajes |
| 4 | Recargas auto | `functions/src/recarga_admin.ts` | ✅ **Intacto** | `RECARGA_AUTO_APROBACION_MAX_MONTO_RD = 1000` |
| 5 | API 36 / build | `android/app/build.gradle.kts` | ✅ **Intacto** | `targetSdk = 36`, `versionCode = 60` |
| 6 | Retiros Billetera V2 | `functions/src/billetera/billetera_callables.ts`, `retiro_constantes.ts` | ✅ **Intacto** | `COSTO_RETIRO_RD = 25` |
| 7 | DGII e-CF comisión | `functions/src/billetera/triggers.ts` (`onViajeCompletadoBilleteraV2`) | ✅ **Intacto** | Sin diff |
| 8 | Export index CF | `functions/src/index.ts` | ✅ **Intacto** | Re-export fiscal/billetera sin cambio |
| 9 | Giras / agencias wallet+fiscal | (árb. giras/agencias) | ✅ **Intacto** | Ningún archivo de giras en el diff |
| 10 | Crear viaje cliente CF | `viaje_create_cliente.ts` + `viaje_cliente_duplicado.ts` | ⚠️ **Modificado** | Extracción + tests; **misma lógica de negocio** (reserva paralela, `siguienteViajeId`, duplicados). **Deploy obligatorio** al publicar app `cf065ad` |
| 11 | Cliente activo / duplicados | `lib/servicios/viajes_repo.dart` | ⚠️ **Modificado** | Consultas activo, reconciliar cancelación; **no** impago ni fiscal |
| 12 | UI viaje en curso / cámara / hero taxista | lista congelada `.cursor/rules` | ✅ **Intacto** | No incluidos en `cf065ad` |

**❌ Roto:** ninguno identificado en la checklist fiscal/legal/Android por este diff.

---

## Gates antes de publicar a Play / prod

### Automatizado (obligatorio)

```bash
flutter test test/navegacion_viaje_test.dart test/cliente_modo_viaje_policy_test.dart test/trip_publish_windows_test.dart
cd functions && npm test
```

### Deploy Cloud Functions (acotado)

Si la app va con `cf065ad`, desplegar al menos la creación de viaje cliente alineada al módulo nuevo:

```bash
firebase deploy --only functions:crearViajePendienteCliente
```

(O lote habitual si ya incluye ese export en vuestro script.)

### Checklist manual — Motorola / dispositivo real

Marcar en release notes; extiende `docs/NAVEGACION_CLIENTE_ESTANDAR.md`.

| # | Escenario | Esperado | OK |
|---|-----------|----------|----|
| M1 | Taxi **Ahora** → Confirmar | Mapa + sheet viaje en curso; **no** rebote a Home con formulario encima | ☐ |
| M2 | Programado **+30 min** → Confirmar | Mismo: mapa operativo (pool / búsqueda) | ☐ |
| M3 | Programado **+2 días** → Confirmar | `ViajeProgramadoConfirmacion`; Home usable; **pedir Ahora** sigue disponible | ☐ |
| M4 | M3 + luego **Ahora** | Mapa operativo; enlace `siguienteViajeId` si aplica | ☐ |
| M5 | Reserva lejana abierta en app; cold start | Sin overlay operativo fantasma | ☐ |
| M6 | Programado: al abrir pool (≤45 min) | Overlay o CTA que lleva a mapa (`abrirOverlaySiPolicyOperativo`) | ☐ |

### Conocido fuera de alcance

- `test/tarifas_dinamicas_config_test.dart` puede fallar en suite completa; **no** es regresión de navegación.

---

## Sign-off

| Rol | Nombre | Fecha | SHA probado |
|-----|--------|-------|-------------|
| Dev / arquitectura navegación | | | `cf065ad` |
| QA dispositivo (M1–M6) | | | |
| Backend (deploy `crearViajePendienteCliente`) | | | |

---

## Referencias

- Estándar navegación + anti-rebote: `docs/NAVEGACION_CLIENTE_ESTANDAR.md`
- Zona crítica creación viaje: `.cursor/rules/navegacion-creacion-viaje-critico.mdc`
- Fiscal / finanzas congelado: `.cursor/rules/zona-congelada-fiscal-finanzas.mdc`