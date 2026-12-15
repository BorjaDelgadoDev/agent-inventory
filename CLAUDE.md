# Agent Inventory

App de barra de menú para macOS que muestra qué hay instalado para cada agente de código: skills, agentes, comandos,
plugins, hooks, servidores MCP, herramientas CLI, skills duplicadas y cambios desde el escaneo anterior.

## Arquitectura

Dos piezas que solo se comunican por ficheros JSON:

- `inventory.py`: el escáner. Lee las carpetas de configuración y escribe `inventory.json`, `last.json` (ids del último
  escaneo) y `changes.json` (últimos 30 cambios).
- `app/`: paquete SwiftPM (SwiftUI `MenuBarExtra`, macOS 13+). Ejecuta `python3 -I inventory.py --out <dir>` al
  arrancar, cada 30 minutos y al pulsar Scan, y lee el resultado.
  - `App.swift`: escena de la barra de menú.
  - `Store.swift`: lanza el escáner, carga el JSON y notifica cambios.
  - `Model.swift`: el subconjunto de `inventory.json` que usa la app.
  - `ContentView.swift`: estructura del panel (cabecera, pestañas Overview, Duplicates y Changes, pie) y estados
    de escaneo, error y sin datos.
  - `OverviewView.swift`, `HostViews.swift` (detalle de un agente y lista de skills) y `HistoryViews.swift`
    (Duplicates y Changes): las pantallas.
  - `Theme.swift`: colores y componentes comunes. `Host` (en `Model.swift`) agrupa las carpetas de skills por
    agente.
- `scripts/build-app.sh`: compila, monta `build/AgentInventory.app`, copia `inventory.py` dentro, genera el
  `Info.plist` (ahí está la versión) y firma ad hoc.

La app guarda sus datos en `~/Library/Application Support/AgentInventory/`.

## Comandos

```bash
./scripts/install.sh
```

```bash
./scripts/build-app.sh
```

```bash
/usr/bin/python3 -m unittest discover -s tests
```

```bash
swift build --package-path app
```

```bash
/usr/bin/python3 -I inventory.py --out build/scan
```

Sin `--out`, el escáner escribe junto al script (esos ficheros están en `.gitignore`).

`install.sh` compila, copia la app a `~/Applications` y la abre. `tests/test_scanner.py` ejecuta el escáner contra un
`HOME` falso y comprueba que no se escriben secretos: una fuente nueva de datos lleva su caso ahí. El CI
(`.github/workflows/ci.yml`) pasa los tests, compila e instala en cada PR. No hay linter.

Los PR van directos a `main`, sin `develop`, y se fusionan con squash.

La app usa el `inventory.py` copiado en el bundle: tras tocar el script hay que volver a ejecutar `build-app.sh`, o
lanzar el binario con `AGENT_INVENTORY_SCRIPT` apuntando al del repo.

## Reglas del escáner

- **Solo lectura.** Lo único que ejecuta es `<herramienta> --version` sobre la lista fija `TOOLS`. Solo escribe en la
  carpeta de salida.
- **No guardar secretos.** De los servidores MCP solo nombre, tipo, destino (nombre del binario o host) y número de
  variables de entorno; nunca argumentos ni valores. De `settings.json` solo los nombres de las variables. De los hooks
  nunca el comando, solo su hash. Las URL pasan por `safe_url()` y los comandos por `program_name()`. El README
  promete esto.
- **Solo biblioteca estándar, en un único fichero.** Se ejecuta con `-I`, así que no puede importar módulos de su
  carpeta ni paquetes instalados por el usuario.
- **Compatible con Python 3.9**, el que trae macOS en `/usr/bin/python3`.
- **Tolerante a fallos.** Una carpeta que no existe o un JSON roto no deben abortar el escaneo.

## Contrato entre escáner y app

- Si cambia una clave que lee `Model.swift`, cambia las dos piezas en el mismo commit. Los campos no opcionales que
  falten hacen fallar la decodificación entera y la app se queda con los datos anteriores o sin datos, sin avisar.
- El formato de los ids de `ids()` (`Skill · host · nombre`, etc.) es lo que se compara entre escaneos. Cambiarlo hace
  que el siguiente escaneo marque todo como quitado y añadido.

## Cosas que no se ven a simple vista

- Una app abierta desde Finder, el Dock o como ítem de inicio no hereda el entorno de la terminal (`open` lanzado
  desde la terminal sí lo hereda, según `man open`):
  - `PATH` es el mínimo del sistema. Por eso el escáner busca además en `INSTALL_DIRS` (Homebrew, `~/.local/bin`,
    SDK de Android…). Una herramienta instalada en otra carpeta (por ejemplo, con `nvm`) no aparece en la app hasta
    añadir su carpeta ahí.
  - `AGENT_INVENTORY_PROJECTS` y `AGENT_INVENTORY_SCRIPT` no llegan. Para usarlas, lanza la app desde la terminal.
- `inventory.json` contiene rutas locales, nombres de proyectos y descripciones de skills y agentes. No lo
  subas al repo ni lo pegues en issues o PRs.

## Documentación y textos

- Un solo `README.md` con los dos idiomas en bloques `<details>` (inglés abierto, español plegado); se actualizan a la
  vez. Es una excepción a la regla global de dos ficheros. El About del repo va en inglés.
- Los textos de la interfaz y la salida del escáner van en inglés. La excepción actual son los valores `usuario` y
  `hereda` que genera `inventory.py`; `usuario` forma parte de los ids, así que cambiarlo tiene el efecto descrito
  arriba.
