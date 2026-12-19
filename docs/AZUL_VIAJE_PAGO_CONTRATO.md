# AZUL — cobro en viaje (cerebro / contrato)

**Dinero.** Un solo cerebro para decidir cuándo abrir pasarela, reconciliar y **nunca** pedir doble cobro. La app y Cloud Functions no improvisan reglas sueltas fuera de policy + coordinator (+ servidor idempotente).

## Mapa del cerebro

### Cliente (Flutter)

| Pieza | Ruta | Rol |
|--------|------|-----|
| **Policy** | `lib/servicios/azul_viaje_pago_policy.dart` | Solo lectura: fase de cobro, ¿botón?, ¿verify?, ¿bloquear sesión? **Sin red.** |
| **Coordinator** | `lib/servicios/azul_viaje_pago_coordinator.dart` | Único orquestador: `reconciliarViaje`, `iniciarPagoViaje`, limpiar memoria sesión. |
| **Transporte** | `lib/servicios/pagos/azul_payment_service.dart` | Callables `azulCreatePaymentSession` / `azulVerifyPayment` (no decidir negocio aquí). |
| **Retorno** | `lib/servicios/azul_deep_link.dart` | Deep link + resume; debe llamar coordinator para verify. |
| **UI panel** | `lib/widgets/rai_pago_tarjeta_panel.dart` | Presentación; obedece policy + coordinator. |
| **Acceso flag** | `lib/servicios/azul_acceso_service.dart` + `pago_tarjeta_cliente_gate.dart` | ¿Esta sesión puede cobrar? (validación banco vs producción OFF). |

### Servidor (Cloud Functions)

| Pieza | Ruta | Rol |
|--------|------|-----|
| Sesión / verify | `functions/src/azul.ts` | `alreadyPaid`, `reconciliarViajeDesdePagoAzulCapturado`, verify para participantes del viaje. |
| Launch / return | `functions/src/azul_return.ts` | No re-POST si `pagos_azul` **captured**; Approved → captura en viaje. |
| Acceso | `functions/src/azul_access.js` | UIDs validación + flags `config/finance`. |

**Otros dominios** (no mezclar en este contrato): recarga taxista (`azul_recarga_taxista`), pools gira (`giras_agencia/azul_*`), demo banco.

## Fases (`AzulViajeCobroFase`)

```
noAplica          → no tarjeta
capturado         → verificado / payment.captured → FIN (sin botón cobro)
bloqueadoSesion   → flag OFF y no UID validación → solo aviso
rechazado         → payment.failed → reintento o efectivo
pendiente         → puede reconcile + abrir pasarela (si sesión habilitada)
```

## Reglas de oro (no reintroducir bugs)

1. **Nunca** abrir `azulPaymentLaunch` si policy dice capturado (`permiteNuevaSesionPasarela == false`).
2. **Siempre** `verify` al volver de AZUL (resume o deep link) antes de ofrecer segundo cobro.
3. Servidor: si `pagos_azul.estado == captured` → `alreadyPaid` y/o reconciliar viaje; launch HTML **no** duplica POST.
4. **Una orden** por viaje salvo sesión `pending` reutilizable (ver `sesionAzulReutilizable` en functions).
5. Cambio de cuenta → `AzulViajePagoCoordinator.limpiarTrasCambioCuenta()` (no arrastrar `viajePagoEnCursoId`).

## Flujo feliz (validación banco)

```
Cliente toca Pagar
  → coordinator.iniciarPagoViaje (verify previo)
  → createSession → launch externo
AZUL approved → return URL → captura en viaje
Cliente vuelve (deep link o icono app)
  → coordinator.reconciliarViaje
  → UI policy: capturado → sin botón cobro
```

## Tests obligatorios (cliente)

```text
flutter test test/azul_viaje_pago_policy_test.dart
```

Antes de tocar AZUL viaje en commit:

```text
cd functions && npm test
```

(al menos `azul_webhook_logic.test.mjs`, `azul_payment_page.test.mjs`)

## Frases de desbloqueo

- **`Desbloqueo autorizado`**
- **`desbloqueo azul`** / `desbloqueo azul viaje`

Más cambio **concreto** aprobado (sin refactors en viaje en curso / fiscal / multiparada salvo wiring mínimo en panel).

## Zona congelada

`.cursor/rules/azul-pago-produccion-congelado.mdc`

## Prohibiciones

- No duplicar lógica “¿ya pagó?” fuera de `AzulViajePagoPolicy` / `MetodoPagoViaje.tarjetaPagadoVerificado`.
- No llamar `createSession` desde UI sin pasar por `AzulViajePagoCoordinator.iniciarPagoViaje` (excepción: tests).
- No mezclar cambios AZUL con refactors de **viaje en curso** hero, **fiscal**, **cola**, **multiparada** sin desbloqueos explícitos de cada zona.

## Guion operativo banco

`docs/GUION_PRUEBA_AZUL.md` — usar **solo** cuenta de validación; no cambiar de usuario durante la demo.