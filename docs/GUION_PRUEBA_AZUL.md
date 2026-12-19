# Guion de prueba — Pago con tarjeta AZUL Sandbox — RAI Driver

**OPEN ASK SERVICE, S.R.L.** · Marca: **RAI DRIVER** · RNC 1-32-01176-7  
**Validación E-Commerce** · Servicios Digitales Popular (AZUL) · Entorno **sandbox**  
**Fecha del documento:** 19 de diciembre de 2026

---

## 1. Credenciales de prueba (app móvil)

| Campo | Valor |
|--------|--------|
| **Correo** | `ventasopenask+azulvalidacion@gmail.com` |
| **Contraseña** | `Azul2026prueba` |
| **Perfil en app** | **Pasajero** (no Conductor) |
| **Entrada** | **Entrá con correo** (no SMS ni Google) |

La cuenta está preconfigurada en servidor (términos y perfil mínimo). No es necesario registrarse ni completar datos adicionales para esta prueba.

**Web y políticas:** https://flygo-rd.web.app/

---

## 2. Pasos para probar AZUL Sandbox

| Paso | Acción |
|:---:|--------|
| **1** | Abrir **RAI DRIVER** → pestaña **Pasajero** → **Entrá con correo** → ingresar credenciales → **Continuar**. |
| **2** | **Inicio** → **Ahora** → indicar **origen** y **destino** → esperar **cotización**. |
| **3** | **IMPORTANTE:** en el resumen del viaje, método de pago → **Tarjeta** (no Efectivo ni Transferencia). |
| **4** | **Confirmar viaje** y esperar que un **conductor acepte** el servicio. |
| **5** | En **Viaje en curso** (mapa), **arrastrar el panel inferior hacia arriba**. |
| **6** | Localizar el bloque **«Pago con tarjeta»** (logos Visa / Mastercard). |
| **7** | Tocar el botón verde **«Pagar con tarjeta»** (o «Pagar con tarjeta ahora»). |
| **8** | Se abre el navegador en la **página de pago AZUL Sandbox** (`pruebas.azul.com.do`). |
| **9** | Ingresar tarjeta de prueba: **5424 1802 7979 1732** · venc. **12/34** · CVV **123**. |
| **10** | Confirmar el pago en AZUL. |
| **11** | Volver a la app y verificar que el pago figure como **verificado** / cobrado. |

---

## 3. Alternativa — Factura al finalizar

Si el pago no se completó durante el viaje:

1. Al **finalizar** el viaje se abre la pantalla **Factura** del viaje.
2. En la factura aparece de nuevo el panel **«Pago con tarjeta»** y el botón **«Pagar con tarjeta»**.
3. Repetir pasos **8 a 11** de la tabla anterior.

---

## 4. Tarjeta de prueba (sandbox)

| Campo | Valor |
|--------|--------|
| **Número** | 5424 1802 7979 1732 |
| **Vencimiento** | 12/34 |
| **CVV** | 123 |

---

## 5. Cerebro AZUL (desarrollo)

Reglas de cobro y anti doble pago: `docs/AZUL_VIAJE_PAGO_CONTRATO.md` (`AzulViajePagoPolicy` + `AzulViajePagoCoordinator`). No cambiar lógica de dinero fuera de ese contrato sin **`desbloqueo azul`**.

---

## 6. Notas importantes

- El viaje **debe** crearse con método **Tarjeta**; con Efectivo no se activa la pasarela AZUL.
- Un **conductor** debe **aceptar** el viaje antes de que el cliente vea el botón de pago.
- Todos los montos se muestran en **RD$ (DOP)**.
- La pasarela de prueba es **pruebas.azul.com.do** (entorno sandbox).
- El cobro con tarjeta en sandbox está habilitado **solo** para la cuenta de prueba indicada.

---

## Soporte

| | |
|---|---|
| **Correo** | ventasopenask@gmail.com |
| **WhatsApp** | +1 829 379 2133 |

---

*RAI DRIVER — OPEN ASK SERVICE, S.R.L. · República Dominicana*