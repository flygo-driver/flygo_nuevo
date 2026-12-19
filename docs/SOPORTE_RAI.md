# Soporte in-app — RAI Driver

## Canales (fuente única)

Definidos en `lib/config/soporte_config.dart`:

| Canal | Valor |
|--------|--------|
| WhatsApp (wa.me) | `soporteWhatsAppE164` — `18293792133` |
| Teléfono | `soporteTelefonoUri` — `+18293792133` |
| Email | `soporteEmail` — `ventasopenask@gmail.com` (TODO: `soporte@rai.do`) |

Lógica de lanzamiento: `lib/servicios/soporte_service.dart`.

Pantalla principal: `lib/pantallas/comun/soporte_screen.dart` (`SoporteScreen`).

**Legacy:** `lib/pantallas/comun/soporte.dart` (`Soporte`) y ruta `/soporte` en `main.dart` siguen activos hasta unificación (Fase 2).

## Horarios y SLA

- **Horario:** L-V 8:00 AM - 8:00 PM, S 9:00 AM - 2:00 PM (`horarioAtencion`).
- **SLA:** Respuesta en menos de 1 hora en horario laboral (`tiempoRespuesta`).

## Escalamiento

1. **L1 — App / soporte in-app:** WhatsApp, correo o llamada desde `SoporteScreen`. Mensaje incluye UID, rol y descripción del problema.
2. **L2 — Operaciones:** Reproducir en Firebase (usuario, viaje), reembolsos operativos, bloqueos de cuenta según política.
3. **L3 — Desarrollo / admin:** Bugs, reglas Firestore, Cloud Functions, pagos AZUL, fiscal — ticket con IDs y capturas.

## Scripts de conversación (L1)

**Apertura (WhatsApp):**

> Hola, gracias por escribir a RAI Driver. Veo tu UID y rol en el mensaje. ¿Puedes confirmar si el problema sigue ocurriendo ahora?

**Datos que pedir si faltan:**

> ¿Fecha y hora aproximada? ¿Algún mensaje de error en pantalla? Si es un viaje, el ID si lo tienes.

**Cierre:**

> Registramos tu caso. En horario laboral respondemos en menos de 1 hora. Si es urgente en ruta, indica «URGENTE» y mantén la app abierta.

## FAQs (resumen)

Contenido completo en `SoporteScreen` (ExpansionTile), secciones **Cliente** y **Conductor**.

### Cliente

- Pedir viaje: Inicio → servicio → origen/destino → confirmar.
- Pago: efectivo u opciones del viaje; tarjeta en Mis pagos.
- Viaje activo: overlay automático de viaje en curso.

### Conductor

- Aceptar viajes: disponibilidad + pool en Inicio.
- Documentos / INTRANT: Cuenta y banner en pool.
- Pagos / comisiones: Cuenta → pagos y billetera.

## Prueba en dispositivo

1. **Cliente:** Cuenta → Soporte y ayuda (o FAB en Inicio) → WhatsApp / Email / Llamar / FAQs.
2. **Conductor:** Cuenta → Ayuda → Soporte y ayuda → mismo flujo.
3. Verificar que WhatsApp incluye **UID**, **rol** y texto del campo de problema.

## Cambio de correo corporativo

Cuando `rai.do` esté listo, actualizar **solo** `SoporteConfig.soporteEmail` en `soporte_config.dart`.