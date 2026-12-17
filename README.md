# Agent Inventory

<details open>
<summary><b>🇬🇧 English</b></summary>

A macOS menu bar app that shows what you have installed for your coding agents, so you always know what you have.

It scans your machine and lists:

- **Skills** per agent (Claude Code, Cursor, Gemini CLI, Antigravity CLI, OpenCode, Codex, Copilot, Junie), with an estimate of the tokens their descriptions use.
- **Agents and subagents** of Claude Code, Grok Build (or Cursor), Gemini CLI, Antigravity CLI and OpenCode, and **slash commands** and **plugins** of Claude Code, including project-level ones.
- **Hooks** for Claude Code, and **MCP servers** for Claude Code, Grok Build (and Cursor, which uses the same files), Gemini CLI, Antigravity CLI and OpenCode, global and per project.
- **Duplicated skills** (same name in several places, and whether the content differs).
- **CLI tools** and apps found on the machine.
- **Changes** since the previous scan, with a notification when something is added or removed. They are grouped by day, with the time of the scan that found them. What a project or folder read for the first time holds is listed apart, since it was already there.

## Install

Requires macOS 13+, Xcode command line tools and Python 3.

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
./scripts/install.sh
```

The script builds the app on your Mac, copies it to `~/Applications` and opens it. To update, run `git pull` and the script again. The app is signed ad hoc, not notarized by Apple, which is why it is built locally.

## Usage

Click the icon in the menu bar. The panel has **Overview**, **Duplicates** and **Changes**. Each agent shows the skills and MCP servers it loads in every session. Click one to see its skills, agents, MCP servers and tokens at the top, then its heaviest skills, MCP servers, hooks and plugins, and the full list of its skills, grouped by the folder they come from: the general ones load in every session, a project's only inside it. **Also reads** lists the skills and agents an agent takes from other agents' folders, such as `~/.claude/skills` or `.agents/skills`. In Claude Code, the lists of agents and subagents, commands and plugins open too, with a filter; click an item to read its description. The counters under the agents open the plugins, hooks, MCP servers and CLI tools. The search box in **Overview** finds all of them, and skills, by name. For Claude Code, the token count is shown against the skill list budget set by `skillListingBudgetFraction`: amber from 80 %, red past it, when descriptions start being cut. Skills and duplicated copies open in Finder. **Duplicates** lists the skills an installed agent finds more than once by name, in every session or while working in a project: first which copy each agent uses (one of them, all of them, or nobody knows because its docs do not say), then each skill with its copies. It warns when two agents use copies that differ. Folders linked to each other count as one copy. Below, the same skill kept for agents that never see each other's copy, which is normal. The app rescans every 30 minutes, or when you press **Scan**. The gear next to it sets the interface language: System, English or Español. Skill and agent descriptions are shown as written.

## Privacy

Everything runs locally and read-only. The scanner only runs `<tool> --version` on a fixed list of tools. For MCP servers it never stores arguments or environment values, only the server name, type, target (program name or host) and how many variables it has. Hook commands are not stored, only a fingerprint to detect changes, and credentials are removed from URLs. Data is saved in `~/Library/Application Support/AgentInventory/`.

## Configuration

- `AGENT_INVENTORY_PROJECTS`: `:`-separated folders whose subfolders are your projects (default: `~/AndroidStudioProjects`, `~/IdeaProjects`, `~/Projects`, `~/dev`, `~/code`, `~/src`). Every folder Claude Code has been opened in, as listed in `~/.claude.json`, is scanned too, wherever it is.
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

- **Skills** de cada agente (Claude Code, Cursor, Gemini CLI, Antigravity CLI, OpenCode, Codex, Copilot, Junie), con una estimación de los tokens que ocupan sus descripciones.
- **Agentes y subagentes** de Claude Code, Grok Build (o Cursor), Gemini CLI, Antigravity CLI y OpenCode, y **slash commands** y **plugins** de Claude Code, también los de cada proyecto.
- **Hooks** de Claude Code y **servidores MCP** de Claude Code, Grok Build (y Cursor, que usa los mismos ficheros), Gemini CLI, Antigravity CLI y OpenCode, generales y de cada proyecto.
- **Skills duplicadas** (mismo nombre en varios sitios, y si el contenido difiere).
- **Herramientas de línea de comandos** y apps que hay en el equipo.
- **Cambios** desde el escaneo anterior, con una notificación cuando se añade o quita algo. Se agrupan por día, con la hora del escaneo que los encontró. Lo que contiene un proyecto o una carpeta que se lee por primera vez sale aparte, porque ya estaba ahí.

## Instalación

Necesita macOS 13+, las herramientas de línea de comandos de Xcode y Python 3.

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
./scripts/install.sh
```

El script compila la app en tu Mac, la copia a `~/Applications` y la abre. Para actualizar, ejecuta `git pull` y de nuevo el script. La app va firmada ad hoc, sin certificar por Apple, por eso se compila en local.

## Uso

Pulsa el icono de la barra de menú. El panel tiene **Overview**, **Duplicates** y **Changes**. Cada agente muestra las skills y los MCP que carga en todas las sesiones. Pulsa uno para ver arriba sus skills, agentes, MCP y tokens, y debajo sus skills más pesadas, sus servidores MCP, hooks y plugins, y la lista completa de sus skills, agrupadas por la carpeta de la que vienen: las generales se cargan en todas las sesiones y las de un proyecto, solo dentro de él. **Also reads** muestra las skills y los agentes que un agente toma de carpetas de otros, como `~/.claude/skills` o `.agents/skills`. En Claude Code también se abren las listas de agentes y subagentes, comandos y plugins, con filtro; pulsa un elemento para leer su descripción. Los contadores bajo los agentes abren los plugins, hooks, servidores MCP y herramientas CLI. El buscador de **Overview** los encuentra todos por su nombre, y también las skills. En Claude Code, los tokens se comparan con el presupuesto de la lista de skills que fija `skillListingBudgetFraction`: ámbar desde el 80 % y rojo al superarlo, cuando las descripciones empiezan a recortarse. Las skills y las copias duplicadas se abren en Finder. **Duplicates** muestra las skills que un agente instalado encuentra más de una vez con el mismo nombre, en todas las sesiones o al trabajar en un proyecto: primero qué copia usa cada agente (una, todas o no se sabe, porque su documentación no lo dice) y después cada skill con sus copias. Avisa si dos agentes usan copias distintas entre sí. Las carpetas enlazadas entre sí cuentan como una sola copia. Debajo, la misma skill en agentes que nunca ven la copia del otro, que es lo normal. La app se reescanea cada 30 minutos o al pulsar **Scan**. El engranaje de al lado cambia el idioma de la interfaz: Sistema, English o Español. Las descripciones de skills y agentes se muestran tal como están escritas.

## Privacidad

Todo se ejecuta en local y en modo solo lectura. El escáner solo ejecuta `<herramienta> --version` sobre una lista fija. De los servidores MCP no guarda argumentos ni valores de variables de entorno, solo el nombre, el tipo, el destino (nombre del programa o host) y cuántas variables tiene. No guarda los comandos de los hooks, solo una huella para detectar cambios, y quita las credenciales de las URL. Los datos se guardan en `~/Library/Application Support/AgentInventory/`.

## Configuración

- `AGENT_INVENTORY_PROJECTS`: carpetas separadas por `:` cuyas subcarpetas son tus proyectos (por defecto `~/AndroidStudioProjects`, `~/IdeaProjects`, `~/Projects`, `~/dev`, `~/code`, `~/src`). También se escanean todas las carpetas en las que se ha abierto Claude Code, según `~/.claude.json`, estén donde estén.
- `AGENT_INVENTORY_SCRIPT`: usa otro script de escaneo en lugar del incluido.

Una app abierta desde Finder no ve las variables definidas en tu terminal; para usarlas, ábrela desde la terminal. Las herramientas de línea de comandos se buscan en tu `PATH` y en las carpetas de instalación habituales (Homebrew, `~/.local/bin`, Cargo, Go, el SDK de Android y algunas más).

También puedes ejecutar el escáner solo: `python3 inventory.py --out carpeta` genera `inventory.json`.

## Contribuir

Abre un pull request contra `main`. Para pasar los tests: `python3 -m unittest discover -s tests`.

## Licencia

MIT

</details>
