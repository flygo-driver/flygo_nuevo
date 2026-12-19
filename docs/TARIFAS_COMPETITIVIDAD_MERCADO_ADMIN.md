# Tarifas RAI — competitividad de mercado (admin)

Documento operativo para **admin** y subida **manual** a Firestore. No sustituye comisión/ITBIS/fee AZUL (`docs/AZUL_MODELO_NEGOCIO_FORMAL.md`).

---

## 1. Tres capas (editables desde admin web)

| Capa | Firestore | Pantalla admin | Qué controla |
|------|-----------|----------------|--------------|
| **Base vehículo** | `config/tarifas_generales` | Tarifas → bases / RD$/km / mínimos | Núcleo lineal y `urbano_tiempo` por clase |
| **Tramos km** | `config/tarifas_tramos` | Tarifas → panel tramos | Metro vs interurbano (>50 km nacional), bandas por vehículo |
| **Demanda + premium** | `config/tarifas_dinamicas` | Tarifas → demanda automática | Lluvia, pico, tapón, **AILA (SDQ)**, demanda ON/OFF |

**Importante:** la app lee Firestore en cada cotización. Si un campo no está en el doc, se usa el **fallback del código** (APK actual).

---

## 2. Cómo cotiza RAI (orden)

1. **Núcleo:** `urbano_tiempo` (km + min Google) si metro; si km > umbral tramos → bandas interurbanas.
2. **Ida/vuelta:** ×1,8 (no turismo) sobre núcleo.
3. **Demanda unificada** (si `demandaAutomaticaActiva: true`): hora, lluvia, tapón, **zona premium** (aeropuertos catálogo).
4. **Piso SDQ:** mínimo carro en AILA (`pisoAeropuertoSdqCarro`) × factor clase.
5. **Interurbano largo:** topes seguridad XL vs carro (código; ver §6).

Si **demanda OFF**, destino AILA sigue aplicando **tarifa inteligente + piso** (fallback en app).

---

## 3. Referencia de mercado (DOP, capturas / QA calle)

| Escenario | Referencia mercado | RAI objetivo | Riesgo si bajas mucho |
|-----------|-------------------|--------------|------------------------|
| **SD Este → AILA ~24 km, noche** | ~1.050 promo / ~1.240 lista (carro estándar) | Carro **1.055–1.120** (piso + premium + noche) | Por debajo de **~950** pierde margen vs costo |
| **Metro ~9 km, día claro** | ~250–320 urbano | Tests **240–320** carro | No bajar mínimo urbano sin revisar tramos |
| **SD → Dajabón ~230 km** | Pocas apps cubren larga distancia 1:1 | Carro **5.8–7.5k** valle + topes XL | No subir minibús/guagua sin tope |
| **XL vs minivan** | ~1.500 promo segmento amplio | Minivan ~**1.3–1.4×** carro mismo trayecto | Afinar % premium o bases XL |

**Regla práctica:** urbano estándar competitivo; **AILA y corredores premium** no como urbano plano (pin en aeropuerto o subtipo AEROPUERTO).

---

## 4. Campos AILA (manual o admin)

| Campo | Default código | Uso |
|-------|----------------|-----|
| `demandaAutomaticaActiva` | `true` | OFF = fallback inteligente en premium |
| `pisoAeropuertoSdqCarro` | `1055` | Mínimo carro en radio SDQ |
| `pctPremiumSdq` | `24` | Recargo mercado AILA |
| `radioPremiumSdqKm` | `7.5` | Radio detección SDQ |
| `premiumAeropuertos` | — | Mapa `puj`, `sti`, etc. |
| `factorCompetitividadValleUrbano` | `0.97` | Ajuste valle urbano fluido |

Plantilla: `docs/firestore_tarifas_dinamicas_referencia.json`.

---

## 5. Qué NO bajar sin análisis

1. **`pisoAeropuertoSdqCarro` < 1000** con costos actuales → pérdida en AILA.
2. **Tramos inactivos** con rates XL legacy → minibús/guagua explotan.
3. **Demanda OFF** sin revisar pisos → urbano plano; AILA tiene fallback.

---

## 6. Solo código (release)

Ratios tope interurbano, factores clase inteligente, cortes tramos [20,50,100,250]. Tests `test/tarifa_*` + QA dispositivo.

---

## 7. Checklist Play

- [ ] `demandaAutomaticaActiva: true` en prod.
- [ ] AILA carro ≥ piso SDQ; referencia misma hora en calle.
- [ ] Centro SD 9 km → ~250–350 día claro (sin piso AILA).
- [ ] SD → Dajabón: minibús ≤ ~1.35× carro.

---

*Piso SDQ 1055, premium 24 %, radio 7.5 km, fallback premium si demanda off.*