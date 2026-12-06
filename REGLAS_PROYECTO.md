# Reglas del proyecto (blindaje pre-producción)

**Vigencia:** A partir de la aprobación del equipo. El agente de Cursor y cualquier colaborador debe cumplir estas reglas sin excepción salvo autorización explícita del product owner.

---

## 1. PROHIBIDO REESCRIBIR

No modificar, sin **autorización explícita por escrito** del responsable del proyecto:

| Área | Archivos / zonas (referencia, no exhaustiva) |
|------|-----------------------------------------------|
| Tarifas | `lib/**/tarifas_tramos_calculo.dart`, `lib/**/tarifa_service_unificado.dart` y dependencias directas de cálculo de precio |
| Pagos | Flujos de pago taxista/cliente, AZUL, liquidación, prepago ledger, `lib/servicios/pagos_taxista_repo.dart`, `functions/src/finance.ts`, `functions/src/prepago_comision_viaje.ts`, etc. |
| Billetera | `functions/src/billetera_service.ts` (y equivalentes Dart de billetera si aplica) |
| Backend crítico | Cloud Functions de dinero, pool_finance, recaudo, sin revisión previa |

**Zonas ya congeladas en producción:** ver `.cursor/rules/viaje-en-curso-produccion-congelado.mdc` (cliente/taxista en curso, AZUL, hero taxista) y `.cursor/rules/navegacion-diseno-cliente-congelado.mdc` (mapa+sheet+evidencia modal). **Un solo criterio de desbloqueo** para todas (abajo).

---

## 2. PLAN PRIMERO

Para **cualquier cambio nuevo** (feature, fix no trivial, copy masivo, refactor):

1. Entregar un **plan detallado**: archivos a tocar, dif aproximado, riesgos, pruebas sugeridas.
2. **Esperar la palabra "Aprobado"** (o equivalente explícito) antes de escribir código.
3. Excepciones mínimas sin plan previo: solo lectura, análisis, documentación solicitada, o fixes de build **fuera** de las zonas prohibidas tocando el mínimo indispensable (y reportarlo en el plan retroactivo si aplica).

---

## 3. AISLAMIENTO

- Funcionalidad nueva: preferir **archivos nuevos** y puntos de integración mínimos.
- **No refactorizar** código estable “por limpieza” o estilo.
- No arrastrar cambios colaterales en pantallas o servicios no relacionados con la tarea aprobada.

---

## 4. RESPETO AL TAXISTA (separación de mundos)

- **Taxista:** recargas de comisión, prepago, pool, ganancias, liquidaciones → pantallas y servicios del conductor.
- **Cliente:** solo paga **su viaje** (efectivo, transferencia al conductor, tarjeta según producto). No mezclar copy ni lógica de “recarga/prepago del taxista” en la app cliente.
- No compartir widgets de negocio financiero entre apps sin diseño explícito y aprobado.

---

## Modelo de negocio (referencia para copy y UX)

| Rol | Qué hace con el dinero |
|-----|-------------------------|
| **Cliente** | Paga el viaje (efectivo / transferencia al taxista / tarjeta vía RAI). No “recarga” comisiones. |
| **Taxista** | Recarga **saldo de comisiones** para operar viajes donde RAI descuenta comisión (efectivo / transfer P2P). Tarjeta y recaudo RAI → liquidación semanal. |
| **RAI** | Comisión plataforma; tarjeta/recaudo central en cuenta RAI y luego liquidación al taxista. |

---

## 5. ZONA CONGELADA — NAVEGACIÓN Y DISEÑO (cliente)

Los archivos `viaje_en_curso_cliente.dart`, `evidencia_seguridad_grabar_screen.dart`, `cliente_viaje_fase_navegacion_ui.dart`, `programar_viaje_multi.dart`, `espera_asignacion_turismo.dart`, `programar_viaje.dart` (solo layout mapa/sheet), y relacionados con **motor/turismo/programados en mapa** están **CONGELADOS**.

Cursor debe pedir permiso explícito antes de modificar cualquier línea de esos archivos. Solo se permite modificar si el usuario escribe **`Desbloqueo autorizado`** o las frases equivalentes de la sección siguiente.

**Asociados:** `viaje_en_curso_cliente_pin_*.dart`, `cliente_viaje_sheet_*.dart`, `evidencia_seguridad_pin_button.dart`, `cliente_evidencia_seguridad_host.dart`, `cliente_abordo_pin_hero_bar.dart`, `cliente_pantalla_viaje_activo.dart`.

**Estándar UX:** `docs/NAVEGACION_CLIENTE_ESTANDAR.md` y widgets en `lib/widgets/cliente/cliente_*` (kit de navegación).

### ZONA CONGELADA — FISCAL Y FINANZAS

Los archivos de **facturación** (`functions/src/facturacion/**`, `facturacion_service.ts`, `pronesoft_client.ts`), **triggers** de cierre (`onViajeCompletadoBilleteraV2` en `billetera/triggers.ts`), **cálculo de comisiones e ITBIS**, **billetera V2** y Cloud Functions de **finanzas/prepago** están **CONGELADOS**. Cursor debe pedir **`Desbloqueo autorizado`** (finanzas/backend) antes de tocarlos. Ver `.cursor/rules/zona-congelada-fiscal-finanzas.mdc`.

### ZONA CRÍTICA — CREACIÓN DE VIAJE

El flujo post-confirmación en `programar_viaje.dart` (y multiparada), la redirección en `cliente_shell.dart` y las banderas en `ActiveTripService` están **CONGELADOS**. Cualquier cambio debe pasar **`test/navegacion_viaje_test.dart`**, que garantiza que el usuario **no** es expulsado al Home tras confirmar. Ver `.cursor/rules/navegacion-creacion-viaje-critico.mdc`.

---

## Cómo desbloquear una zona

Escribir en el chat algo explícito, por ejemplo:

- **`Desbloqueo autorizado`** (navegación / diseño cliente)
- `desbloquea viaje en curso producción` / `puedes tocar cámara / AZUL / hero taxista`
- `autorizado: tocar finance.ts para …` (finanzas/backend)
- `Aprobado` tras el plan de la tarea concreta

---

*Documento vivo: actualizar solo con acuerdo del equipo.*