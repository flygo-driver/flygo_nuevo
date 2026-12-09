# Onboarding conductor — producción

Flujo blindado: **tipo de servicio → términos → registro → documentos → ADM → contrato → pool** (1.er viaje gratis, luego prepago RD$200).

## Orden en app (conductor flavor)

| Paso | Pantalla | Éxito |
|------|----------|--------|
| 1 | **Tipo de servicio** (4 tarjetas) | `tipoServicio` en Firestore (`normal` / `motor` / `turismo` / `giras`) |
| 2 | **Términos y política** | Callable `terms_acceptances` OK → salta a `/auth_check` automático |
| 3 | **Completa registro** | Nombre, teléfono, vehículo, tipo de vehículo (taxi/turismo) |
| 4 | **Documentos** | 5 fotos + **Enviar a revisión** → `docsEstado: en_revision` |
| 5 | **ADM** revisa expediente | Aprobar → `documentosCompletos`, `docsEstado: aprobado` |
| 6 | App en vivo | Sale de documentos → **Contrato digital** (si falta firma) |
| 7 | **Firmar y continuar** | `contratoTaxistaAceptado` → `/taxista_entry` → **TaxistaShell** (pool) |

**Turismo:** misma app hasta documentos; cola ADM en **Aprobar choferes turismo**, no solo «Revisión documentos» general.

## Modelo de negocio (no tocar sin finanzas)

- **1.er viaje en efectivo:** sin descuento de comisión (`primerViajeComisionGratisConsumido` tras cerrar viaje).
- **Después:** prepago mínimo RD$200; comisión efectivo desde saldo; sin saldo → bloqueo pool / `BloqueadoPorPagos`.
- La puerta `RaiTaxistaAccessGate` **no** muestra bloqueo prepago mientras: sin contrato, sin docs aprobados, o aún no consumió el 1.er viaje gratis.

## ADM — qué validar al aprobar

- Chip de línea: **Normal / Motor / Bola** (`tipoServicio`).
- Línea de vehículo bajo el teléfono (`vehiculoResumen`: marca, tipo Carro/Jeepeta, placa).
- 5/5 documentos OK antes de **Aprobar expediente**.

## Logs útiles (debug)

```text
[TAXISTA_ENTRY] poolOk= contratoOk= docsEstado=
[RAI_IDENTITY] taxista uid= puedeTrabajar=
[DocTaxista] ...
```

## Regresión rápida

```bash
flutter test test/cliente_modo_viaje_policy_test.dart
# + prueba manual: firma contrato → entra pool sin pantalla de recarga
```