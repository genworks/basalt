# Basalt

This repository is the **build system**: everything needed to
configure, generate, and run a Basalt deployment. What Basalt *is*,
the architecture and the services, is described in
[BASALT.md](BASALT.md). This document is the operating manual:
starting the stack, stopping it, and connecting your people and your
agents.

Basalt and [Readymacs](https://github.com/genworks/readymacs)
are the recommended, supported development environments for the
Gendl and GDL engines, and the way to put those engines in front of
AI agents over MCP.

A standard deployment runs an interactive **console** (Emacs, with
MCP and HTTP endpoints), two **engine services** (Gendl on CCL and on
SBCL: Common Lisp computation and geometry, reachable over HTTP,
MCP, and SLIME/Swank). Each service restarts itself when its
healthcheck keeps failing; a **monitor** (autoheal) that does the same
from outside is available as an opt-in. Users and agents address any
service by its hostname. The whole set is declared in one file,
`basalt.sexp`, and every other configuration file is generated from
it.


## What a default deployment can touch

In Basalt's terms the host is a **base camp** (everything outside
Docker: the host's files, its display, its users and their tools)
plus a **mountain** (the Docker engine, with all its containers,
networks and volumes). Each deployment is a **cave**: one compose
stack up in the mountain. With nothing opted in, `./basalt up` gives
a deployment exactly this:

| what | to whom | note |
|---|---|---|
| the projects directory (`~/projects`, or `PROJECTS_DIR`), read-write, at `/projects` | every container | the shared working tree, and the deployment's one way into the base camp's files; point `PROJECTS_DIR` at a directory holding only what the deployment should see |
| published ports, bound to `127.0.0.1`: web terminal 6942, CCL engine 19080, SBCL engine 29080 | anyone on this machine, and any web page open in a browser on it | the web terminal asks for this deployment's login, and the endpoints that evaluate Lisp for this deployment's secret (*From a browser on this machine*, below); the engines' web applications ask for nothing |
| outbound network, and the deployment's own Docker network | every container | its services reach each other on it by hostname |
| `~/.emacs-local` and `~/.emacs-local-early`, read-only | the console | only when `~/.emacs-local` exists; `EMACS_LOCAL_SRC=off` leaves them out |

Nothing else: no Docker socket, no privileged mode, no added
capabilities or devices, no host network or PID namespace, no X11
display, and nothing else from your home directory. A service that
hangs is restarted from inside its own container (*Recovery*, below),
so no container needs any control of Docker.

One thing to know about the projects directory: this clone lives in
it (as `basalt/`, where the console reads its search corpora and its
banner), so a container can change the scripts you later run on the
base camp with your own Docker access, `./basalt` among them. Check
`git status` in the clone before you run it again if you let anything
untrusted work in a deployment.

**From a browser on this machine.** Binding to `127.0.0.1` keeps
other machines out, not the web pages you open: a page can send
requests to `127.0.0.1` itself (a cross-site POST), or through a name
of its own that it re-points at `127.0.0.1` (DNS rebinding). So at its
first `up` each deployment makes two secrets in `.secrets/` in its
projects directory, kept from then on and never printed:

- `lisply-secret`: every Lisply endpoint of the engines and the
  console (`/lisply/...`, `lisp-eval` among them) but the ping
  answers only to a request carrying it (the `X-Lisply-Secret`
  header). Every MCP route this deployment writes sends it.
- `webterm-credential`: the web terminal's login, `basalt:<password>`.

What protects the Lisply endpoints is the secret alone: a page cannot
know it, and it cannot send the custom header cross-site at all
without a CORS preflight, which the engines and the console never
approve. Still open to such a page: the Gendl web applications the
engines serve on 19080 and 29080 (everything outside `/lisply`), which
take no secret, and the Lisply ping, which answers only `pong`.

Each opt-in is an environment variable, read at every `./basalt up`
(put it in `systemd/host.env` to keep it); on means any value but
empty, `0`, `false`, `no` or `off`:

| opt-in | what it grants |
|---|---|
| `AI_CREDENTIALS=1` | the console reads and writes the AI tools' credential files in your home directory (*AI-tool credentials*, below) |
| `X11=on` | the console mounts the base camp's X11 socket directory, so `grmacs` can open a window: a cave reaching down into the base camp's display. Any process in the console can then read the keystrokes and the screen of your desktop session and type into its windows |
| `AUTOHEAL=on` | the monitor holds the Docker socket, the controls of the whole mountain, every cave on this host included. Through it the base camp is reached too, since a container started through the socket can mount the base camp's files as root: whoever controls the monitor's image controls the host (*The monitor*, below) |
| `BIND_ADDRESS=0.0.0.0` | publishes the ports on every IPv4 address, to the network and beyond, and to the containers of every other deployment on this host (through Docker's gateway addresses) |
| `HOST_MCP_REFRESH=1` | `up` may repair entries in `~/.claude.json` that a moved clone left behind |

To check what a deployment is given, with the settings in force:

```bash
./basalt config     # the merged compose configuration, exactly as Docker receives it
```

Every `./basalt` command (`status` among them) also starts by listing
the compose files in force, each opt-in file marked on or off.


## Starting a deployment

Requirements: Git and Docker.

```bash
git clone https://github.com/genworks/basalt
cd basalt
./basalt up
```

Images are pulled as needed, services start and are health-validated
one by one, and the deployment comes up under a generated name, a
fresh one at every full `up`, recorded in the file `.ship` and used
as the name of the Docker network all services join, with the
previous name retired into the log file `.ships-log`. Containers
likewise carry generated **instance names**, recorded in the file
`.muster`; `up <service>` and `restart` act on the standing
deployment without renaming anything. Read the current names from
those files rather than remembering them.

If you have a `~/projects/` directory it is bind-mounted at
`/projects` in every container, and created if missing. To mount a
different directory (never edit `.env` by hand; it is generated by
`./generate-env.sh`):

```bash
PROJECTS_DIR=/path/to/projects ./basalt up
```

`up` keeps its own files inside the clone and the projects directory.
Outside them it changes the host only in these ways:

- `rmacs` and `grmacs`, shell commands that connect you to the
  console (see *Connecting*, below), are installed when you ask:
  `./basalt install-shell-functions` writes them to
  `~/.config/skewed-emacs/` and adds a line sourcing them to your
  shell's rc files.  Every `up` after that keeps them current; `up`
  on its own installs nothing.
- With `AI_CREDENTIALS` on (see *What a default deployment can
  touch*, above), an empty placeholder is created for each AI-tool
  credential file the console mounts that is missing, since Docker
  would mount a directory in its place.
- With `HOST_MCP_REFRESH=1`, if a `~/.claude.json` already routes MCP
  through some `mcp/mcp-exec` that no longer exists on disk (a moved
  or deleted clone), that entry is re-pointed at this clone's copy;
  entries routing through another live clone are left alone, so two
  deployments can share the file (a backup is kept; nothing else in
  the file is touched).  By default `up` leaves the file alone;
  `mcp/install-claude-code-config` adds this deployment's servers to
  it when you ask.


## Commands

```bash
./basalt <command>
```

| command | what it does |
|---|---|
| `up [service...]` | start the deployment, or named services only; `--pull` fetches fresh images |
| `down` | stop and remove all services |
| `restart [service...]` | restart one service, or all |
| `stop [service...]` | stop without removing containers |
| `status`, `ps` | container status |
| `logs [service]` | follow a service's logs |
| `emacs` | attach an emacsclient terminal to the console |
| `pull` | pull missing images (`PULL_ALWAYS=1` for latest) |
| `config` | show the merged compose configuration |
| `install-shell-functions` | (re)write the `rmacs`/`grmacs` helpers and add them to your shell's rc files |
| `clean` | remove this deployment's containers, network and volumes, and nothing of any other deployment (images stay); asks first |

Variant switches (`--lite`, `--default`, `--tui`, `--gui`, `--full`)
pick the console image variant for the invocation; the dev stack
defaults to `full`.

For a deployment that should survive host reboots unattended, hand
it to systemd:

```bash
cd systemd && sudo ./install
sudo systemctl start basalt       # likewise stop, restart
```

The units are named `basalt.*`, so they can be installed beside a
sibling deployment stack's units on the same host.

### Updating

Stop the deployment before pulling the repository, in case the pull
changes files a running stack would refuse to stop cleanly against:

```bash
cd ~/projects/basalt
./basalt down
git pull
./basalt up --pull
```

### Several deployments on one host

Any number of deployments (caves) can share one host (the mountain),
and since none holds the Docker socket by default, none can control
another's containers.  Give each further deployment a clone of its
own, in a projects directory of its own, and pin its settings in that
clone's `systemd/host.env`, which every `./basalt` command reads:

```bash
mkdir -p ~/caves/two && cd ~/caves/two
git clone https://github.com/genworks/basalt && cd basalt
cat > systemd/host.env <<EOF
PROJECTS_DIR=$HOME/caves/two
BASILISK_INSTANCE=two
BASILISK_PORT_OFFSET=100
NETWORK_IPV4_SUBNET=172.29.0.0/16
NETWORK_IPV6_SUBNET=fd00:ba5a:0:0:2::/80
EOF
./basalt up
```

| setting | keeps apart |
|---|---|
| `PROJECTS_DIR` | the files: each deployment sees only its own projects directory (the clone sits in it as `basalt/`) |
| `BASILISK_INSTANCE` | the compose project (`basalt-two`) and the container names (`two-` prefix); every clone is named `basalt`, so without it two clones would be one compose project |
| `BASILISK_PORT_OFFSET` | the published ports (6942, 19080, 29080 plus the offset) |
| `NETWORK_IPV4_SUBNET`, `NETWORK_IPV6_SUBNET` | the network: two networks cannot share a subnet, so pick ones no other network uses (`docker network inspect` shows theirs) |

The network name is generated fresh for each deployment and every
service wears its own project's labels, so nothing else needs
setting; each clone's `.env` and `systemd/host.env` carry its own
opt-ins.  Within any deployment the services keep their declared
hostnames (`console` resolves to that deployment's console), so
nothing configured against a service name needs to know which
deployment it runs in.  To reach another deployment's console from
the host, name it with a leading @-argument: `rmacs @two`.

The systemd units are named `basalt.*`, one set per host, so start
further deployments with `./basalt up` (or units of your own).

`BASILISK_INSTANCE` with `BASILISK_PORT_OFFSET` alone also runs a
second instance from the same clone, but the instances then share the
clone's projects directory and its generated `.env`, which holds only
the settings of the last `up`.
Each clone's `mcp/install-claude-code-config` and
`mcp/install-claude-desktop-config` add only that deployment's
servers to the client registries and leave the other's in place.


## Connecting

Ways in for a human user:

| way in | how |
|---|---|
| `rmacs` | the console, in your current terminal (after `./basalt install-shell-functions`) |
| `grmacs` | the console in a graphical frame, with `X11` on (falls back to the terminal without it, or without a display) |
| the web terminal | a terminal in your browser: `http://localhost:6942`, logging in as `basalt` with the password after the colon in `.secrets/webterm-credential` in the projects directory (`cat ~/projects/.secrets/webterm-credential`) |
| `./basalt emacs` | the console, without the shell helpers |

Detach from `rmacs`/`grmacs` with `ctrl-^`.


## MCP clients

`./basalt up` generates client registry files into `mcp/`, detecting
the platform as it goes:

| file | for |
|---|---|
| `mcp/claude_desktop_config.json` | Claude Desktop on this or another machine; `mcp/install-claude-desktop-config` splices it into Claude Desktop's config; walkthrough in [docs/CLAUDE_DESKTOP.md](docs/CLAUDE_DESKTOP.md) |
| `mcp/claude-code-mcp.json` | Claude Code on the host; `mcp/install-claude-code-config` splices it into `~/.claude.json` |
| `mcp/mcp.toml`, `mcp/mcp-container.json`, `mcp/mcp-windows.json` | other clients, and the agents inside the console |

**Agents in the console.** The `full` console variant ships terminal
agents (Claude Code, Gemini CLI, Codex, Grok) pre-configured with
the same registries, so an agent running at the console reaches the
same services an outside client would. The `lite` variant carries
none; outside clients work identically either way. Which agents, and
where each keeps its configuration, are documented with the image:
see
[readymacs/docker/README.md](https://github.com/genworks/readymacs/blob/devo/docker/README.md).

Every entry in these registries connects directly to the service it
names, with no intermediary gate: treat issuing them as issuing an
invitation. An authenticating front door for uninvited clients is a
supported pattern that the standard deployment does not configure.

Once a client is connected,
[`mcp/opening-prompt.md`](mcp/opening-prompt.md) is a suitable
ready-made first message.


## Running Basalt outside a development setup

The defaults suit a first run on a machine nobody prepared for
Basalt, a laptop or a cloud VM driven by an AI agent included:

| what | default | to change it |
|---|---|---|
| published ports: web terminal (6942), CCL engine (19080), SBCL engine (29080) | bound to `127.0.0.1`, reachable from this machine only | `BIND_ADDRESS=0.0.0.0` publishes them on every IPv4 address |
| the host's AI-tool credentials | not mounted | `AI_CREDENTIALS=1` mounts them into the console (below) |
| the host's X11 display | not mounted | `X11=on` mounts its socket directory into the console, for `grmacs` windows |
| image registry for the console and engines | `docker.io` (Docker Hub) | `IMAGE_REGISTRY=<registry>` pulls the same `genworks/` images from another registry (below) |
| the monitor | not running; each service restarts itself | `AUTOHEAL=on` runs it, with the Docker socket (*The monitor*, below) |
| memory | no cap | `CONSOLE_MEM_LIMIT=4g` caps the console, `ENGINE_MEM_LIMIT=8g` each engine |
| `~/.claude.json` | never touched by `up` | `HOST_MCP_REFRESH=1` lets `up` repair entries a moved clone left behind |

Each setting is read from the environment at every `./basalt up` and
recorded in the generated `.env`; put it in `systemd/host.env` to keep
it:

```bash
AI_CREDENTIALS=1 X11=on CONSOLE_MEM_LIMIT=4g ./basalt up
```

**Images.** The console and engine images are
`<registry>/genworks/readymacs` and `<registry>/genworks/gendl`, with
`IMAGE_REGISTRY` as the registry.  Docker Hub, the default, limits
anonymous pulls per address, and a cloud VM that shares its address
with others may be refused (HTTP 429, "too many requests").  Either
`docker login` with any Docker Hub account, which raises the limit, or
set `IMAGE_REGISTRY` to a registry that carries the same images, a
mirror of your own say.

**Ports.** The engines evaluate any Lisp a request carrying the
deployment's secret sends them (`/lisply/lisp-eval`), and their web
applications answer anyone, so an engine port reachable from a
network serves that network.  On WSL2 a port bound to `127.0.0.1`
still answers `localhost` in the Windows browser and the Windows MCP
clients.  Open the ports to a network only if you trust everyone on
it (*The shared secret*, below).  The MCP registries reach the
services through `docker compose exec`, not through these ports.

**AI-tool credentials.** With `AI_CREDENTIALS` on, the console mounts
`~/.claude/.credentials.json`, `~/.gemini/google_accounts.json`,
`~/.gemini/oauth_creds.json`, `~/.codex/auth.json` and
`~/.grok/auth.json` from the host, so the terminal agents in the
`full` console (Claude Code, Gemini CLI, Codex, Grok) use your
existing logins instead of asking you to log in again inside the
container.  The files are mounted read-write, since the tools refresh
their tokens, so anything running in the console can read and change
them.  Off, an agent in the console logs in for itself and keeps that
login only as long as the container.

**Recovery.** A wedged process cannot recover from within, and a
healthcheck only marks a container unhealthy.  So each service's
healthcheck also counts its failures in a row, and at the third
(about 90 seconds for the console, under 5 minutes for an engine) it
ends every process in its container but docker's own init, which is
PID 1 (`init: true`); the container exits, and its restart policy
(`unless-stopped`) starts it again.  `SIGKILL` also ends a Lisp
wedged past `SIGTERM`.  No container needs the Docker socket for this,
so any number of deployments can share a host without any of them
controlling another.  The checks `./basalt up` makes while services
start only probe, and never end anything.

**The monitor** (`willfarrell/autoheal`, pinned to release 1.2.0 by
digest) is the older way to the same end, now an opt-in: `AUTOHEAL=on
./basalt up` runs it, and an `up` without it takes it away again.  It
restarts a service that fails its healthcheck from outside, through
the Docker socket.  Every service of a deployment carries the label
`autoheal.<compose project>=true`, and the monitor watches that label
alone.  But **the Docker socket is the controls of the whole
mountain**: the Docker API, root on the host.  The label limits what
the monitor does, not what it could do: whoever controls the
monitor's image controls every container on the host, every other
deployment's included, and through them the base camp (the host
outside Docker), since a container started through the socket can
mount any of the host's files as root.  Leave it off unless a service
of yours cannot restart itself.  It mounts the socket and nothing
else.

**What each container can reach:**

| container | host files | network |
|---|---|---|
| console | the projects directory (read-write); `~/.emacs-local` and `~/.emacs-local-early` (read-only) when the first exists; the AI-tool credentials when `AI_CREDENTIALS` is on; the host's X11 socket directory when `X11` is on | the other services by name; outbound; its web terminal on `BIND_ADDRESS` |
| engine-ccl, engine-sbcl | the projects directory (read-write) | the other services by name; outbound; HTTP on `BIND_ADDRESS` |
| monitor (only when `AUTOHEAL` is on) | the Docker socket, which reaches every container and file on the host | the other services by name; outbound |

The projects directory (`~/projects` unless `PROJECTS_DIR` names
another) is created if missing and is shared by every container, so
point `PROJECTS_DIR` at a directory holding only what the deployment
should see.  Keep this clone in it as `basalt/`: the console reads its
search corpora and banner from there.

**The shared secret.** `.secrets/lisply-secret` in the projects
directory (beside `basalt/`) is made at the first `./basalt up` when
it is missing, and a secret you put there first is kept. The engines
and the console answer their Lisply endpoints, the ping aside, only to
a client that sends it; every MCP launcher this deployment writes
sends it, and a changed secret takes effect on the next request, with
no restart. Each `up` gives the file to the docker group at mode 640,
so a service that runs under its own user (the proxy's) can read it
through its group membership; a service that cannot read the secret
refuses every request. A client of your own sends it as the
`X-Lisply-Secret` header:

```bash
curl -H "X-Lisply-Secret: $(cat ~/projects/.secrets/lisply-secret)" \
     -d '{"code": "(+ 1 2)"}' http://localhost:19080/lisply/lisp-eval
```

`.secrets/webterm-credential` beside it holds the web terminal's
login (`basalt:<password>`), made the same way; delete it and `up`
again for a new password.


## The configuration, and the generated files

The deployment's configuration is `basalt.sexp`, the one file
written by hand. Its companion `glossary.sexp` defines the
configuration vocabulary and the display strings; editing either
requires no change to any shipped code. The generator reads the configuration file named
for its own directory and **no other**: configuration written for a
differently-named build system is not read, and the error names both
files.

After editing the configuration, regenerate:

```elisp
(load-file "/projects/basalt/generate-configs.el")
(skewed-generate-configs "/projects/basalt/")
```

This is commonly run from the console of an already-running
deployment, in preparation for starting another.

Generated outputs include, among others:

| generated file | what it is |
|---|---|
| `docker-compose.yml` | the compose configuration the deployment runs from |
| `mcp/mcp*.json`, `mcp/mcp.toml` | MCP client registries |
| `generated/services-generated.el` | the console's copy of the service inventory |
| `generated/crew.env` | the **service ledger**: each role, the hostname of the service filling it, and that service's declared ports |
| `generated/vocabulary.env` | display strings for startup and status output |

The generated files are outputs. Never edit them directly; edit the
configuration and regenerate.


## Adding services

Everything beyond the standard set, such as licensed engine variants,
an ingress (reverse proxy) or a monitoring dashboard, arrives by
**stack repository**: a repository beside this one, one per deployment
design, carrying its own additional configuration. Stack
configuration is **sparse**: it states only what deviates from or
adds to the base, and inherits the rest.

```bash
mkdir ~/projects/my-stack && cd ~/projects/my-stack
$EDITOR basalt.sexp            # your deviations and additions
```

A stack repository may be named anything; its configuration file is
always named for the build system it feeds, hence `basalt.sexp`
here.

Generate the stack's output files, then install them and start:

```elisp
(load-file "/projects/basalt/generate-configs.el")
(skewed-generate-configs "/projects/my-stack/")
```

```bash
./install                      # copies the outputs into ../basalt/
cd ../basalt && ./basalt up
```

Set `BASILISK_DIR=` if your Basalt clone is not the sibling
directory. Re-run *both* the generation and `./install` after every
configuration edit.

Configuration that must name other services, such as an ingress's
routing rules or a services-init hook, names a **role and a port**:
`${BASILISK_POST_CAPTAIN_ROOM}` is the hostname of the service
filling the console role, `${BASILISK_POST_CAPTAIN_HTTP_PORT}` that
service's declared HTTP port, and so on per role and port name. Both
resolve against the service ledger at start time, so routing rules
survive service renames and the configuration's declared ports stay
the single source of truth; no literal hostnames or ports belong in
any template.

**Bringing your own image** is not a special case: a stack repository
whose configuration adds one more service. It joins the deployment's
network and resolves by name from every container. An image deployed
with no role is entered on the roster as **unassigned**
(`unassigned-<repo>`): running and monitored, assigned to nothing.


## A configuration of your own

A stack repository can only **add**. For a deployment that runs
*only* what you declare, fork this repository, rename it for your
own system, name the configuration file to match, and cut the
service list to taste. The generator derives everything from the
directory name, so the rename requires no code changes.

Startup will **warn and proceed** for every standard role you omit:
a console is recommended, not required, and a deployment without one
is a standalone service group rather than an interactive one.


## License

Copyright © 2026 Gornskew Enterprises. Basalt modifications
copyright © 2026 Genworks International.

Basalt is free software, released under the **GNU Affero General
Public License, version 3 or later**; the full text is in
[LICENSE](LICENSE). The images a deployment pulls carry their own
terms, stated at their own registries. Provenance and the upstream
relationship are recorded in [UPSTREAM.md](UPSTREAM.md).

## Origin of record

The origin of record for this repository is maintained by **Genworks
International**, and mirrored to
[github.com/genworks/basalt](https://github.com/genworks/basalt).
Public issues and pull requests may be lodged against the github
mirror.
