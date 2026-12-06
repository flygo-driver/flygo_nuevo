# Cierre técnico legal-fiscal — OPEN ASK SERVICE, S.R.L. (RAI DRIVER)

**RNC:** 1-32-01176-7 · **RM:** 161167SD · **Comisión producción:** 15 % + ITBIS sobre comisión  
**Stack:** Flutter + Firestore + Functions + Storage (GCS) + Pronosoft e-CF + AZUL  
**Última revisión doc:** 19/11/2026

Checklist de una página para auditoría interna. No sustituye asesoría del contador ni de Pronesoft.

---

## A. Gobierno y operación (fuera del código)

| # | Ítem | Estado | Evidencia / acción |
|---|------|--------|-------------------|
| A1 | Asamblea / acta / RM 161167SD actualizado | Pendiente negocio | Acta 8-dic y registro mercantil |
| A2 | Banco Popular cuenta 816… firma y uso operativo | Pendiente negocio | Convenio solo firma / cartas |
| A3 | E41 / ISR conductores sin RNC | Contador decide | `FISCAL_CONTABILIDAD_MAPEO_15_PCT.md` |

---

## B. Blindaje legal (Ley 126-02)

| # | Ítem | Estado | Evidencia |
|---|------|--------|-----------|
| B1 | Términos v2.0 in-app (`kTermsFullText`) | ✅ | `lib/legal/terms_of_use_text.dart` |
| B2 | Web = app (`terms-v2.0.txt`) | ✅ | https://flygo-rd.web.app/legal/terminos/ |
| B3 | Incisos 4.3.b/c: pago directo taxista + prepago 15 %+ITBIS | ✅ | App + Hosting (mismo texto) |
| B4 | Re-aceptación `v2.0-2026` + IP | ✅ código | Callable `registrarAceptacionTerminosLegal` |
| B5 | Build móvil publicado con re-aceptación | ☐ | Publicar APK/IPA tras verificar B3 |
| B6 | Pie legal comprobante viaje | ✅ | `empresa_emisor_legal.dart` / `factura_viaje.dart` |

---

## C. Facturación e-CF (Pronosoft)

| # | Ítem | Estado | Evidencia |
|---|------|--------|-----------|
| C1 | e-CF solo comisión plataforma (15 %+ITBIS) | ✅ prod | `fiscal_viaje_emit.ts`, Pronesoft |
| C2 | PDF fiscal oficial = Pronesoft (`urlPdf`) | ✅ | No reemplazar con `pdf_ecf` salvo respaldo |
| C3 | Consulta pie legal en plantilla Pronesoft | ☐ | `PRONOSOFT_PLANTILLA_PIE_LEGAL.md` |
| C4 | Comisión 15 % sin cambios en código congelado | ✅ | `calculadora_costos.ts`, reglas proyecto |

---

## D. Pagos operativos (sin reescribir motor)

| # | Ítem | Estado | Evidencia |
|---|------|--------|-----------|
| D1 | AZUL — mandato de cobro / merchant OPEN ASK | ✅ | `azul.ts`, términos 4.3.a |
| D2 | Efectivo / transferencia directa — 100 % al taxista | ✅ legal | Términos 4.3.b |
| D3 | Comisión vía prepago — `taxista_prepago_ledger` | ✅ prod | `finance.ts`, términos 4.3.c |
| D4 | Liquidaciones / retiros vs Banco Popular | ✅ operativo | `liquidaciones_semanales`, `retiros_pendientes` |
| D5 | Mapeo contador 15 % | ✅ doc | `FISCAL_CONTABILIDAD_MAPEO_15_PCT.md` |

---

## E. Gastos Formato 606 + retención

| # | Ítem | Estado | Evidencia |
|---|------|--------|-----------|
| E1 | Adjunto obligatorio (JPG/PNG/PDF/XML) | ✅ | Callable `registrarGastoFiscal606` |
| E2 | Validación RNC/Cédula y NCF B/E | ✅ | `gastos_fiscales_606_validacion.ts` |
| E3 | Storage `fiscal_606/{AAAA}/…` | ✅ | Reglas Storage admin |
| E4 | Lifecycle ~10 años GCS | ✅ | `docs/infra/lifecycle-606.json` aplicado |
| E5 | ZIP mensual auditoría | ✅ | `descargarAdjuntos606Zip` |
| E6 | Gastos legados sin adjunto | Histórico | Carga manual admin; no borrar |
| E7 | Prueba panel Admin (foto/PDF + ZIP) | ☐ | Responsable negocio |

---

## F. Deploys y URLs de referencia

| Recurso | Notas |
|---------|--------|
| Functions | `registrarAceptacionTerminosLegal`, `registrarGastoFiscal606`, `descargarAdjuntos606Zip` |
| Hosting | `firebase deploy --only hosting` tras cambios en `public/legal/terminos/` |
| Storage rules | `firebase deploy --only storage` |
| Colección | `terms_acceptances`, `gastos_fiscales` |

---

## G. Firma de cierre interno

| Rol | Nombre | Fecha | OK |
|-----|--------|-------|-----|
| Tecnología | | | ☐ |
| Finanzas / contador | | | ☐ |
| Representante OPEN ASK | | | ☐ |

---

*Documentos relacionados: `FISCAL_CONTABILIDAD_MAPEO_15_PCT.md`, `GCS_FISCAL_606_RETENTION.md`, `PRONOSOFT_PLANTILLA_PIE_LEGAL.md`, `FISCAL_DGII_CHECKLIST_ENTREGA.md` (si existe).*