# Manual del encargado — Corporativo Compartido RAI

**Versión 1.0 (piloto)** · República Dominicana · Actualizado para app Cliente → Centro Corporativo

Este manual explica cómo opera su empresa con **transporte recurrente de empleados** (rutas fijas, multiparada, conductor asignado por RAI).

---

## Antes de empezar (transparencia operativa)

- **RAI asigna un conductor fijo manualmente desde su panel.** Si el conductor no puede operar, **RAI coordina un sustituto humano**. **No hay asignación automática desde un pool público** de conductores en esta versión.
- **En esta versión 1.0 (piloto), la factura fiscal (e-CF) se genera fuera de la app.** RAI entrega el comprobante a la empresa por sus canales de soporte. **En la versión 1.1 estará integrada** en el flujo digital.
- **Los pagos de la empresa a RAI son por período de facturación** (semanal o mensual según contrato). La empresa sube el **bauche** de transferencia, depósito o cheque, y **RAI lo valida manualmente en menos de 24 horas hábiles**.

---

## Sección 1 — Registro y configuración inicial

### 1.1 Alta de la empresa (con RAI)

1. RAI crea su empresa en el sistema y activa el **contrato corporativo**.
2. Su cuenta de usuario queda habilitada como **encargado** (`encargadoUids` de la empresa).
3. En la app **RAI Cliente**, ingrese con el correo autorizado y abra **Corporativo RAI**.

### 1.2 Primera vez en la app

1. Si el contrato digital no está firmado, complete **Firmar contrato corporativo**.
2. Verifique el nombre de la empresa y el logo (RAI puede cargarlo o usted según acuerdo).
3. Cuando el contrato esté activo, verá las pestañas **Rutas**, **Historial** y **Cuenta**.

### 1.3 Datos fiscales (RNC, razón social, dirección)

- Los datos de facturación los registra **RAI en el contrato** y en el expediente de la empresa.
- Si debe corregir RNC o razón social, contacte a su ejecutivo RAI (no todos los campos son editables por el encargado en piloto).

### 1.4 Tarifas y comisión RAI

- La **tarifa por viaje** se calcula al guardar cada ruta (distancia, paradas, configuración B2B acordada).
- El **porcentaje de comisión de RAI** y condiciones comerciales los define el **contrato**, no el encargado en la app.
- Usted ve el **monto estimado** al crear o editar la plantilla; el acumulado real queda en **Cuenta** al cierre del período.

### 1.5 Período de facturación

- En el contrato se acuerda el ciclo (por ejemplo **15 o 30 días cobrables**).
- En **Cuenta** verá fecha de corte, monto acumulado y **código de verificación del período** (6 dígitos) que el conductor usa según el modo operativo acordado.

### 1.6 Empleados / pasajeros autorizados

1. Abra **Rutas** → seleccione o cree una plantilla.
2. En el editor, agregue cada pasajero con **nombre**, **destino** y **ubicación en mapa (GPS)**.
3. Solo los pasajeros **activos** en la plantilla entran al viaje del día.
4. Puede desactivar un pasajero sin borrar el historial (según opciones del editor).

### 1.7 Conductor fijo (solo lectura para usted)

- En la plantilla verá **«Conductor asignado por RAI»** o el perfil del chofer cuando RAI ya lo amarró.
- **Usted no asigna ni cambia el conductor** en la app. Solicite cambios a RAI.

---

## Sección 2 — Crear una ruta

### 2.1 Crear una plantilla (ruta fija)

1. **Rutas** → botón **Nueva ruta** (ícono + en la barra superior).
2. Complete:
   - **Nombre** de la ruta (ej. «Turno mañana — Zona norte»).
   - **Origen del grupo** (dirección + pin en mapa).
   - **Pasajeros** en orden de recogida/entrega (multiparada).
   - **Hora de recogida** del grupo.
   - **Recurrencia**: días de la semana, fecha de inicio de servicio, pausas/feriados si aplica.
3. **Guarde** la plantilla. El sistema recalcula distancia y tarifa automática.

### 2.2 Publicación automática vs manual

| Modo | Qué hace |
|------|----------|
| **Automática** (por defecto) | El sistema publica el viaje del día unos minutos antes de la hora configurada (típicamente ~90 min, según la ruta). |
| **Enviar ahora** | Usted fuerza la publicación inmediata (útil en pruebas o si el chofer debe ver la ruta ya). |

**Requisitos para publicar:**

- Contrato firmado y servicio activado por RAI.
- **Conductor asignado** en la plantilla.
- **Código de período vigente** (sin liquidación vencida sin pagar).
- Origen y pasajeros con **GPS válido**.

### 2.3 Si la publicación falla

- En la ficha de la ruta puede aparecer **último error de publicación** (ej. sin chofer, código expirado, GPS incompleto).
- Corrija lo que pueda (pasajeros, horario) y contacte a RAI para chofer o código.

### 2.4 Asignación de chofer (recordatorio)

- **Solo el Admin de RAI** asigna el conductor desde el panel de administración.
- Tras asignar, usted verá al chofer en la plantilla y en el **resumen de hoy**.

---

## Sección 3 — Seguimiento de la ruta

### 3.1 Resumen del día

- En la pestaña **Rutas** (panel **Resumen de hoy**) ve las plantillas que operan hoy, hora, chofer y alertas (feriado, sin chofer, etc.).

### 3.2 Ruta en progreso

- Cuando el viaje del día está publicado, puede abrir **Gestión de ruta** / historial del viaje según las opciones de su pantalla.
- Verá estado del viaje (publicado, en curso, completado) y datos de **abordaje** cuando el conductor confirme pasajeros (notificaciones push según configuración).

**Nota piloto:** el seguimiento GPS en tiempo real para el encargado puede ser limitado respecto a un mapa tipo Uber; el conductor opera con **Maps/Waze** en su app. Ante dudas, use **Historial** y contacte a RAI.

### 3.3 Ruta completada

- El viaje completado aparece en **Historial** con estado **completado**.
- El monto del viaje **suma al período actual** en **Cuenta** (si se cumplieron las reglas operativas del día).

### 3.4 Si el chofer no aparece

1. Verifique en la app que la ruta **sí se publicó** y tiene chofer asignado.
2. Llame al conductor por el teléfono mostrado en la tarjeta del chofer.
3. Si no hay solución, **contacte a RAI de inmediato** (contingencia operativa). RAI puede coordinar sustituto o transporte alternativo; **no hay cambio automático de chofer** sin intervención de RAI.

---

## Sección 4 — Pagos y facturación

### 4.1 Acumulado por período

- Cada viaje completado y contabilizado **aumenta el monto del período** (`periodoActual`).
- El ciclo es **semanal o mensual según su contrato** (días cobrables configurados en la empresa).

### 4.2 Ver cuánto debe pagar

1. Pestaña **Cuenta**.
2. Revise **monto acumulado**, **viajes del período**, fecha de corte y código vigente.

### 4.3 Subir el bauché (comprobante de pago)

1. En **Cuenta**, abra **Registrar pago** / hoja de pago corporativo.
2. Elija método: **transferencia**, **depósito**, **cheque** o **efectivo** (según acuerdo).
3. Indique **monto** y suba la **foto del bauché** o comprobante.
4. Envíe. El estado quedará **«Bauche enviado · pendiente RAI»**.

> **Los pagos de la empresa a RAI son por período de facturación (semanal o mensual según contrato). La empresa sube el bauché de transferencia/depósito/cheque, y RAI lo valida manualmente en menos de 24 horas hábiles.**

### 4.4 Saber si RAI validó el pago

- En la lista de pagos reportados verá **Validado por RAI** o **Rechazado — revisa con tu ejecutivo**.
- Tras validación, RAI **renueva el código del período** para que sigan publicándose rutas.

### 4.5 Resumen / export para su contabilidad

- Use **Exportar resumen** / PDF o HTML de cuenta (según botones en **Cuenta**).
- Es un **resumen operativo** del acumulado corporativo; la **e-CF del período** en v1.0 la entrega RAI **fuera de la app** (ver aviso al inicio de este manual).

---

## Sección 5 — Preguntas frecuentes (FAQ)

### ¿Qué pasa si se me olvida subir el bauché?

El período puede quedar **pendiente de cobro** y el **código de verificación expira**. **No se publicarán nuevas rutas** hasta que RAI valide el pago o acuerde una excepción. Suba el bauché cuanto antes.

### ¿Puedo agregar pasajeros a último momento?

Sí, **edite la plantilla** y guarde **antes** de la publicación del día. Si el viaje ya se publicó, contacte a RAI; el sistema puede sincronizar cambios según la ventana operativa.

### ¿Cómo cambio el chofer asignado?

**Solicítelo a RAI.** El encargado no cambia el conductor en la app. RAI actualiza la plantilla y, si hace falta, asigna **chofer de respaldo**.

### ¿Qué pasa si la empresa no tiene código de período vigente?

Significa **pago pendiente** o período vencido sin renovar. Debe **pagar y subir bauché** para que RAI valide y emita un **código nuevo**. Hasta entonces la publicación automática o «Enviar ahora» puede **bloquearse**.

### ¿Cómo contacto soporte de RAI?

- Ejecutivo comercial / finanzas asignado a su contrato.
- Desde la app, use **Chat con RAI** o los canales indicados en su contrato (teléfono, correo).
- Urgencias operativas (chofer no llegó): prioridad P2 según SLA corporativo.

---

## Ayuda en la app

- Toque **¿Cómo usar?** (ícono de ayuda) en la barra superior de **Corporativo RAI**.
- En **Resumen de hoy**, use el banner **«¿Primera vez usando Corporativo? Ver guía rápida →»**.

---

## Documentos relacionados

- `docs/CORPORATIVO_COMPARTIDO_CONTRATO.md` — reglas técnicas del módulo.
- `docs/RAI_CORPORATIVO_MODELO_NEGOCIO.md` — modelo de negocio y actores.