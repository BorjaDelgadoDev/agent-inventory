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
  - `ItemViews.swift`: listas de agentes y subagentes, comandos, plugins, hooks, servidores MCP y herramientas CLI.
  - `Language.swift`: idioma de la interfaz (`Tr`) y menú de ajustes.
  - `AppIcon.swift`: el icono (dos agentes, una terminal y un inventario con cara), dibujado en código. Lo usan la
    cabecera del panel, el icono del bundle y la barra de menú, que solo muestra el inventario.
  - `Theme.swift`: colores y componentes comunes. `Host` (en `Model.swift`) agrupa las carpetas de skills por
    agente.
- `scripts/build-app.sh`: compila, monta `build/Agent Inventory.app`, copia `inventory.py` dentro, genera
  `AppIcon.icns` (compila `scripts/make-icon.swift` junto con `AppIcon.swift` y `Theme.swift`) y el `Info.plist` (ahí
  está la versión), y firma ad hoc.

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
- `last.json` guarda también `sources`: las carpetas de skills, los ficheros de `AGENT_MCP`, las carpetas de `AGENT_AGENTS` y los proyectos que ha leído el escáner, aunque
  estén vacíos. Lo que aparece en uno que no está ahí (skills, agentes, hooks y MCP de un proyecto recién
  abierto, por ejemplo) va a `found` en `changes.json`, no a `added`, y no genera notificación. Las skills de
  un plugin nuevo sí van a `added`.

## Cosas que no se ven a simple vista

- `AGENT_SKILLS` en `inventory.py` dice qué carpetas de skills lee cada agente, en orden de prioridad, y qué
  hace si dos tienen el mismo nombre. Sale de la documentación de cada agente (diciembre de 2026); revísala si
  un agente cambia. Varios leen carpetas de otros (`~/.claude/skills`, `.agents/skills`). Las carpetas de
  proyecto (`<Agente> · projects`) se agrupan bajo su agente en `Inventory.projectHost()`. La ficha de cada agente
  enseña en "Also reads" lo que toma de carpetas ajenas (clave `reads`).
  Grok Build carga además los agentes de `.claude/agents` (`CLAUDE_AGENTS_READERS`); su documentación no dice nada de
  `CLAUDE.md`, comandos, plugins ni MCP de Claude Code.
- `AGENT_AGENTS` dice de qué carpetas salen los agentes definidos para Grok Build (`Cursor`), Gemini CLI y OpenCode,
  según su documentación (diciembre de 2026). OpenCode lee además subcarpetas y la clave `agents` de su JSON. Los de
  Claude Code no llevan la clave `agent`, y sus ids no cambian. No se cuentan los que trae cada herramienta de serie.
- `AGENT_MCP` dice de qué ficheros salen los MCP de los agentes que no son Claude Code. Sale de su documentación
  (diciembre de 2026); la de Cursor es ahora la de Grok Build, con los mismos ficheros. OpenCode 2 los guarda en
  `mcp.servers`, pero sigue cargando los que están directamente en `mcp` (comprobado con `opencode debug config`): se leen
  los dos sitios. Los de Codex (TOML) no se leen.
- Antigravity CLI (`agy`) sustituyó a Gemini CLI para las cuentas personales de Google en junio de 2026. Solo se añade a
  las listas si existe `~/.gemini/antigravity-cli`, porque comparte `.agents` con otros y, sin él, sus agentes de
  proyecto saldrían como suyos. Sus rutas salen de la documentación (diciembre de 2026); las de MCP, agentes de proyecto
  y skills de serie (`builtin/skills`) están comprobadas con la versión 1.5.32. Su guía dice que la configuración del
  agente elige cuáles de serie monta, así que su número y sus tokens son un máximo.
- Qué agentes están instalados se decide antes de ejecutar ningún `--version`: algunas herramientas crean su
  carpeta (`~/.gemini`, `~/.codex`) al arrancar y parecerían instaladas por culpa del propio escaneo.

- Una app abierta desde Finder, el Dock o como ítem de inicio no hereda el entorno de la terminal (`open` lanzado
  desde la terminal sí lo hereda, según `man open`):
  - `PATH` es el mínimo del sistema. Por eso el escáner busca además en `INSTALL_DIRS` (Homebrew, `~/.local/bin`,
    SDK de Android…). Una herramienta instalada en otra carpeta (por ejemplo, con `nvm`) no aparece en la app hasta
    añadir su carpeta ahí.
  - `AGENT_INVENTORY_PROJECTS` y `AGENT_INVENTORY_SCRIPT` no llegan. Para usarlas, lanza la app desde la terminal.
    Los proyectos no dependen de ella: el escáner también toma las carpetas que lista `projects` en
    `~/.claude.json` (sin worktrees ni la carpeta personal, que contarían skills dos veces).
- Grok Build guarda sus skills en `~/.cursor`, la misma carpeta que Cursor. El escáner las deja bajo `Cursor` para no
  cambiar los ids; el nombre que se ve en Overview lo decide `displayName(of:)` en `Model.swift` según la app instalada.
- OpenCode y Grok Build pueden estar solo como app, sin comando en el `PATH`: se detectan por `APPS` y su versión sale
  del `Info.plist`.
- `inventory.json` contiene rutas locales, nombres de proyectos y descripciones de skills y agentes. No lo
  subas al repo ni lo pegues en issues o PRs.

## Documentación y textos

- Un solo `README.md` con los dos idiomas en bloques `<details>` (inglés abierto, español plegado); se actualizan a la
  vez. El About del repo va en inglés.
- Las imágenes del README (`docs/images/`) muestran datos inventados, en inglés (`-en`) y en español (`-es`). Nunca
  uses capturas de un equipo real: enseñan nombres de proyectos.
- La salida del escáner va en inglés. La excepción son los valores `usuario` y `hereda` que genera `inventory.py`;
  `usuario` forma parte de los ids, así que cambiarlo tiene el efecto descrito arriba. La app los traduce solo al
  mostrarlos, con `Tr.value()`.
- La interfaz está en inglés y en español: cada texto visible va como par `tr("English", "Español")`, con
  `@Environment(\.tr)` en las vistas y `Tr.current` fuera de ellas. Un texto nuevo sin su par se queda en inglés
  aunque el usuario elija español. Las descripciones y los nombres no se traducen.
