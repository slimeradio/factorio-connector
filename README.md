# Factorio Connector

Standalone connector module extracted from hunter-cities.

## Test command

- `/fc-connect <unitA> <unitB>`: connect two connector mains by unit number.
- `/fc-connect`: connect two nearest connector mains around the player.

## Remote API

Interface: `factorio_connector`

- `connect(unit_a, unit_b)` -> `{ok=true|false, message=string}`
- `disconnect(unit)` -> `{ok=true|false, message=string}`
- `get_peer(unit)` -> `unit|nil`
- `list_pairs()` -> `{ {a=unit,b=unit}, ... }`
