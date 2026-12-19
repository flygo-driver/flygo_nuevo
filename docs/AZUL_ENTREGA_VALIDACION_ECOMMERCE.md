# Entrega validación AZUL E-Commerce (Servicios Digitales Popular)

**Comercio:** OPEN ASK SERVICE, S.R.L. · RAI DRIVER · RNC 1-32-01176-7

## 1. Sitio web (sin 404 en raíz)

| Recurso | URL |
|---------|-----|
| **Landing E-Commerce** | https://flygo-rd.web.app/ |
| Términos | https://flygo-rd.web.app/legal/terminos |
| Privacidad | https://flygo-rd.web.app/legal/privacidad |
| Reembolsos y cancelaciones | https://flygo-rd.web.app/legal/reembolsos |
| Pagos con tarjeta | https://flygo-rd.web.app/legal/pagos-tarjeta |
| Seguridad tarjetas | https://flygo-rd.web.app/legal/seguridad-tarjetas |

**Despliegue hosting:**

```powershell
cd C:\dev\flygo_nuevo
flutter build web --release
firebase deploy --only hosting --project flygo-rd
```

La ruta `/` sirve `public/ecommerce/index.html` (datos legales, tarifas referenciales DOP, Play Store, Visa/Mastercard).

## 2. App móvil — Sandbox solo usuarios de validación

**Producción Play (público):** `pagosConTarjetaAzulHabilitados` permanece **false** → usuarios normales no ven cobro AZUL activo.

**Validación Azul:** `config/finance`:

- `azulEcommerceValidacionActiva: true`
- `azulEcommerceValidacionUids: ["<UID cliente prueba>"]`
- Opcional en `usuarios/{uid}`: `azulEcommerceValidacion: true`

Script:

```powershell
node scripts/azul_ecommerce_validacion_enable.mjs --dry-run --uid <UID>
node scripts/azul_ecommerce_validacion_enable.mjs --apply --uid <UID>
```

**Backend:** `AZUL_ENV=sandbox`, secretos `AZUL_STORE_ID` + `AZUL_AUTH_KEY` (ver `docs/AZUL_SANDBOX_ACTIVACION.md`).

**Cerebro cobro viaje (policy / anti doble cobro):** `docs/AZUL_VIAJE_PAGO_CONTRATO.md`

## 3. Usuario y tarjetas de prueba

1. Crear en Firebase Authentication un **cliente** (email/contraseña) para el equipo AZUL.
2. Anotar **UID** y aplicar script `--apply --uid`.
3. En la app (build internal testing), iniciar sesión con ese usuario.
4. Viaje con método **Tarjeta** → abordar → **Pagar con tarjeta** → sandbox `pruebas.azul.com.do`.
5. Tarjetas de prueba: ver tabla en `docs/AZUL_SANDBOX_ACTIVACION.md` (exp. `12/34`, CVV `123`).

**No compartir** Llave Privada AZUL ni contraseñas en correo sin cifrado.

## 4. Google Play — Prueba interna

```powershell
flutter build appbundle --flavor cliente -t lib/main_cliente.dart
# Artefacto: build/app/outputs/bundle/clienteRelease/app-cliente-release.aab
```

Subir en Play Console → **Prueba interna** → copiar enlace de opt-in y enviar a AZUL junto con credenciales del usuario de prueba.

## 5. Pasos en tu PC (si el agente no pudo desplegar por login/SSL)

```powershell
cd C:\dev\flygo_nuevo
firebase login --reauth
flutter build web --release
node scripts/prepare-hosting.js
firebase deploy --only hosting --project flygo-rd

node scripts/create_azul_validacion_test_user.mjs --apply `
  --email=validacion.azul@raido.openask `
  --password=AzulSandbox2026!

flutter build appbundle --flavor cliente --release
# Subir: build\app\outputs\bundle\clienteRelease\app-cliente-release.aab → Play Console → Prueba interna
```

Verificar términos (sin «Cargando»): abrir https://flygo-rd.web.app/legal/terminos y buscar «TÉRMINOS Y CONDICIONES DE USO — RAI DRIVER» en la primera pantalla.

## 6. Texto sugerido para responder a AZUL

> Confirmamos que el dominio https://flygo-rd.web.app carga correctamente la landing con descripción del servicio, tarifas referenciales en DOP, enlace a Google Play y políticas legales (términos, privacidad, reembolsos).  
> La app en prueba interna tiene habilitado el botón de pago en entorno **sandbox AZUL** exclusivamente para el usuario de prueba indicado.  
> Credenciales de acceso y enlace Play se envían por canal seguro.