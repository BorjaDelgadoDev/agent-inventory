<p align="center">
  <img src="docs/images/hero.jpg" width="100%" alt="Agent Inventory: a macOS menu bar panel that lists the skills, MCP servers and tokens of Claude Code, Grok Build, Gemini CLI, Antigravity CLI and Codex">
</p>

<p align="center">
  <a href="https://github.com/BorjaDelgadoDev/agent-inventory/actions/workflows/ci.yml"><img src="https://github.com/BorjaDelgadoDev/agent-inventory/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-1A1C24" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/dependencies-0-5EE6B0" alt="No third-party dependencies">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-7048D6" alt="MIT license"></a>
</p>

<details open>
<summary><b>🇬🇧 English</b></summary>

<p align="center">
  Free and open source. For macOS 13 and later, on Apple silicon and Intel.
  <br>
  <a href="https://github.com/BorjaDelgadoDev/agent-inventory/releases/latest/download/Agent-Inventory.dmg">Download&nbsp;&rsaquo;</a>
  &nbsp;&nbsp;
  <a href="#build-from-source">Build from source&nbsp;&rsaquo;</a>
</p>

## Do you know what your coding agents are loading?

You add a skill here, a plugin there, an MCP server for that one project. Months later you use several agents, each with its own folders, and some read each other's. Then the questions start:

- Which skills does **Claude Code** load in every session, and how many tokens do they take?
- There are two copies of `code-review`. **Which one does each agent use?**
- What did that plugin add, and when?

**Agent Inventory** answers them from your menu bar. It scans your Mac every 30 minutes, only reads, and sends nothing anywhere.

## Install

Download the [disk image](https://github.com/BorjaDelgadoDev/agent-inventory/releases/latest/download/Agent-Inventory.dmg) from the latest release, open it and drag Agent Inventory to Applications. Or install it with Homebrew:

```bash
brew install --cask borjadelgadodev/tap/agent-inventory
```

Agent Inventory is not notarized by Apple, so the first time macOS blocks it: go to **System Settings > Privacy & Security** and click **Open Anyway**. You'll do it again after each update.

It needs macOS 13 or later and the Xcode command line tools, which bring the Python its scanner uses (`xcode-select --install`). To update, download it again or run `brew upgrade --cask agent-inventory`. The [changelog](CHANGELOG.md) lists what changed in each version.

## Build from source

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
./scripts/install.sh
```

Requires Xcode: with the macOS 27 SDK, the command line tools alone can't build SwiftUI's macros. The script builds the app, copies it to `~/Applications` and opens it. To update, run `git pull` and the script again.

## What you get

<table>
<tr>
<td width="50%" valign="middle">

### All your agents in one list

Claude Code, Grok Build, Gemini CLI, Antigravity CLI, Codex and the rest, each with its own icon and what it loads: skills, agents, MCP servers, hooks and estimated tokens.

What needs a look, such as duplicated skills and recent changes, goes on top.

</td>
<td width="50%"><img src="docs/images/overview-en.png" alt="Overview tab: the installed agents with their icons, skills, agents, MCP servers, hooks and tokens, and what needs a look"></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/agent-en.png" alt="Claude Code detail: skills, agents, MCP servers, hooks, tokens against the budget and heaviest skills"></td>
<td width="50%" valign="middle">

### See what fills your context

Every agent shows the skills, agents, MCP servers and hooks it loads, with an estimate of the tokens its skill descriptions use.

For Claude Code you also see them against its skill list budget: amber from 80 %, red once you go past it and descriptions start being cut.

</td>
</tr>
<tr>
<td width="50%" valign="middle">

### Find out which copy wins

When a skill exists twice, each agent follows its own rules: one uses your global copy, another the project's, another loads both.

**Duplicates** tells you which copy each agent uses and warns you when two agents use copies that differ.

</td>
<td width="50%"><img src="docs/images/duplicates-en.png" alt="Duplicates tab: which copy of a repeated skill each agent uses in a project"></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/changes-en.png" alt="Changes tab: skills, plugins and MCP servers added or removed, grouped by day"></td>
<td width="50%" valign="middle">

### Notice every change

Each scan is compared with the previous one. You get a notification when something is added or removed, and a timeline of the last 30 changes.

</td>
</tr>
</table>

Also:

- **Search everything** by name: skills, agents, commands, plugins, hooks, MCP servers and CLI tools.
- **Also reads** shows what an agent takes from other agents' folders, such as `~/.claude/skills` or `.agents/skills`.
- **Global and per project**: what loads in every session is kept apart from what only loads inside a project.
- **One click to Finder** for any skill or duplicated copy.
- **Each agent with its own icon**: the one of its desktop app if you have it installed, else its logo.
- **English and Spanish** interface.

## Supported agents

| Agent | Skills | Agents | MCP servers | Hooks | Commands and plugins |
| --- | :-: | :-: | :-: | :-: | :-: |
| Claude Code | ✅ | ✅ | ✅ | ✅ | ✅ |
| Grok Build / Cursor (app) | ✅ | ✅ | ✅ | ✅ | – |
| Grok Build CLI | ✅ | ✅ | ✅\* | ✅ | – |
| Cursor CLI | ✅ | ✅ | ✅ | ✅ | – |
| Gemini CLI | ✅ | ✅ | ✅ | – | – |
| Antigravity CLI | ✅ | ✅ | ✅ | ✅ | – |
| OpenCode | ✅ | ✅ | ✅ | – | – |
| Codex | ✅ | – | – | – | – |
| GitHub Copilot | ✅ | – | – | – | – |
| Junie | ✅ | – | – | – | – |

\* Only the ones it takes from Claude Code and Cursor, not those in `~/.grok/config.toml`.

A dash means Agent Inventory does not read it, not that the agent lacks it. Antigravity CLI only shows up once you have run it. Is yours missing? [Open an issue](https://github.com/BorjaDelgadoDev/agent-inventory/issues).

## Privacy

Agent configuration is full of tokens and private paths, so the scanner is strict:

- **Local.** The app and its scanner make no network requests. No account, no telemetry.
- **Read-only.** It never changes your configuration. The only commands it runs are `<tool> --version`, on a fixed list of tools.
- **No secrets stored.** For MCP servers it keeps the name, type, program or host and the number of variables, never arguments or values. Hook commands are reduced to a fingerprint, and credentials are removed from URLs. The [tests](tests/test_scanner.py) check this.
- **Easy to audit.** The scanner is [one Python file](inventory.py) that only uses the standard library.

Results stay in `~/Library/Application Support/AgentInventory/`. They include local paths and project names, so don't paste them in public.

## FAQ

<details>
<summary><b>Why does macOS block it the first time?</b></summary>

Notarizing an app requires a paid Apple Developer membership, and this one is not notarized. macOS can't check who built it, so it asks you to confirm. Each release is built by GitHub Actions from the tagged code in this repository, and GitHub shows the SHA-256 of each file. If you'd rather not trust a download, build it from source.

</details>

<details>
<summary><b>How exact are the token counts?</b></summary>

They are an estimate: about 4 characters per token, over the name and description of each skill. They help you compare and find the heaviest ones. The budget is the share of the context window set by `skillListingBudgetFraction` (1 % by default).

</details>

<details>
<summary><b>One of my projects is missing</b></summary>

The scanner looks inside `~/AndroidStudioProjects`, `~/IdeaProjects`, `~/Projects`, `~/dev`, `~/code` and `~/src`, and in every folder where you have opened Claude Code. For other places, use `AGENT_INVENTORY_PROJECTS` (see below).

</details>

<details>
<summary><b>How do I uninstall it?</b></summary>

Quit it from the panel, then delete the app from Applications (`~/Applications` if you built it) and `~/Library/Application Support/AgentInventory`. With Homebrew, `brew uninstall --zap --cask agent-inventory` does both.

</details>

## Configuration

Optional environment variables:

| Variable | What it does |
| --- | --- |
| `AGENT_INVENTORY_PROJECTS` | Folders, separated by `:`, whose subfolders are your projects. Replaces the default list. |
| `AGENT_INVENTORY_SCRIPT` | Uses another scanner script instead of the bundled one. |

An app opened from Finder does not see the variables of your shell. To use them, quit it and start it from the terminal:

```bash
AGENT_INVENTORY_PROJECTS="$HOME/work" "$HOME/Applications/Agent Inventory.app/Contents/MacOS/AgentInventory"
```

You can also use the scanner without the app. This writes `inventory.json` to the folder you choose:

```bash
python3 inventory.py --out some/folder
```

## Contributing

Issues and pull requests are welcome, against `main`. Two good places to start: support for another agent, or fixing a path that an agent has changed. Both live in the tables at the top of [`inventory.py`](inventory.py). [CONTRIBUTING.md](CONTRIBUTING.md) explains how to set up the project and what a pull request needs.

```bash
/usr/bin/python3 -m unittest discover -s tests
```

If Agent Inventory showed you something you didn't know you had installed, a ⭐ helps other people find it.

## License

[MIT](LICENSE). Agent names and logos belong to their owners and are only used to identify each agent.

</details>

<details>
<summary><b>🇪🇸 Español</b></summary>

<p align="center">
  Gratis y de código abierto. Para macOS 13 o posterior, en Apple silicon e Intel.
  <br>
  <a href="https://github.com/BorjaDelgadoDev/agent-inventory/releases/latest/download/Agent-Inventory.dmg">Descargar&nbsp;&rsaquo;</a>
  &nbsp;&nbsp;
  <a href="#compilarla-tú">Compilarla tú&nbsp;&rsaquo;</a>
</p>

## ¿Sabes qué están cargando tus agentes de código?

Añades una skill aquí, un plugin allá, un servidor MCP para aquel proyecto. Meses después usas varios agentes, cada uno con sus carpetas, y algunos leen las de otros. Y empiezan las preguntas:

- ¿Qué skills carga **Claude Code** en cada sesión y cuántos tokens ocupan?
- Hay dos copias de `code-review`. **¿Cuál usa cada agente?**
- ¿Qué añadió aquel plugin, y cuándo?

**Agent Inventory** las responde desde la barra de menú. Escanea tu Mac cada 30 minutos, solo lee y no envía nada a ningún sitio.

## Instalación

Descarga la [imagen de disco](https://github.com/BorjaDelgadoDev/agent-inventory/releases/latest/download/Agent-Inventory.dmg) de la última versión, ábrela y arrastra Agent Inventory a Aplicaciones. O instálala con Homebrew:

```bash
brew install --cask borjadelgadodev/tap/agent-inventory
```

Agent Inventory no está certificada por Apple, así que la primera vez macOS la bloquea: ve a **Ajustes del Sistema > Privacidad y seguridad** y pulsa **Abrir igualmente**. Tendrás que repetirlo tras cada actualización.

Necesita macOS 13 o posterior y las herramientas de línea de comandos de Xcode, que traen el Python que usa su escáner (`xcode-select --install`). Para actualizar, descárgala de nuevo o ejecuta `brew upgrade --cask agent-inventory`. En el [changelog](CHANGELOG.md) tienes los cambios de cada versión.

## Compilarla tú

```bash
git clone https://github.com/BorjaDelgadoDev/agent-inventory
cd agent-inventory
./scripts/install.sh
```

Necesita Xcode: con el SDK de macOS 27, las herramientas de línea de comandos no bastan para compilar las macros de SwiftUI. El script compila la app, la copia a `~/Applications` y la abre. Para actualizar, ejecuta `git pull` y de nuevo el script.

## Qué te da

<table>
<tr>
<td width="50%" valign="middle">

### Todos tus agentes en una lista

Claude Code, Grok Build, Gemini CLI, Antigravity CLI, Codex y el resto, cada uno con su icono y lo que carga: skills, agentes, servidores MCP, hooks y tokens estimados.

Lo que merece una mirada, como las skills duplicadas y los cambios recientes, va arriba.

</td>
<td width="50%"><img src="docs/images/overview-es.png" alt="Pestaña Resumen: los agentes instalados con sus iconos, skills, agentes, servidores MCP, hooks y tokens, y lo que merece una mirada"></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/agent-es.png" alt="Detalle de Claude Code: skills, agentes, servidores MCP, hooks, tokens frente al presupuesto y skills más pesadas"></td>
<td width="50%" valign="middle">

### Mira qué llena tu contexto

Cada agente muestra las skills, agentes, servidores MCP y hooks que carga, con una estimación de los tokens que ocupan las descripciones de sus skills.

En Claude Code los ves además frente al presupuesto de su lista de skills: ámbar desde el 80 % y rojo al superarlo, cuando las descripciones empiezan a recortarse.

</td>
</tr>
<tr>
<td width="50%" valign="middle">

### Descubre qué copia gana

Cuando una skill existe dos veces, cada agente sigue sus propias reglas: uno usa tu copia general, otro la del proyecto y otro carga las dos.

**Duplicadas** te dice qué copia usa cada agente y te avisa si dos agentes usan copias distintas entre sí.

</td>
<td width="50%"><img src="docs/images/duplicates-es.png" alt="Pestaña Duplicadas: qué copia de una skill repetida usa cada agente en un proyecto"></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/changes-es.png" alt="Pestaña Cambios: skills, plugins y servidores MCP añadidos o quitados, agrupados por día"></td>
<td width="50%" valign="middle">

### Entérate de cada cambio

Cada escaneo se compara con el anterior. Recibes una notificación cuando se añade o se quita algo, y tienes una cronología de los últimos 30 cambios.

</td>
</tr>
</table>

Además:

- **Busca en todo** por nombre: skills, agentes, comandos, plugins, hooks, servidores MCP y herramientas CLI.
- **También lee** muestra lo que un agente toma de carpetas de otros, como `~/.claude/skills` o `.agents/skills`.
- **General y por proyecto**: lo que se carga en todas las sesiones va separado de lo que solo se carga dentro de un proyecto.
- **A un clic de Finder** cualquier skill o copia duplicada.
- **Cada agente con su icono**: el de su app de escritorio si la tienes instalada y, si no, su logo.
- Interfaz en **español e inglés**.

## Agentes compatibles

| Agente | Skills | Agentes | Servidores MCP | Hooks | Comandos y plugins |
| --- | :-: | :-: | :-: | :-: | :-: |
| Claude Code | ✅ | ✅ | ✅ | ✅ | ✅ |
| Grok Build / Cursor (app) | ✅ | ✅ | ✅ | ✅ | – |
| Grok Build CLI | ✅ | ✅ | ✅\* | ✅ | – |
| Cursor CLI | ✅ | ✅ | ✅ | ✅ | – |
| Gemini CLI | ✅ | ✅ | ✅ | – | – |
| Antigravity CLI | ✅ | ✅ | ✅ | ✅ | – |
| OpenCode | ✅ | ✅ | ✅ | – | – |
| Codex | ✅ | – | – | – | – |
| GitHub Copilot | ✅ | – | – | – | – |
| Junie | ✅ | – | – | – | – |

\* Solo los que toma de Claude Code y Cursor, no los de `~/.grok/config.toml`.

Un guion significa que Agent Inventory no lo lee, no que el agente no lo tenga. Antigravity CLI solo aparece una vez que lo has ejecutado. ¿Falta el tuyo? [Abre un issue](https://github.com/BorjaDelgadoDev/agent-inventory/issues).

## Privacidad

La configuración de los agentes está llena de tokens y rutas privadas, así que el escáner es estricto:

- **Local.** La app y su escáner no hacen peticiones de red. Sin cuenta y sin telemetría.
- **Solo lectura.** Nunca cambia tu configuración. Lo único que ejecuta es `<herramienta> --version`, sobre una lista fija de herramientas.
- **No guarda secretos.** De los servidores MCP guarda el nombre, el tipo, el programa o host y el número de variables, nunca argumentos ni valores. Los comandos de los hooks se reducen a una huella, y las credenciales se quitan de las URL. Los [tests](tests/test_scanner.py) lo comprueban.
- **Fácil de auditar.** El escáner es [un solo fichero de Python](inventory.py) que solo usa la biblioteca estándar.

Los resultados se quedan en `~/Library/Application Support/AgentInventory/`. Incluyen rutas locales y nombres de proyectos, así que no los pegues en sitios públicos.

## Preguntas frecuentes

<details>
<summary><b>¿Por qué macOS la bloquea la primera vez?</b></summary>

Certificar una app exige una cuenta de pago de Apple Developer, y esta no lo está. macOS no puede comprobar quién la ha compilado, así que te pide que lo confirmes. Cada versión la compila GitHub Actions a partir del código etiquetado en este repositorio, y GitHub muestra el SHA-256 de cada archivo. Si prefieres no fiarte de una descarga, compílala tú.

</details>

<details>
<summary><b>¿Son exactos los tokens?</b></summary>

Son una estimación: unos 4 caracteres por token, sobre el nombre y la descripción de cada skill. Sirven para comparar y encontrar las más pesadas. El presupuesto es la parte de la ventana de contexto que fija `skillListingBudgetFraction` (1 % por defecto).

</details>

<details>
<summary><b>Falta uno de mis proyectos</b></summary>

El escáner mira dentro de `~/AndroidStudioProjects`, `~/IdeaProjects`, `~/Projects`, `~/dev`, `~/code` y `~/src`, y en todas las carpetas en las que has abierto Claude Code. Para otros sitios, usa `AGENT_INVENTORY_PROJECTS` (más abajo).

</details>

<details>
<summary><b>¿Cómo la desinstalo?</b></summary>

Ciérrala desde el panel y borra la app de Aplicaciones (`~/Applications` si la compilaste) y `~/Library/Application Support/AgentInventory`. Con Homebrew, `brew uninstall --zap --cask agent-inventory` hace las dos cosas.

</details>

## Configuración

Variables de entorno opcionales:

| Variable | Qué hace |
| --- | --- |
| `AGENT_INVENTORY_PROJECTS` | Carpetas separadas por `:` cuyas subcarpetas son tus proyectos. Sustituye a la lista por defecto. |
| `AGENT_INVENTORY_SCRIPT` | Usa otro script de escaneo en lugar del incluido. |

Una app abierta desde Finder no ve las variables de tu terminal. Para usarlas, ciérrala y ábrela desde allí:

```bash
AGENT_INVENTORY_PROJECTS="$HOME/work" "$HOME/Applications/Agent Inventory.app/Contents/MacOS/AgentInventory"
```

También puedes usar el escáner sin la app. Esto escribe `inventory.json` en la carpeta que elijas:

```bash
python3 inventory.py --out carpeta
```

## Contribuir

Los issues y los pull requests son bienvenidos, contra `main`. Dos buenos puntos de partida: añadir otro agente o corregir una ruta que un agente haya cambiado. Ambos están en las tablas del principio de [`inventory.py`](inventory.py). [CONTRIBUTING.md](CONTRIBUTING.md) explica, en inglés, cómo preparar el proyecto y qué necesita un pull request.

```bash
/usr/bin/python3 -m unittest discover -s tests
```

Si Agent Inventory te ha enseñado algo que no sabías que tenías instalado, una ⭐ ayuda a que otros lo encuentren.

## Licencia

[MIT](LICENSE). Los nombres y logos de los agentes son de sus dueños y solo sirven para identificar a cada agente.

</details>
