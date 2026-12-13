# Manual técnico — Admin RAI · Corporativo Compartido

**Versión 1.0 (piloto)** · Panel administración · Cloud Functions + Firestore

Manual para operaciones, finanzas y soporte RAI. **No** sustituye el contrato legal ni la configuración fiscal global.

---

## Principios operativos (alineados al código)

- **Asignación de conductor:** manual desde Admin (`adminAsignarChoferPlantilla`). **No** hay auto-asignación desde pool público al publicar (`corporativo_auto_asignacion.ts`).
- **Sustituto:** humano — respaldo en plantilla, scheduler de confirmación, o callable de sustituto urgente. Recogida perdida **no** reasigna solo.
- **Código período:** bloquea publicación si vencido / `pendienteCobro`. Renovación tras `adminValidarPagoCorporativo`.
- **e-CF:** v1.0 **fuera de la app**; acumulado y bauchés en plataforma.

---

## Sección 1 — Gestión de empresas

### 1.1 Crear una empresa corporativa

1. Panel **Admin** → **Empresas corporativas** (`admin_corporativo_empresas.dart`).
2. Crear documento en `empresas_corporativas/{empresaId}`:
   - `nombre`, `activa: true`
   - `encargadoUids`: lista de UIDs Firebase del encargado
   - `contratoActivo`, `contratoCorporativoAceptado`, versión de contrato
   - `facturacionCicloDias`, `formaPagoRai`, tarifa contratada si aplica
3. Habilitar encargado en app Cliente (mismo UID en `encargadoUids`).

### 1.2 Código de período (publicación de rutas)

- Campo `periodoActual` en la empresa: `codigoAcceso` (6 dígitos), `inicio`, `fin`, `montoTotalRd`, `viajesCount`.
- El encargado **dicta/comparte** el código según operación; el conductor lo valida en modo no informativo.
- **Vigencia:** `evaluarVigenciaCodigoCorporativo` — si expirado o deuda, **no publica** (`publicarViajeDesdePlantilla`).

**Renovar código:**

- Al **validar bauché** del período (`adminValidarPagoCorporativo`, acción `validar`).
- O marcar cuenta al día desde **Cuentas corporativas** (`admin_corporativo_cuentas.dart`).

### 1.3 Bloquear / desbloquear empresa que no paga

| Señal | Efecto |
|-------|--------|
| Período vencido con saldo | `pendienteCobro`, código `expirado`, liquidación archivada |
| Publicación | Falla con mensaje de código / pago pendiente |
| Desbloqueo | Validar pago o ajuste manual aprobado + nuevo período |

No eliminar viajes por impago sin proceso: usar validación de pago y arqueo en **Cuentas corporativas**.

---

## Sección 2 — Asignación de choferes

### 2.1 Pool corporativo

- Colección `choferes_corporativos/{uid}` — estado `aprobado` / `activo`.
- Panel **Choferes corporativo** (`admin_choferes_corporativo.dart`).

### 2.2 Asignar chofer fijo a una ruta

1. **Empresas** → plantillas (`admin_corporativo_plantillas.dart`).
2. Callable **`adminAsignarChoferPlantilla`** — por teléfono o UID, con opción `forzar` si choque de horario.
3. Firestore plantilla: `choferPreferidoUid`, nombre, teléfono, perfil asignado.

### 2.3 Chofer de respaldo

- Campo `choferRespaldoUid` en `plantillas_ruta`.
- `resolverChoferPublicacionCorporativo` usa preferido, luego respaldo si el preferido no es elegible.

### 2.4 Chofer cancela / no confirma

| Herramienta | Uso |
|-------------|-----|
| `choferConfirmarRutaCorporativa` | Chofer confirma el día |
| `scheduledCorporativoSustitutoChofer` | Si `politicaSustituto: auto` y no confirmó → cambia a respaldo |
| **Sustituto urgente** (callable Admin) | Asignación manual inmediata |
| **Recogida perdida** (`corporativo_recogida_perdida`) | Cancela viaje del día, alerta Admin; **coordinación humana** |

**No** prometer auto-pool al cliente.

---

## Sección 3 — Publicación de rutas

### 3.1 Scheduler automático

- **`scheduledCorporativoRutasFijas`**: cada **5 minutos** (America/Santo_Domingo).
- Por empresa activa + plantilla `activa` + `esFijo` + patrón del día + ventana `minutosPublicarAntes`.
- Llama **`publicarViajeDesdePlantilla`** → **`asignarChoferCorporativoFijo`** → refresh `chofer_operacion/{uid}`.

### 3.2 Publicación manual («Enviar ahora»)

- Callable **`encargadoPublicarRutaCorporativaAhora`** (encargado autenticado).
- Mismas validaciones que automático (contrato, código, chofer, GPS).

### 3.3 Fallos de publicación

Revisar en plantilla:

- `ultimoErrorPublicacion`
- `ultimoErrorPublicacionEn`

Causas frecuentes:

| Error | Acción Admin |
|-------|----------------|
| Sin chofer | Asignar plantilla |
| Código expirado | CxC / validar bauche |
| GPS pasajero/origen | Pedir corrección al encargado |
| Choque horario | Otro chofer o `forzar` con criterio |
| Empresa sin contrato | Activar contrato |

Trigger **`onCorporativoPlantillaRutaSinChoferAlert`** → alertas Admin.

---

## Sección 4 — Validación de pagos

### 4.1 Bauches subidos

- Subcolección `empresas_corporativas/{id}/pagos_reportados`.
- Estado inicial: **`pendiente_validacion`**.
- UI encargado: `CorporativoPagoService.enviarPagoConBauche`.

### 4.2 Aprobar o rechazar

1. **Admin** → **Cuentas corporativas** (`admin_corporativo_cuentas.dart`).
2. Callable **`adminValidarPagoCorporativo`**:
   - `accion`: `validar` | `rechazar`
   - `empresaId`, `pagoId`, `notaAdmin` opcional

**Al validar:**

- Liquidación vinculada → `estado: pagado`
- Período abierto → archiva, **nuevo código**, reset acumulado
- **`habilitarViajesCorporativosParaLiquidacionSemanal`** (chofer)

**SLA comunicado al cliente:** validación manual **&lt; 24 h hábiles**.

### 4.3 Renovar código tras pago

Automático en la transacción de validación. Verificar en empresa: `periodoActual.codigoAcceso`, `codigoVigente`, `estadoCodigo`.

---

## Sección 5 — Cuentas por cobrar

### 5.1 Períodos pendientes

- `periodoActual.pendienteCobro`
- Subcolección **`liquidaciones`** con `estado: pendiente_cobro` (cierre automático al vencer período con saldo)

### 5.2 Marcar empresa «al día»

1. Validar bauché **o** marcar pagado en cuentas con conciliación documentada.
2. Confirmar `montoTotalRd` / `viajesCount` en cero en período nuevo.
3. Archivar historial operativo tras pago (`archivarHistorialOperativoTrasPago`) si aplica.

### 5.3 Reporte para contabilidad

- Export / resumen desde herramientas corporativas del encargado (referencia interna).
- Admin: totales en **Cuentas corporativas** + `liquidaciones` + viajes `corporativoContabilizado`.
- **e-CF período:** proceso manual / externo v1.0 — registrar entrega al cliente en CRM.

---

## Monitoreo y alertas

| Trigger / job | Propósito |
|---------------|-----------|
| `scheduledCorporativoViajesSinFinalizar` | Viaje &gt; 6 h en curso |
| `corporativo_recogida_perdida` | Chofer no fue a recoger |
| `onViajeCorporativoOperacionRefresh` | Espejo `chofer_operacion` |

---

## Referencias de código (cerebro)

- Policy / coordinator (navegación chofer): `corporativo_compartido_policy.dart`, Fase 2 wiring.
- Contrato: `docs/CORPORATIVO_COMPARTIDO_CONTRATO.md`
- Piloto lab: `docs/CORPORATIVO_PILOTO_LAB_REFERENCIA.md`
- Encargado: `docs/MANUAL_EMPRESA_CORPORATIVO_COMPARTIDO.md`

---

## Checklist día 1 (nueva empresa piloto)

1. [ ] Empresa creada, contrato activo, encargado UID
2. [ ] Chofer corporativo aprobado y asignado a cada plantilla
3. [ ] Plantilla con GPS origen + pasajeros
4. [ ] Código período vigente
5. [ ] Prueba «Enviar ahora» → `chofer_operacion` + auto-abrir conductor
6. [ ] Encargado conoce bauche y SLA 24 h hábiles