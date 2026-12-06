# Fiscal DGII — checklist entrega (RAI / Pronesoft)

## Deploy

```powershell
cd c:\dev\flygo_nuevo
firebase deploy --only firestore:indexes
firebase deploy --only functions:onViajeCompletadoBilleteraV2,functions:scheduledFiscalReintentoPronesoft,functions:clienteSolicitarEmisionFiscalViaje,functions:adminReemitirFiscalViaje,functions:adminEmitirNotaCreditoViaje
```

## Emisión fiscal (opción B — recibo cliente)

- Al **completar** sin `rncFiscal` válido: no se timbra; `fiscalV2EsperandoEleccionCliente: true`.
- Con **RNC en el viaje** o `fiscalV2AutoEmitir: true`: auto E31 al completar.
- Cliente elige **E32/E31** en recibo → `clienteSolicitarEmisionFiscalViaje`.
- Tras **24 h** sin solicitud → scheduler emite **E32** por defecto.

## Secretos producción

- `PRONESOFT_CLIENT_ID`
- `PRONESOFT_CLIENT_SECRET`
- `PRONESOFT_API_BASE` — URL **API** que indique Pronesoft (no dashboard ni hosting genérico). Si OAuth devuelve HTML «Site not available», este secreto está mal.
- Opcional: `PRONESOFT_TOKEN_URL` (solo si Pronesoft da ruta distinta a `{API_BASE}/oauth/token`)

## Prueba E2E

1. Viaje **sin RNC** completado → `fiscalV2EsperandoEleccionCliente`, sin `encf` → cliente solicita E32 → `encf`.
2. Viaje **con RNC** al crear → completar → E31 auto (`encf`, `urlPdf`).
3. Cliente → factura → bloque DGII + PDF.
3. Portal Pronesoft → mismo e-NCF.
4. Admin → **Fiscal DGII / Pronosoft** → export CSV mes.

## Campos clave en `viajes/{id}`

| Campo | Uso |
|-------|-----|
| `encf`, `urlPdf`, `securityCode` | e-CF emitido |
| `fiscalV2Procesado`, `fiscalV2Error`, `fiscalV2ErrorMensaje` | Estado |
| `fiscalV2Intentos`, `fiscalV2UltimoIntento` | Reintentos 72 h |
| `fiscalV2ComisionApp`, `fiscalV2Itbis` | CSV 607 |
| `rncFiscal` | E31 |
| `fiscalV2EsperandoEleccionCliente`, `fiscalV2EsperandoDesde` | Espera elección en recibo |
| `fiscalV2AutoEmitir` | Admin/backend: auto al completar |
| `fiscalV2AutoE32Desde` | E32 por vencimiento 24 h |
| `notaCreditoEncf`, `estadoFiscal` | E34 / `ESPERA_CLIENTE` / `EMITIDO` |

## Recargas taxista (`emitirFacturaTaxista`)

Pendiente decisión contable — no cableado automático en este entregable.

## Fase 2 — ADN contable (admin)

- Panel **Contador ADN · DGII**: pestañas Resumen / Gastos 606 / e-CF.
- Colección `gastos_fiscales` (solo admin).
- Export: **Descargar CSV 607+606** (Share), WhatsApp, PDF vía `printing`.
- KPIs: GMV, ingreso real, AZUL 3.5%, retención ITBIS 2% tarjetas, saldo DGII, ganancia neta.
- Leyenda AZUL / retención 2%: **Estimado (validar con extracto AZUL)** (panel, PDF, WhatsApp).