# Agent Inventory

<details open>
<summary><b>🇬🇧 English</b></summary>

A macOS menu bar app that shows what you have installed for your coding agents, so you always know what you have.

It scans your machine and lists:

- **Skills** per agent (Claude Code, Cursor, Gemini CLI, OpenCode, Codex, Copilot, Junie), with an estimate of the tokens their descriptions use.
- **Agents and subagents**, **slash commands** and **plugins** for Claude Code, including project-level ones.
- **Hooks** and **MCP servers**.
- **Duplicated skills** (same name in several places, and whether the content differs).
- **CLI tools** and apps found on the machine.
- **Changes** since the previous scan, with a notification when something is added or removed.

## Install

Requires macOS 13+, Xcode command line tools and Python 3.

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
./scripts/install.sh
```

The script builds the app on your Mac, copies it to `~/Applications` and opens it. To update, run `git pull` and the script again. The app is signed ad hoc, not notarized by Apple, which is why it is built locally.

## Usage

Click the icon in the menu bar. It shows the number of Claude Code skills; the panel has **Overview**, **Duplicates** and **Changes**. Click an agent to see its heaviest skills, MCP servers, hooks and plugins, and the full list of its skills. Skills and duplicated copies open in Finder. The app rescans every 30 minutes, or when you press **Scan**.

## Privacy

Everything runs locally and read-only. The scanner only runs `<tool> --version` on a fixed list of tools. For MCP servers it never stores arguments or environment values, only the server name, type, target (program name or host) and how many variables it has. Hook commands are not stored, only a fingerprint to detect changes, and credentials are removed from URLs. Data is saved in `~/Library/Application Support/AgentInventory/`.

## Configuration

- `AGENT_INVENTORY_PROJECTS`: `:`-separated folders whose subfolders are your projects (default: `~/AndroidStudioProjects`, `~/IdeaProjects`, `~/Projects`, `~/dev`, `~/code`, `~/src`).
- `AGENT_INVENTORY_SCRIPT`: use another scanner script instead of the bundled one.

An app opened from Finder does not see the variables set in your shell; start it from the terminal to use them. CLI tools are looked up in your `PATH` and in the usual install folders (Homebrew, `~/.local/bin`, Cargo, Go, the Android SDK and a few more).

You can also run the scanner alone: `python3 inventory.py --out some/folder` writes `inventory.json`.

## Contributing

Open a pull request against `main`. To run the tests: `python3 -m unittest discover -s tests`.

## License

MIT

</details>

<details>
<summary><b>🇪🇸 Español</b></summary>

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

Pulsa el icono de la barra de menú. Muestra el número de skills de Claude Code; el panel tiene **Overview**, **Duplicates** y **Changes**. Pulsa un agente para ver sus skills más pesadas, sus servidores MCP, hooks y plugins, y la lista completa de sus skills. Las skills y las copias duplicadas se abren en Finder. La app se reescanea cada 30 minutos o al pulsar **Scan**.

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

</details>
