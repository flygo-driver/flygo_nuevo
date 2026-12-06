# QA producción — factura fiscal coherente (todos los servicios)

**Objetivo:** donde RAI emite o timbra vía **Pronosoft** (`viajes/{id}` completado), el usuario ve el **mismo bloque DGII** (e-NCF, PDF, estados). Sin pantallas apiladas ni comprobantes sin fiscal.

**Build app:** hot restart / release con cambios de `FacturaFiscalEnComprobante` y Bola.

**Backend ya desplegado:** `crearViajePendienteCliente`, índices `bolas_pueblo`.

---

## Regla única (auditoría)

| Documento | ¿Pronosoft automático al completar? | ¿Dónde se ve en app? |
|-----------|-----------------------------------|----------------------|
| `viajes/{id}` (ahora, programado, multiparada, turismo, **espejo Bola**) | **Sí** (trigger `onViajeCompletadoBilleteraV2`) | `FacturaViaje` — cliente y conductor |
| `bolas_pueblo/{id}` sin espejo | **No** | Solo comprobante operativo Bola (avisar en operación) |
| `bolas_pueblo` **con** `viajeEspejoId` | Fiscal en **espejo** | 1) `FacturaViaje` al finalizar conductor 2) `FacturaBolaPueblo` + bloque fiscal del espejo |

---

## Checklist por flujo (marcar PASS/FAIL)

### 1. Ahora — efectivo

- [ ] Finalizar → **FacturaViaje** abre sola.
- [ ] Bloque **«Comprobante fiscal electrónico (DGII)»** visible (generando, E32/E31 o e-NCF + PDF).
- [ ] Conductor → misma factura → bloque DGII (lectura) + cobro efectivo.
- [ ] Firestore `viajes/{id}`: `encf` o `fiscalV2EsperandoEleccionCliente` tras completar.
- [ ] Comisión prepago descontada (taxista).

### 2. Programado (mañana)

- [ ] Tras confirmar → pantalla **reserva** (no mapa inmediato).
- [ ] A **T-45 min** → mapa **radar** (pool abierto).
- [ ] Cierre = mismo que ahora (factura + DGII).

### 3. Multiparada

- [ ] Confirmar → entra a viaje sin rebote al home.
- [ ] Factura final con itinerario paradas + bloque DGII.

### 4. Turismo programado

- [ ] Espera / pool turismo → viaje en curso → factura + DGII.

### 5. Bola con viaje en app (espejo)

- [ ] Conductor **Finalizar** en Mi viaje → **FacturaViaje** (DGII).
- [ ] Tras cierre Bola → **Comprobante Bola** (sin tapar factura viaje; orden ~50 s si hace falta).
- [ ] En comprobante Bola: bloque fiscal del **mismo e-NCF** que `viajes/{espejo}`.
- [ ] Comisión en billetera Bola (no prepago pool en viaje espejo).

### 6. Tarjeta AZUL

- [ ] Pago verificado + factura; DGII sobre comisión plataforma; sin doble débito prepago por tarjeta.

### 7. Historial

- [ ] Cliente / taxista → viaje completado → abrir factura → bloque DGII presente si viaje completado.

---

## Fallos que NO deben ocurrir

- Programado **sin** `publishAt` visible en pool (app + servidor).
- Dos modales de factura a la vez (viaje + Bola).
- Viaje completado **sin** ningún estado fiscal (`encf`, espera elección, error o generando) tras 2 min.
- Bola con espejo completado y cliente **sin** poder ver e-NCF en comprobante Bola o FacturaViaje.

---

## Si falla DGII

1. Ver `fiscalV2Error`, `fiscalV2ErrorMensaje` en `viajes/{id}`.
2. Admin: reemitir según `docs/FISCAL_DGII_CHECKLIST_ENTREGA.md`.
3. Secretos `PRONESOFT_*` en Cloud Functions.

---

## Comandos útiles

```powershell
flutter test test/servicio_operativo_paridad_test.dart test/navegacion_viaje_test.dart test/trip_publish_windows_test.dart test/qa_factura_fiscal_coherencia_test.dart
```

```powershell
firebase deploy --only functions:onViajeCompletadoBilleteraV2
```

(Usar checklist fiscal completo en `FISCAL_DGII_CHECKLIST_ENTREGA.md` para deploy fiscal.)