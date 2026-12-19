# Comisión / prepago / bloqueo taxista — contrato (cerebro)

**Dinero operativo** (distinto de AZUL pasajero y de fiscal DGII). Un cerebro evita que features nuevas rompan pool, aceptar viaje, recarga y desbloqueo admin.

## Mapa del cerebro

### Cliente (Flutter)

| Pieza | Ruta | Rol |
|--------|------|-----|
| **Policy** | `lib/servicios/taxista_comision_prepago_policy.dart` | Reglas puras: bloqueo prepago, ¿viaje descuenta prepago?, rechazo al aceptar, puede operar. |
| **Repo (IO)** | `lib/servicios/pagos_taxista_repo.dart` | Firestore, CF `sincronizarBloqueoOperativoTaxista`, recargas, ledger; **delega** reglas a policy. |
| **Config remota** | `lib/servicios/comision_prepago_config_service.dart` | `config/comision_prepago` (mínimo RD$, modo parcial). |
| **Post-viaje (otro dominio)** | `lib/servicios/taxista_post_viaje_policy.dart` | Comprobante / «Ya cobré» — no mezclar con prepago saldo. |
| **AZUL recarga** | `AzulViajePagoCoordinator` + `rai_recarga_tarjeta_panel` | Acredita prepago y desbloquea vía CF; policy define si aún hay bloqueo por otros motivos. |

### Servidor (Cloud Functions) — **zona fiscal congelada**

| Pieza | Ruta | Rol |
|--------|------|-----|
| Reglas viaje/prepago | `functions/src/prepago_comision_viaje.ts` | `viajeAplicaComisionPrepago`, `prepagoInsuficienteParaViajeEfectivo` |
| Bloqueo pool | `functions/src/finance.ts` → `bloqueoOperativoPrepago` | Debe mantener **paridad** con Flutter policy |
| Ledger / acreditación | `functions/src/taxista_prepago_ledger.ts`, `recarga_prepago_credit.ts` | Escriben billetera; no duplicar reglas de bloqueo aquí |
| Recarga AZUL taxista | `functions/src/azul_recarga_taxista.ts` | Captura → acreditar + desbloqueo |

**No refactorizar `finance.ts` en bloque** sin `Desbloqueo autorizado` (finanzas). Fase futura: extraer `bloqueoOperativoPrepago` a `prepago_operativo_policy.ts` en functions y que `finance.ts` importe.

## Decisiones de policy (resumen)

1. **`comisionPendiente` > 0** → bloqueo operativo (hasta recarga verificada admin).
2. Tras **primer viaje gratis** consumido: prepago disponible &lt; mínimo (default RD$200) → bloqueo, salvo `permitirViajeConPrepagoParcial`.
3. **Tarjeta / recaudo RAI** → no descuenta prepago del viaje; liquidación semanal.
4. **Bola / corporativo** → exentos de prepago por viaje.
5. **Deuda pool admin** (`deudaPoolPendienteRd` ≥ RD$500) → bloqueo hasta ADM.

## Canales de desbloqueo (no reimplementar en features)

Ver `TaxistaComisionPrepagoPolicy.canalesDesbloqueoOperativo`:

- Recarga transfer verificada (admin)
- Recarga AZUL capturada
- CF acreditación / `sincronizarBloqueoOperativoTaxista`
- Admin regularizar giras / desbloquear usuario

Cualquier feature nueva que “libere” al taxista debe encajar en uno de estos flujos existentes o ampliar el contrato con desbloqueo explícito.

## Tests obligatorios

```text
flutter test test/taxista_comision_prepago_policy_test.dart
flutter test test/prepago_estricto_viaje_test.dart
cd functions && npm test
```

(Functions: `prepago_comision_viaje.test.mjs`, `impago_comision_prepago.test.mjs`, `prepago_estricto_default.test.mjs`)

## Frases de desbloqueo

- **`Desbloqueo autorizado`** + finanzas/backend
- **`desbloqueo comision prepago`** / `desbloqueo prepago taxista`

## Zona congelada

`.cursor/rules/comision-prepago-produccion-congelado.mdc`  
Cruce con `.cursor/rules/zona-congelada-fiscal-finanzas.mdc` para `finance.ts`, billetera, facturación.

## Prohibiciones

- No copiar reglas de bloqueo en pantallas taxista / pool / motor sin llamar policy (o repo que delega).
- No cambiar umbrales (500, 200) en un solo lugar; alinear Dart + TS + tests.
- No mezclar **post-viaje comprobante** (`TaxistaPostViajePolicy`) con **saldo prepago** en la misma función nueva.