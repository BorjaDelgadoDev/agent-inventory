# Agent Inventory

[English](README.md)

App de barra de menú para macOS que muestra qué tienes instalado en tus agentes de código, para que siempre sepas lo que tienes.

Escanea tu equipo y lista:

- **Skills** de cada agente (Claude Code, Cursor, Gemini CLI, OpenCode, Codex, Copilot, Junie), con una estimación de los tokens que ocupan sus descripciones.
- **Agentes y subagentes**, **slash commands** y **plugins** de Claude Code, también los de cada proyecto.
- **Hooks** y **servidores MCP**.
- **Skills duplicadas** (mismo nombre en varios sitios, y si el contenido difiere).
- **Herramientas de línea de comandos** y apps que hay en el equipo.
- **Cambios** desde el escaneo anterior, con una notificación cuando se añade o quita algo.

## Instalación

Necesita macOS 13+, las herramientas de línea de comandos de Xcode y Python 3.

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
./scripts/install.sh
```

El script compila la app en tu Mac, la copia a `~/Applications` y la abre. Para actualizar, ejecuta `git pull` y de nuevo el script. La app va firmada ad hoc, sin certificar por Apple, por eso se compila en local.

## Uso

Pulsa el icono de la barra de menú. Muestra el número de skills de Claude Code; el panel tiene **Summary**, **Duplicates** y **Changes**. La app se reescanea cada 30 minutos o al pulsar **Refresh**.

## Privacidad

Todo se ejecuta en local y en modo solo lectura. El escáner solo ejecuta `<herramienta> --version` sobre una lista fija. De los servidores MCP no guarda argumentos ni valores de variables de entorno, solo el nombre, el tipo, el destino (nombre del programa o host) y cuántas variables tiene. No guarda los comandos de los hooks, solo una huella para detectar cambios, y quita las credenciales de las URL. Los datos se guardan en `~/Library/Application Support/AgentInventory/`.

## Configuración

- `AGENT_INVENTORY_PROJECTS`: carpetas separadas por `:` cuyas subcarpetas son tus proyectos (por defecto `~/AndroidStudioProjects`, `~/IdeaProjects`, `~/Projects`, `~/dev`, `~/code`, `~/src`).
- `AGENT_INVENTORY_SCRIPT`: usa otro script de escaneo en lugar del incluido.

Una app abierta desde Finder no ve las variables definidas en tu terminal; para usarlas, ábrela desde la terminal. Las herramientas de línea de comandos se buscan en tu `PATH` y en las carpetas de instalación habituales (Homebrew, `~/.local/bin`, Cargo, Go, el SDK de Android y algunas más).

También puedes ejecutar el escáner solo: `python3 inventory.py --out carpeta` genera `inventory.json`.

## Contribuir

Abre un pull request contra `main`. Para pasar los tests: `python3 -m unittest discover -s tests`.

## Licencia

MIT
