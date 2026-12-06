# Mapeo contable operativo — comisión 15 % (sin motor ERP)

**Empresa:** OPEN ASK SERVICE, S.R.L. · RNC 1-32-01176-7  
**Stack:** Firestore + Cloud Functions + AZUL + billetera taxista + e-CF Pronosoft  
**Comisión en producción:** **15 %** sobre tarifa base del viaje (+ ITBIS 18 % sobre comisión RAI).

Este documento es **solo diseño** para el contador. No modifica billetera ni pagos.

---

## 1. Qué factura RAI (e-CF) vs qué cobra el conductor

| Concepto | Responsable fiscal |
|----------|-------------------|
| Tarifa del transporte (ej. RD$1,000) | Conductor independiente (según su régimen) |
| Comisión plataforma 15 % (RD$150) | OPEN ASK SERVICE, S.R.L. — **e-CF Pronosoft** (E31/E32) |
| ITBIS sobre comisión (RD$27) | OPEN ASK SERVICE — incluido en e-CF de comisión |
| Fee tarjeta al pasajero (si aplica) | Ingreso operativo / recargo; ver `calculadora_costos.ts` |

---

## 2. Caso A — Tarjeta (AZUL)

**Flujo de caja:** cargo total (tarifa + fee si hay) → cuenta merchant OPEN ASK (menos fee AZUL).

**Datos en sistema:**

- `viajes/{id}.payment` (status `captured`, montos AZUL).
- Comisión cerrada en viaje: `comision`, campos fiscales / trigger `onViajeCompletadoBilleteraV2` → emisión fiscal comisión.
- Billetera taxista: neto conductor según liquidación existente (no replicar aquí asientos).

**Sugerencia contable (externo al código):**

| Débito | Crédito | Nota |
|--------|---------|------|
| Banco (neto AZUL) | | Entrada real |
| | Pasivo mandato / CP proveedor | Tarifa menos comisión-ITBIS RAI |
| | Ingreso comisión 15 % | RD$150 ejemplo |
| | ITBIS por pagar | RD$27 ejemplo |

**Reportes actuales:** Admin fiscal DGII (607), export CSV, KPIs `fiscal_contable_kpis.dart`, comisiones en liquidaciones.

---

## 3. Caso B — Efectivo o transferencia **directa** al conductor (modelo en producción)

**Contrato v2.0 (inciso 4.3.b):** el pasajero liquida el **100 %** del servicio **directamente** al conductor (efectivo o transferencia a cuenta **personal** del proveedor). **No** interviene la cuenta bancaria corporativa de OPEN ASK en ese cobro.

**Datos en sistema:** método de pago `efectivo` / transferencia al taxista según viaje; sin mandato de cobro bancario de OPEN ASK en este flujo.

---

## 4. Caso C — Recargas prepago y débito automático de comisión (15 % + ITBIS)

**Contrato v2.0 (inciso 4.3.c):** para operar con efectivo o transferencia directa, el conductor mantiene **saldo prepago** (recargas abonadas a OPEN ASK). Por cada viaje completado, el sistema debita del prepago la **comisión 15 %** más **ITBIS 18 %** sobre esa comisión.

**Flujo técnico:**

- `taxista_prepago_ledger`, `finance.ts`, comisión al completar viaje.
- e-CF de la **comisión de plataforma** vía Pronosoft (ingreso propio RAI), según trigger fiscal vigente.

**Sugerencia contable (prepago):**

| Débito | Crédito | Nota |
|--------|---------|------|
| Saldo prepago conductor (pasivo) | | Recargas ingresan como anticipo |
| | Ingreso comisión 15 % | Al consumir saldo por viaje |
| | ITBIS por pagar | Sobre comisión |

**Nota:** puede coexistir en producto la opción de transferencia a cuenta corporativa OPEN ASK (mandato de cobro) en otros flujos; el cuadre contable debe separar **cobro directo al conductor** vs **recaudo centralizado AZUL/corporativo**.

---

## 4 bis. Transferencia a cuenta corporativa OPEN ASK (si aplica en viaje)

**Flujo alternativo:** cliente transfiere a cuenta empresa → `referenciaRecaudo` → conciliación → billetera / liquidación.

**Datos:** `transferenciaConfirmada`, `comprobanteTransferenciaUrl`, `estadoPago`.

**Sugerencia contable:** análogo a mandato Caso A una vez confirmados fondos en banco 816…

---

## 5. Fuentes para cuadre mensual (contador)

| Fuente | Ubicación / acción |
|--------|---------------------|
| Ventas e-CF comisión | Admin → Fiscal DGII, docs `viajes` con bloque fiscal, Pronosoft |
| 607 / resumen ITBIS | `admin_fiscal_dgii_panel.dart`, CSV export |
| Gastos 606 | `gastos_fiscales` + adjuntos `fiscal_606/` + ZIP callable |
| Comisiones por método | Export reportes admin (`generateAdminReport`), liquidación semanal |
| AZUL conciliación | Movimientos AZUL + `payment` en viajes |

---

## 6. Pronosoft (Fase D)

- **Producción:** XML/PDF válidos DGII salen de **Pronesoft**.
- **Pregunta al proveedor:** ¿pueden insertar el **aviso legal de intermediación** en la plantilla PDF?
- **Si no:** mantener pie legal en comprobante app (`factura_viaje`) y generador respaldo `pdf_ecf.ts`.

---

## 7. Próximo paso (opcional, sin tocar producción)

Export programado a BigQuery o CSV único “libro auxiliar mandato” a partir de `viajes` completados + `ledger` — diseño aparte con contador.