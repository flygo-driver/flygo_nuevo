# Módulo INTRANT — NT 001-2021 (RAI Driver / flygo_nuevo)

Manual de operación y referencia técnica para auditorías, administración y desarrollo.

**Proyecto Firebase:** `flygo-rd`  
**Región Cloud Functions:** `us-central1`  
**Última actualización documental:** implementación flexible con feature flag `intrantBloqueoActivo`.

---

## 1. Introducción

### Qué es la Resolución NT 001-2021 (INTRANT)

La **Norma Técnica NT 001-2021** del **Instituto Nacional de Tránsito y Transporte Terrestre (INTRANT)** de la República Dominicana establece requisitos para plataformas de transporte con conductores bajo modalidades reguladas (incluido el transporte remunerado de personas vía aplicaciones). En la práctica regulatoria, las plataformas deben poder demostrar, entre otros aspectos:

- Identificación y habilitación del conductor (carné / expediente).
- Vinculación conductor–vehículo y documentación asociada.
- Verificación de identidad (cesión de cuenta / uso no delegado de la cuenta).
- Transparencia tarifaria y canal de reclamación al usuario.
- Capacidad de generar registros (padrón / trazabilidad) ante fiscalización.

Este documento describe **cómo RAI Driver materializa esas obligaciones en software**, sin sustituir asesoría legal ni la interpretación oficial del INTRANT.

### Por qué RAI Driver implementa este módulo

RAI Driver opera como plataforma de intermediación entre pasajeros y conductores (taxistas). El módulo INTRANT permite:

1. **Recopilar y conservar** el expediente digital del conductor en Firestore y Storage.
2. **Validar** administrativamente el cumplimiento antes de marcar `intrantCumple: true`.
3. **Controlar el acceso al pool** de viajes según política de producto (modo flexible o bloqueante).
4. **Dejar huella en cada viaje completado** (`intrantSnapshot`) para auditoría posterior.
5. **Exportar padrón** en CSV para reportes institucionales.

El diseño prioriza **no mezclar** INTRANT con el flujo legacy de documentos (`docsEstado` / `RevisionDocumentosAdmin`), que sigue siendo independiente.

---

## 2. Arquitectura del módulo

### 2.1 Cloud Functions (10 funciones)

Export central: `functions/src/index.ts` → `functions/src/intrant/index.ts`

| # | Nombre desplegado | Tipo | Archivo | Rol |
|---|-------------------|------|---------|-----|
| 1 | `getIntrantConfig` | Callable | `functions/src/intrant/configIntrant.ts` | Lee configuración global (`intrantBloqueoActivo`). Cualquier usuario autenticado. |
| 2 | `setIntrantBloqueoActivo` | Callable | `functions/src/intrant/configIntrant.ts` | Activa/desactiva bloqueo global. Solo admin. |
| 3 | `subirArchivoIntrantSeguro` | Callable | `functions/src/intrant/subirArchivoIntrantSeguro.ts` | Sube imagen JPEG a Storage y fusiona URL en `usuarios/{uid}`. Solo taxista/driver. |
| 4 | `guardarDatosIntrantTaxista` | Callable | `functions/src/intrant/guardarDatosIntrantTaxista.ts` | Persiste metadatos escritos (carné, documentos, vehículo) sin elevar privilegios. |
| 5 | `verificarIdentidadTaxista` | Callable | `functions/src/intrant/verificarIdentidadTaxista.ts` | Envía cesión de cuenta a `pendiente_aprobacion` (compara nombre declarado vs perfil). |
| 6 | `solicitarRevisionIntrant` | Callable | `functions/src/intrant/solicitarRevisionIntrant.ts` | Pasa expediente a cola admin: `intrantEstadoRevision: en_revision`. |
| 7 | `aprobarVerificacionIdentidad` | Callable | `functions/src/intrant/aprobarVerificacionIdentidad.ts` | Admin aprueba/rechaza identidad (`intrantCesionCuenta`). |
| 8 | `validarConductorIntrant` | Callable | `functions/src/intrant/validarConductorIntrant.ts` | Admin ejecuta reglas de `intrant_validacion.ts` → `intrantCumple`. |
| 9 | `generarPadronIntrant` | Callable | `functions/src/intrant/generarPadronIntrant.ts` | Genera CSV en Storage + doc en historial. Solo admin. |
| 10 | `onViajeCompletadoIntrantSnapshot` | Trigger Firestore | `functions/src/intrant/snapshotViajeIntrant.ts` | Al completar viaje, escribe `viajes/{id}.intrantSnapshot` (idempotente). |

**Soporte compartido:**

- `functions/src/intrant/tipos.ts` — tipos y constantes (`INTRANT_CANAL_RECLAMACION`, etc.).
- `functions/src/intrant/intrant_validacion.ts` — reglas de negocio de cumplimiento.
- `functions/src/intrant/intrant_admin_auth.ts` — `assertAdmin` / `assertTaxista` (mismo patrón de rol que otros callables admin).

**Parámetros callable relevantes (auditoría):**

| Callable | Parámetros |
|----------|------------|
| `validarConductorIntrant` | `taxistaUid` |
| `aprobarVerificacionIdentidad` | `taxistaUid`, `aprobar` (bool), `motivoRechazo` (opcional si rechaza) |
| `setIntrantBloqueoActivo` | `intrantBloqueoActivo` (bool) |
| `generarPadronIntrant` | `periodo` (opcional, regex `^\d{4}-Q[1-4]$`), `soloCumplen` (opcional, default true) |
| `subirArchivoIntrantSeguro` | `tipo`, `imageBase64` |
| `verificarIdentidadTaxista` | `nombreDeclaradoCedula` |

### 2.2 Campos en `usuarios/{uid}`

| Campo | Tipo | Quién escribe | Descripción |
|-------|------|---------------|-------------|
| `intrantCarnet` | map | Taxista (CF / rules limitadas) | `numero`, `fechaEmision`, `fechaVencimiento`, `estado`, `urlArchivo` |
| `intrantDocumentos` | map | Taxista | `cedula` (URL), `licencia`, `antecedentesPenales`, `antidoping` |
| `intrantVehiculo` | map | Taxista | `placa`, `chasis`, `marca`, `modelo`, `seguro`, etc. |
| `intrantCesionCuenta` | map | Taxista + admin (identidad) | `selfieUrl`, `cedulaUrl`, `nombreDeclaradoCedula`, `estado`, `verificado`, `metodo`, `fechaVerificacion` |
| `intrantEstadoRevision` | string | Taxista / CF / admin | Estado del flujo INTRANT (ver §6) |
| `intrantCumple` | boolean | Solo admin vía `validarConductorIntrant` | Flag de cumplimiento para pool y banners |
| `intrantCumpleErrores` | array | CF validación | Detalle si no cumple |
| `intrantValidadoEn` | timestamp | CF validación | Última validación admin |
| `intrantSolicitudRevisionEn` | timestamp | `solicitarRevisionIntrant` | Cuándo pidió revisión |

**Nota:** Los campos legacy `docsEstado`, `documentosCompletos`, `puedeRecibirViajes` **no** sustituyen a `intrantCumple`.

### 2.3 Colecciones y configuración

| Ruta | Descripción |
|------|-------------|
| `config/intrant` | Feature flag y metadatos globales |
| `intrant_padrones_historial/{id}` | Historial de padrones generados (solo lectura admin en cliente; escritura solo Admin SDK en CF) |
| Storage `intrant_taxista/{uid}/…` | Archivos subidos por conductores |
| Storage `intrant_padrones/padron_{periodo}_{timestamp}.csv` | CSV de padrón |

#### Documento `config/intrant`

| Campo | Default (seed) | Uso |
|-------|----------------|-----|
| `intrantBloqueoActivo` | `false` | Si `true`, pool taxista deshabilita «Aceptar» si `!intrantCumple` |
| `intrantFechaActivacion` | `null` | Timestamp al activar bloqueo |
| `nota` | texto informativo | Solo documentación operativa en seed |
| `updatedAt` | server timestamp | Mantenimiento |

Seed: `scripts/seed-intrant-config.mjs`

### 2.4 Reglas Firestore (fragmentos INTRANT)

Archivo: `firestore.rules`

- Helpers: `intrantCumpleIntocable()`, `intrantCesionSinEscaladaAdmin()`, `intrantEstadoRevisionSinAprobacionCliente()`.
- `usuarios/{uid}`: `allow update` adicional para maps INTRANT (taxista no puede auto-aprobar `intrantCumple` ni identidad admin).
- `match /config/intrant` — read autenticados; write admin (también excluido del write genérico en `config/{docId}`).
- `match /intrant_padrones_historial/{id}` — read admin; write false (solo CF).

### 2.5 Cliente Flutter (taxista)

| Archivo | Rol |
|---------|-----|
| `lib/servicios/intrant_taxista_service.dart` | Callables y stream `config/intrant` |
| `lib/pantallas/taxista/cumplimiento_intrant_screen.dart` | UI expediente |
| `lib/widgets/taxista/intrant_bloqueo_banner.dart` | Banner amarillo/rojo en pool |
| `lib/pantallas/taxista/viaje_disponible.dart` | Hook mínimo: banner + bloqueo botón Aceptar |

Acceso a cumplimiento: desde el banner en el pool (no requiere cambios en `entry_taxista.dart`).

### 2.6 Cliente Flutter (admin)

| Archivo | Rol |
|---------|-----|
| `lib/pantallas/admin/admin_intrant_panel.dart` | Panel 4 pestañas |
| `lib/servicios/admin_intrant_service.dart` | Wrappers callables admin |
| `lib/widgets/admin/intrant_expediente_dialog.dart` | Detalle expediente |
| `lib/widgets/admin_drawer.dart` | Entrada «Cumplimiento INTRANT» (sección CONDUCTORES) |

---

## 3. Flujo del taxista (app)

1. **Pool de viajes** (`viaje_disponible.dart`): si `intrantCumple !== true`, puede ver banner (amarillo o rojo según flag). Toca el banner → `CumplimientoIntrantScreen`.
2. **Datos escritos:** completa número de carné, vencimiento, licencia, placa, chasis, póliza → **Guardar datos escritos** → `guardarDatosIntrantTaxista`.
3. **Fotos:** por cada tipo, cámara → `subirArchivoIntrantSeguro` con tipos:
   - `carnet_intrant`, `cedula`, `licencia`, `antecedentes`, `antidoping`, `seguro_vehiculo`, `selfie_identidad`, `cedula_identidad`
4. **Identidad:** tras selfie + cédula + nombre → **Enviar verificación de identidad** → `verificarIdentidadTaxista` → `intrantCesionCuenta.estado = pendiente_aprobacion`.
5. **Cola admin:** cuando todo está cargado → **Solicitar revisión administrativa** → `solicitarRevisionIntrant` → `intrantEstadoRevision = en_revision`.
6. **Espera:** admin aprueba identidad (pestaña 2) y valida expediente (pestaña 1). Cuando `validarConductorIntrant` devuelve cumple → `intrantCumple: true` → sin banner y puede aceptar viajes incluso con bloqueo activo.

**Requisitos de validación automática** (resumen — `intrant_validacion.ts`):

- Carné vigente (número, URL, vencimiento no pasado, estado no `vencido`).
- Documentos: cédula URL, licencia número+URL, antecedentes URL, antidoping URL+resultado.
- Vehículo: placa, chasis, seguro póliza+URL.
- Identidad: `verificado === true` y `estado === aprobado` en `intrantCesionCuenta`.

---

## 4. Flujo del admin (panel)

**Ruta UI:** Drawer → **CONDUCTORES** → **Cumplimiento INTRANT** → `AdminIntrantPanel`.

### Pestaña 1 — Expedientes pendientes

- **Query:** `usuarios` where `intrantEstadoRevision == en_revision` and `rol == taxista`.
- **UI:** badge «En revisión administrativa».
- **Acciones:** Ver expediente (`IntrantExpedienteDialog`), Validar INTRANT (`validarConductorIntrant` con confirmación).

### Pestaña 2 — Verificación de identidad

- **Query:** `intrantCesionCuenta.estado == pendiente_aprobacion` (filtro taxista en cliente).
- **Acciones:** Aprobar / Rechazar → `aprobarVerificacionIdentidad`.
- Muestra miniaturas `selfieUrl` y `cedulaUrl`.

### Pestaña 3 — Configuración de bloqueo

- **Stream:** `config/intrant`.
- Switch `intrantBloqueoActivo` con diálogo de confirmación → `setIntrantBloqueoActivo`.
- Muestra `intrantFechaActivacion` si existe.

### Pestaña 4 — Padrón INTRANT

- Input período `YYYY-Q1..Q4`.
- **Generar padrón** → `generarPadronIntrant`.
- Lista últimos **10** docs de `intrant_padrones_historial` ordenados por `createdAt` desc.

**Importante:** `RevisionDocumentosAdmin` (`docsEstado`) **no** gestiona INTRANT; no debe usarse para este flujo.

---

## 5. Feature flag `intrantBloqueoActivo`

### Modo flexible (default)

| `intrantBloqueoActivo` | `intrantCumple` | Banner pool | Botón «Aceptar» |
|------------------------|-----------------|-------------|-----------------|
| `false` | `false` / ausente | Amarillo informativo | Habilitado |
| `false` | `true` | Ninguno | Habilitado |
| `true` | `false` / ausente | Rojo | Deshabilitado («INTRANT requerido») |
| `true` | `true` | Ninguno | Habilitado |

Lectura en app taxista: stream directo a `config/intrant` en pool; pantalla cumplimiento puede usar `getIntrantConfig`.

### Cómo activarlo

1. **Panel admin** → pestaña Bloqueo → switch (con confirmación).
2. **Callable:** `setIntrantBloqueoActivo({ intrantBloqueoActivo: true })` como usuario admin.
3. **Consola Firestore:** documento `config/intrant` (menos recomendado si se quiere auditoría vía CF).

### Cuándo activarlo (recomendación operativa)

- **Fase lanzamiento / primeros conductores:** mantener `false` para no frenar onboarding; banner amarillo educa.
- **Antes de inspección INTRANT o pico operativo regulado:** pasar a `true` cuando la mayoría tenga expediente o exista proceso de soporte para completarlo.
- Comunicar a conductores con anticipación; usar pestañas 1–2 para vaciar colas de `en_revision` y identidad pendiente.

---

## 6. Estados del taxista

### `intrantEstadoRevision` (documento usuario)

| Valor | Origen | Significado |
|-------|--------|-------------|
| *(ausente / vacío)* | Inicial | Aún no ha iniciado revisión formal INTRANT |
| `pendiente_aprobacion` | `verificarIdentidadTaxista` | Identidad enviada; espera admin (también coincide con fase identidad) |
| `en_revision` | `solicitarRevisionIntrant` | Expediente completo en cola admin (pestaña 1) |
| `identidad_aprobada` | `aprobarVerificacionIdentidad` (aprobar) | Identidad OK; puede faltar validación final |
| `identidad_rechazada` | `aprobarVerificacionIdentidad` (rechazar) | Debe reenviar selfie/cédula |
| `aprobado` | `validarConductorIntrant` si cumple | Expediente validado (`intrantCumple: true`) |
| `incompleto` | `validarConductorIntrant` si no cumple | Faltan requisitos; ver `intrantCumpleErrores` |

### `intrantCesionCuenta.estado`

| Valor | Significado |
|-------|-------------|
| `pendiente_aprobacion` | Selfie/cédula cargadas; espera admin |
| `aprobado` | Admin aprobó identidad |
| `rechazado` | Admin rechazó; ver `motivoRechazo` si existe |

### `intrantCarnet.estado` (opcional en UI)

| Valor | Uso en validación |
|-------|-----------------|
| `vigente` / `pendiente` | Aceptado si hay número, URL y vencimiento válido |
| `vencido` | No cumple |

### Flag resumen

| Campo | Valor | Efecto producto |
|-------|-------|-----------------|
| `intrantCumple` | `true` | Sin banner; acepta viajes aunque bloqueo global activo |
| `intrantCumple` | `false` / ausente | Sujeto a banner y posible bloqueo de aceptar |

---

## 7. Padrón INTRANT

### Generación

Callable: `generarPadronIntrant` (`functions/src/intrant/generarPadronIntrant.ts`)

1. Valida `periodo` con regex `^\d{4}-Q[1-4]$` (si vacío, usa trimestre calendario actual).
2. Consulta hasta 2000 usuarios `rol in [taxista, driver]`.
3. Por defecto `soloCumplen !== false` → solo filas con `intrantCumple === true`.
4. Escribe CSV y sube a Storage.
5. Crea documento en `intrant_padrones_historial`.
6. Devuelve `downloadUrl` (firmada ~1 h), `storagePath`, `filas`, `historialId`, `periodo`.

### Columnas del CSV

| Columna | Contenido |
|---------|-----------|
| `uid` | ID documento usuario |
| `nombre` | Nombre conductor |
| `telefono` | Teléfono |
| `carnet_numero` | `intrantCarnet.numero` |
| `placa` | `intrantVehiculo.placa` |
| `intrant_cumple` | `true` / `false` |
| `estado_revision` | `intrantEstadoRevision` |

### Almacenamiento

| Ubicación | Patrón |
|-----------|--------|
| Storage | `intrant_padrones/padron_{periodo}_{timestamp}.csv` |
| Firestore historial | `intrant_padrones_historial/{autoId}` |

Campos historial: `periodo`, `storagePath`, `downloadUrl`, `filas`, `createdAt`, `adminUid`.

---

## 8. Trazabilidad del viaje

### Trigger

`onViajeCompletadoIntrantSnapshot` — `viajes/{viajeId}` onUpdate, cuando el viaje **transiciona** a completado (`completado === true` o estado `completado` / `finalizado`).

### Campo en viaje: `intrantSnapshot`

Escrito **una sola vez** (idempotente si ya existe objeto `intrantSnapshot`).

| Subcampo | Origen |
|----------|--------|
| `carnetNumero` | `usuarios/{taxista}.intrantCarnet.numero` |
| `vehiculoPlaca` | `usuarios/{taxista}.intrantVehiculo.placa` |
| `tarifaTransparente` | `base`, `distancia`, `tiempo`, `total` desde `extras.cotizacionDesglose` / `precio` |
| `canalReclamacion` | Constante `soporte@rai.do` (`INTRANT_CANAL_RECLAMACION` en `tipos.ts`) |
| `generadoEn` | Server timestamp |

### Uso en auditorías

- Demostrar qué conductor (carné/placa) operó el viaje y bajo qué desglose tarifario al momento de cierre.
- El canal de reclamación queda fijado en el registro del viaje, no solo en marketing.
- Complementa facturación DGII y billetera (módulos separados; no modificados por INTRANT).

---

## 9. Índices Firestore

Los índices INTRANT están **versionados** en `firestore.indexes.json` del repositorio (desplegados en `flygo-rd`).

**Nota sobre índices de un solo campo:** Firebase rechaza índices de un solo campo en el array `indexes[]` (respuesta **HTTP 400**: *"this index is not necessary, configure using single field index controls"*). Esos casos deben declararse en **`fieldOverrides[]`**. El deploy inicial de INTRANT falló por intentar los tres en `indexes[]`; se corrigió separando compuestos vs. un campo.

**Comportamiento del deploy:** El comando `firebase deploy --only firestore:indexes` es **idempotente**: si un índice ya existe en la consola, Firebase lo **reconcilia** sin duplicar entradas dañinas. El **índice compuesto** nuevo puede mostrarse como **Building** y pasar a **Enabled** en aproximadamente **1–5 minutos** (a veces más). Los `fieldOverrides` suelen aplicarse casi de inmediato.

**Aviso «81 indexes not present»:** El deploy **no borra** índices que ya existen en la consola pero no están en `firestore.indexes.json`. Es normal ver un mensaje del estilo *"there are N indexes defined in your project that are not present in your firestore indexes file"*. Para alinear la consola eliminando índices huérfanos, solo si lo decides explícitamente:

```powershell
firebase deploy --only firestore:indexes --project flygo-rd --force
```

Usar `--force` **con precaución**: puede eliminar índices que otras queries del proyecto aún necesiten.

### Índices compuestos (`indexes[]`)

| Colección | Campos | Query / pantalla |
|-----------|--------|------------------|
| `usuarios` | `intrantEstadoRevision` ASC + `rol` ASC | `AdminIntrantPanel` pestaña 1 — expedientes `en_revision` y `rol == taxista` |

Ubicación en repo: tras el índice `girasAbusoBloqueado` / `girasAbusoBloqueadoEn`, antes de `liquidaciones_semanales`.

### Índices de un solo campo (`fieldOverrides[]`)

| Colección | Campo | Orden | Query / pantalla |
|-----------|-------|-------|------------------|
| `usuarios` | `intrantCesionCuenta.estado` | ASC | Pestaña 2 — `where('intrantCesionCuenta.estado', isEqualTo: 'pendiente_aprobacion')` |
| `intrant_padrones_historial` | `createdAt` | DESC | Pestaña 4 — `orderBy('createdAt', descending: true).limit(10)` |

### Cómo recrear / desplegar

```powershell
cd C:\dev\flygo_nuevo
firebase deploy --only firestore:indexes --project flygo-rd --non-interactive
```

Si falla una pestaña del panel admin y la consola del navegador muestra «Create index», comparar con las tablas de arriba; normalmente ya debería estar cubierto tras el deploy.

Fragmento de referencia (estado actual en repo):

```json
{
  "indexes": [
    {
      "collectionGroup": "usuarios",
      "queryScope": "COLLECTION",
      "fields": [
        { "fieldPath": "intrantEstadoRevision", "order": "ASCENDING" },
        { "fieldPath": "rol", "order": "ASCENDING" }
      ]
    }
  ],
  "fieldOverrides": [
    {
      "collectionGroup": "usuarios",
      "fieldPath": "intrantCesionCuenta.estado",
      "indexes": [{ "order": "ASCENDING", "queryScope": "COLLECTION" }]
    },
    {
      "collectionGroup": "intrant_padrones_historial",
      "fieldPath": "createdAt",
      "indexes": [{ "order": "DESCENDING", "queryScope": "COLLECTION" }]
    }
  ]
}
```

---

## 10. Comandos de deploy y seed

### Compilar Functions

```powershell
cd C:\dev\flygo_nuevo\functions
npm run build
```

### Seed `config/intrant` (manual, no automático)

```powershell
gcloud auth application-default login
gcloud config set project flygo-rd
cd C:\dev\flygo_nuevo
node scripts/seed-intrant-config.mjs
```

Opcional: `$env:FIREBASE_PROJECT_ID="flygo-rd"`

### Desplegar reglas Firestore

```powershell
cd C:\dev\flygo_nuevo
firebase deploy --only firestore:rules --project flygo-rd
```

### Desplegar todas las Functions INTRANT

```powershell
cd C:\dev\flygo_nuevo
firebase deploy --only functions:getIntrantConfig,functions:setIntrantBloqueoActivo,functions:subirArchivoIntrantSeguro,functions:guardarDatosIntrantTaxista,functions:verificarIdentidadTaxista,functions:solicitarRevisionIntrant,functions:aprobarVerificacionIdentidad,functions:validarConductorIntrant,functions:generarPadronIntrant,functions:onViajeCompletadoIntrantSnapshot --project flygo-rd
```

### Desplegar solo padrón actualizado (ejemplo incremental)

```powershell
firebase deploy --only functions:generarPadronIntrant,firestore:rules --project flygo-rd
```

### Tests unitarios validación (local)

```powershell
cd C:\dev\flygo_nuevo\functions
npm run build
node --test test/intrant_validacion.test.mjs
```

### Análisis Flutter (módulos INTRANT)

```powershell
cd C:\dev\flygo_nuevo
flutter analyze lib/servicios/intrant_taxista_service.dart lib/servicios/admin_intrant_service.dart lib/pantallas/taxista/cumplimiento_intrant_screen.dart lib/pantallas/admin/admin_intrant_panel.dart lib/widgets/taxista/intrant_bloqueo_banner.dart lib/widgets/admin/intrant_expediente_dialog.dart
```

---

## 11. Gap conocido (Fase 2)

| Área | Estado actual | Riesgo |
|------|---------------|--------|
| Pool taxista (`viaje_disponible.dart`) | Bloqueo UI + banner según flag y `intrantCumple` | Cubierto |
| Detalle viaje taxista (`detalle_viaje.dart`) | **Sin** gate INTRANT | Conductor podría intentar aceptar por otra ruta UI si existiera |
| Claim / asignación en servidor | **Sin** validación INTRANT en CF de claim de viaje | Aceptación podría no reflejarse solo en cliente |

**Fase 2 recomendada:** validación server-side al reclamar/aceptar viaje (Cloud Function o reglas de negocio en repo de viajes) alineada con `readIntrantConfig()` + `evaluarCumplimientoIntrant` o al menos `intrantCumple` cuando `intrantBloqueoActivo === true`.

---

## 12. Checklist de cumplimiento INTRANT

### Implementado (RAI Driver — módulo INTRANT)

- [x] Expediente digital conductor (carné, documentos, vehículo, identidad).
- [x] Subida segura de archivos vía Admin SDK (`subirArchivoIntrantSeguro`).
- [x] Verificación de identidad (selfie + cédula) con aprobación admin.
- [x] Cola de revisión administrativa (`en_revision`) y validación (`validarConductorIntrant`).
- [x] Flag de cumplimiento `intrantCumple` inmutable por cliente (rules + CF).
- [x] Feature flag flexible `intrantBloqueoActivo` con UX pool (banner + bloqueo aceptar).
- [x] Panel admin dedicado (4 pestañas), separado de `docsEstado`.
- [x] Snapshot por viaje completado (`intrantSnapshot`) con tarifa y canal de reclamación.
- [x] Generación de padrón CSV + historial `intrant_padrones_historial`.
- [x] Reglas Firestore y seed documentado para `config/intrant`.
- [x] Tests de validación (`functions/test/intrant_validacion.test.mjs`).

### Pendiente / futuro (no bloquea documentación ni operación flexible)

- [ ] Bloqueo server-side al aceptar viaje (Fase 2).
- [ ] Gate INTRANT en `detalle_viaje.dart` u otras entradas al pool.
- [ ] Índices versionados en `firestore.indexes.json` (hoy vía enlace consola).
- [ ] Retención/archivado formal de Storage (políticas de lifecycle) para auditoría a largo plazo.
- [ ] Integración reportes INTRANT con panel fiscal DGII (módulos congelados; solo lectura cruzada).
- [ ] Notificaciones push al taxista cuando identidad/expediente es aprobado o rechazado.
- [ ] Alineación legal puntual con checklist oficial INTRANT (revisión abogado/regulador externo).

---

## Referencia rápida de archivos

```
functions/src/intrant/
  tipos.ts
  intrant_validacion.ts
  intrant_admin_auth.ts
  configIntrant.ts
  subirArchivoIntrantSeguro.ts
  guardarDatosIntrantTaxista.ts
  verificarIdentidadTaxista.ts
  solicitarRevisionIntrant.ts
  aprobarVerificacionIdentidad.ts
  validarConductorIntrant.ts
  generarPadronIntrant.ts
  snapshotViajeIntrant.ts
  index.ts

lib/servicios/intrant_taxista_service.dart
lib/servicios/admin_intrant_service.dart
lib/pantallas/taxista/cumplimiento_intrant_screen.dart
lib/pantallas/admin/admin_intrant_panel.dart
lib/widgets/taxista/intrant_bloqueo_banner.dart
lib/widgets/admin/intrant_expediente_dialog.dart

scripts/seed-intrant-config.mjs
firestore.rules (helpers + config/intrant + intrant_padrones_historial)
docs/INTRANT_NT001_2021.md (este documento)
```

---

*Este manual describe el comportamiento del código en el repositorio `flygo_nuevo`. Ante discrepancia, prevalece el código y las reglas desplegadas en `flygo-rd`.*