# Competitividad tarifaria nacional (República Dominicana)

## Qué ya es nacional hoy (cualquier origen / destino con GPS)

| Pieza | Comportamiento en todo el país |
|--------|--------------------------------|
| **Ruta real** | Google Directions (km + minutos + tráfico) |
| **Núcleo precio** | Tramos 20/50/100/250 km + mínimo vehículo (`config/tarifas_generales` + `config/tarifas_tramos`) |
| **Demanda** | Hora, lluvia, tapón Google, factor distancia urbana |
| **Interurbano largo** | >50 km: bandas + tope seguridad XL vs carro |
| **Geo diagnóstico** | `desglose.trayectoGeo` (provincia/municipio cuando hay geocoding) |

RAI cotiza con el **mismo motor** en todo el territorio (Santiago → Mao, SD → Punta Cana, etc.).

## Escenarios de mercado y palancas RAI

| Escenario | Referencia de mercado | Palancas RAI |
|-----------|----------------------|--------------|
| **Metro 5–15 km día claro** | Tarifas urbanas con promoción en valle | Bases carro + `urbano_tiempo`; no bajar mínimo sin revisar margen |
| **AILA / aeropuertos** | Corredores con recargo por terminal | `ZonasPremiumRd` + pisos; SDQ editable en admin |
| **Carretera 80–250 km** | Viajes largos / precio negociado en otros modelos | Tramos + tope minibús; afinar **RD$/km** banda 50–100 en Firestore |
| **Periferia barrial** | Tarifa plana en apps genéricas | `ZonasDificilesRd` (ampliar con QA local) |
| **Precio abierto** | Conductor propone monto | Producto aparte (contraoferta); motor actual = **tarifa calculada** |

## Aeropuertos con premium en código

| ID | Piso carro ref. | Factor ref. | Admin Firestore hoy |
|----|-----------------|-------------|---------------------|
| `sdq` | 1055 | 1.24 | `pisoAeropuertoSdqCarro`, `pctPremiumSdq`, `radioPremiumSdqKm` |
| `jbq` | 450 | 1.15 | Catálogo (release para cambiar) |
| `puj` | 880 | 1.18 | `premiumAeropuertos` |
| `sti` | 620 | 1.14 | `premiumAeropuertos` |
| `pop` / `lrm` / `azs` | 520–580 | 1.12 | `premiumAeropuertos` |

## Checklist QA nacional

1. **Urbano** por provincia capital: 8 km, 12 km, 18 km — comparar con capturas de referencia de mercado.
2. **Aeropuertos** PUJ, STI, SDQ: pin en terminal, origen resort/ciudad 25–40 km.
3. **Interprovincial** SD → Santiago (~155 km), SD → Dajabón (~230 km): carro vs minibús ratio ≤1.35×.
4. **Demanda OFF** en prueba: premium aeropuerto vía fallback inteligente.
5. **Sin geocoding**: precio por km correcto; geo puede ser `indeterminado`.

## Motor mercado (código)

| Pieza | Qué hace |
|--------|-----------|
| `TarifaMercadoRdService` | Valle + tráfico fluido → ajuste competitivo (~3%); banda min/max en `desglose.mercadoRd` |
| `premiumAeropuertos` en Firestore | Pisos y % premium por aeropuerto sin APK |
| `factorCompetitividadValleUrbano` | Default 0.97 |
| Demanda OFF | Mercado inteligente en RD ≤28 km + catálogo aeropuertos |

## Regla de margen

Revisar combustible, comisión RAI y fee AZUL (`docs/AZUL_MODELO_NEGOCIO_FORMAL.md`).