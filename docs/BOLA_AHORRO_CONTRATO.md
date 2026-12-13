# Bola Ahorro — contrato (cerebro)

## Objetivo

Un solo cerebro de navegación para Bola Ahorro (pueblo a pueblo): evitar pantallas negras, dobles rutas o rebotes al tablero tras acordar. La app **no** infiere el flujo con listeners sueltos; usa policy + coordinator.

## Mapa del cerebro

### `BolaModoOperativoPolicy` (`lib/servicios/bola_modo_operativo_policy.dart`)

Modos (`BolaModoOperativo`):

| Modo | Significado |
|------|-------------|
| `tableroNegociacion` | Pedido abierto o negociación activa en espejo — UI de ofertas / tablero. |
| `viajeEnCursoRai` | Bola acordada o en curso y espejo listo — mismo shell que viaje RAI estándar. |
| `terminalBola` | `finalizada` o `cancelada` — fin del ciclo Bola. |
| `bloqueado` | Sin bola, espejo incompleto o transición inconsistente — no navegar a ciegas. |

Entrada única: `BolaModoOperativoPolicy.resolver(bolaDoc:, viajeDoc:)`.

Helper: `espejoListo(viajeDoc)` — taxista asignado, aceptado o estado activo coherente antes de abrir viaje en curso.

### `BolaEntradaViajeCoordinator` (`lib/servicios/bola_entrada_viaje_coordinator.dart`)

**Único punto de navegación post-acuerdo** hacia viaje en curso (cliente y taxista): shell, blindajes de `ActiveTripService`, coordinación con `navigation_service` y gates pool. Cualquier “continuar bola acordada” debe pasar por aquí, alineado con el modo que devuelve la policy.

## Flujos protegidos

```
Publicar pedido (bola abierta)
        → tableroNegociacion

Aceptar oferta / acuerdo + espejo listo
        → viajeEnCursoRai (vía BolaEntradaViajeCoordinator)

Cancelar o finalizar bola
        → terminalBola
```

No reintroducir: abrir viaje en curso sin `espejoListo`, volver al tablero con bola ya `acordada`/`en_curso`, ni rutas paralelas que salten el coordinator.

## Capas relacionadas (congeladas)

- Acciones negocio: `lib/pantallas/comun/bola_pueblo_actions.dart`
- Pantalla viaje Bola: `lib/pantallas/comun/bola_pueblo_viaje_activo_page.dart`
- Repo: `lib/servicios/bola_pueblo_repo.dart`
- Gate taxista pool (rama Bola): `lib/utils/viaje_pool_taxista_gate.dart`
- Listener auto-nav tras acuerdo: `lib/widgets/bola_acuerdo_auto_nav_listener.dart`

## Tests obligatorios

Antes de commit que toque Bola:

```text
flutter test test/bola_modo_operativo_policy_test.dart
```

Expectativa actual: **6/6** en verde.

## Frases de desbloqueo

- **`Desbloqueo autorizado`**
- **`desbloqueo bola`**

Más un cambio **concreto** aprobado en Bola (sin refactors colaterales en otros módulos).

## Prohibiciones

- **No** tocar Bola en tareas de Taxi pool estándar, Motor, **Multiparada**, **Viajes en cola**, **Corporativo** o fiscal sin desbloqueo explícito de Bola (y del otro módulo si aplica).
- **No** duplicar lógica de modos fuera de `BolaModoOperativoPolicy`.
- **No** abrir viaje post-acuerdo sin `BolaEntradaViajeCoordinator`.

## Zona congelada

`.cursor/rules/bola-ahorro-produccion-congelado.mdc`