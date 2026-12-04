;;; basalt.sexp - the base Basalt stack configuration
;;; -*- mode: lisp-data; -*-

;; Copyright © 2026 Gornskew Enterprises
;; Basalt modifications copyright © 2026 Genworks International
;;
;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU Affero General Public License as
;; published by the Free Software Foundation, either version 3 of the
;; License, or (at your option) any later version.  Distributed WITHOUT
;; ANY WARRANTY; see <https://www.gnu.org/licenses/agpl-3.0.html>.

;;;
;;; The stack configuration: which services run in every Basalt
;;; deployment as installed.  This file is written in the Basalt
;;; register; glossary.sexp beside it maps these keys (and the role
;;; names) onto the ones the generator reads natively.  Only the
;;; generator's outputs speak docker and compose.
;;;
;;; Edit this file, then run (skewed-generate-all-configs) to regenerate:
;;;
;;;   - docker-compose.yml         (base compose config)
;;;   - mcp/mcp-container.json     (for claude/gemini CLI inside container)
;;;   - mcp/mcp-windows.json       (for Claude Desktop on Windows via WSL)
;;;   - mcp/mcp.toml               (for Codex CLI and Grok CLI)
;;;   - generated/services-generated.el
;;;   - generated/vocabulary.env   (from glossary.sexp :vocabulary)
;;;
;;; DO NOT EDIT the generated files directly.
;;;
;;; A deployment takes on more services by OVERLAY: each host's *-stack
;;; repo carries its own configuration in this same register (an
;;; ingress, licensed engine variants), generated with that repo's
;;; prefix and merged by Docker Compose at up-time.  A subtractive
;;; rebuild -- trimming the base set of services -- is a fork of this
;;; repo, not an overlay.
;;;
;;; The console image ships in several variants (devo-full,
;;; devo-default, devo-lite, ...): the variant is the tag half of the
;;; image reference, so the build variant is already part of the image
;;; designation.  docker/BUILD.md in readymacs carries the detail;
;;; EMACS_IMAGE_VARIANT in .env (or a --lite/--full switch) picks the
;;; variant a host runs, and this dev stack defaults to full.


(
 :meta
 (:version "2.0"
  :description "base Basalt stack configuration")

 :defaults
 (:restart "unless-stopped"
  :volumes ((:source "${PROJECTS_DIR}" :target "/projects"))
  :timezone "${TZ:-Etc/UTC}"
  :network-ipv6 t
  ;; Deviation from the upstream defaults: a Basalt deployment can run
  ;; beside an upstream one on the same host without the two networks
  ;; contending for one address pool.  Each further deployment (cave)
  ;; on the host names subnets of its own
  ;; (NETWORK_IPV4_SUBNET, NETWORK_IPV6_SUBNET; README, "Several
  ;; deployments on one host"), since two networks cannot share one.
  :network-ipv4-subnet "${NETWORK_IPV4_SUBNET:-172.21.0.0/16}"
  :network-ipv6-subnet "${NETWORK_IPV6_SUBNET:-fd00:ba5a::/80}"
  ;; Open files per service, unless a service sets its own.  Docker on a
  ;; Debian 13 host gives containers a soft limit of 2^30, and CCL (like
  ;; CLISP and CMUCL) closes every descriptor up to it for each
  ;; subprocess, so each run-program from a CCL engine took minutes.
  ;; 65536 leaves plenty of sockets for a serving engine and costs CCL
  ;; about 8 ms a subprocess.
  :ulimits ((:resource :nofile :soft 65536 :hard 1048576)))

 ;; How MCP clients connect: the lisply-mcp receiver that every service
 ;; with :mcp enabled answers through.
 :mcp-wrapper
 (:wrapper-path-container "/home/emacs-user/lisply-mcp/scripts/mcp-wrapper.js"
  :request-timeout-ms 30000)

 ;; SEARCH CORPORA this deployment indexes itself from the projects
 ;; directory, for the console's lisply_search -- beside the corpora
 ;; the engine images carry in their own images (the lisply.corpus
 ;; label).  Each entry: (:corpus NAME :root DIR-IN-CONTAINER :subdirs
 ;; (D ...) :distribution :public|:internal); startup draws
 ;; generated/chart-locker.tsv (the upstream file name) from it and
 ;; indexes each one.  None by
 ;; default: a stack repository names what its projects directory
 ;; holds.  Contract: lisply-mcp CORPUS.md.
 :search-corpora ()

 ;; ROLE QUALIFICATIONS: what an image must be capable of to fill each
 ;; role.  Requirements only -- deliberately NOT a service catalogue.
 ;; An image states its CAPABILITIES in its own manifest (the
 ;; basilisk.capabilities label -- the single source of truth for what
 ;; an image can do), and startup verifies the match, warning and
 ;; proceeding: an ability may also be provided at runtime (a
 ;; services-init hook, at boot or later), which the manifest cannot
 ;; know.  A service's :role may be a LIST -- one service filling
 ;; several roles, none primary, ordering meaningless -- and its name
 ;; is a slug incorporating every role it fills, abbreviation allowed.
 ;;
 ;; The :requires strings are matched EXACTLY against each image's
 ;; manifest, so they are quoted verbatim from the upstream images and
 ;; are not translated here.
 :roles
 (;; A readymacs console is recommended, not required -- the
  ;; qualification scheme says exactly that: a console from another
  ;; image starts with a warning and proceeds.  (The upstream console
  ;; images declare the "readymax" capability token, so that is the
  ;; verbatim string matched here; images through the rename
  ;; transition also carry the elder "skewed-emacs" token.)
  (:role :console :requires ("readymax"))
  (:role :engine-ccl
   :description "The CCL engine: Gendl on Clozure CL; the interactive engine that assists the console and its users."
   :requires ("gendl"))
  (:role :engine-sbcl
   :description "The SBCL engine: Gendl on SBCL; the second implementation, to check against."
   :requires ("gendl"))
  (:role :ingress :requires ("reverse-proxy"))
  ;; The dashboard role comes with no service in the base set -- its
  ;; requirements are stated, and a service to fill it arrives by
  ;; stack repository.
  (:role :dashboard
   :description "Runs the monitoring dashboard; polls the fleet."
   :requires ("bridge viewscreen operations")))

 :services
 (
  ;; SERVICE KEYS ARE HOSTNAMES; CONTAINERS TAKE INSTANCE NAMES.  Each
  ;; entry names its :hostname -- the plain service word that becomes
  ;; the compose service key, the in-network hostname, and the MCP
  ;; server name (console, engine-ccl, engine-sbcl, monitor).  The
  ;; CONTAINER NAME is a generated instance name, assigned at startup
  ;; and persisted in .muster -- so a recreate under a fresh name is
  ;; exactly that: a fresh instance, same service.  The image is
  ;; stated as :registry-namespace (where it comes from) plus :image
  ;; (repo:tag -- the tag half carrying the build variant).
  ;;
  ;; ONLY :image IS REQUIRED of a service entry.  :name is the
  ;; author's slug and optional: absent, it derives from :hostname,
  ;; else from the roles filled (hyphen-joined), or, for an image
  ;; deployed with NO assigned role -- entered on the roster as
  ;; unassigned -- as unassigned-<repo>, the prefix making one obvious
  ;; from its name alone.  :registry-namespace is only needed off
  ;; Docker Hub's library; :role only when capabilities are expected
  ;; of the service.
  (:role :console
   :hostname "console"
   :description "The interactive control console, and the longest-lived process in the stack."
   :type "emacs-lisp"
   ;; The console runs the Readymacs image, published to
   ;; genworks/readymacs on Docker Hub since 2026-09-09 (it still
   ;; declares the upstream "readymax" capability token).
   :sku-label "readymacs"
   :mcp t
   ;; IMAGE_REGISTRY is the one image-prefix setting for the Genworks
   ;; images (this console and both engines): docker.io (Docker Hub) by
   ;; default, or any registry that carries the same genworks/ images,
   ;; a mirror of your own say.  Anonymous pulls from Docker Hub are
   ;; rate-limited per address, which a shared cloud address exhausts.
   :registry-namespace "${IMAGE_REGISTRY:-docker.io}/${EMACS_IMAGE_NAMESPACE:-genworks}"
   :image "${EMACS_IMAGE_BASE:-readymacs}:${EMACS_IMAGE_BRANCH:-devo}-${EMACS_IMAGE_VARIANT:-full}"
   ;; Published ports bind to BIND_ADDRESS: this machine only
   ;; (127.0.0.1) unless the operator opens them, with 0.0.0.0 for every
   ;; IPv4 address.  Each answers without authentication, the engines
   ;; with arbitrary evaluation.
   :ports ((:name "http" :container 7080)
           (:name "webterm" :container 6942 :host "${BIND_ADDRESS:-127.0.0.1}:${TTYD_HOST_PORT:-6942}"))
   :environment (("WEBTERM" . "${WEBTERM:-ttyd}")
                 ("WEBTERM_PORT" . "6942")
                 ;; The web terminal asks for a login (ttyd -c), made per
                 ;; deployment by generate-env.sh: a page in a browser on
                 ;; this machine reaches 127.0.0.1 too, and ttyd's
                 ;; WebSocket is not held to the same-origin rule.
                 ;; WEBTERM_ARGS adds flags of the operator's own.  (Not
                 ;; a required variable: every compose command reads
                 ;; this file, `down' on an .env from before included.)
                 ("WEBTERM_ARGS" . "${WEBTERM_CREDENTIAL:+-c ${WEBTERM_CREDENTIAL}} ${WEBTERM_ARGS:-}")
                 ("TERM" . "xterm-256color")
                 ("COLORTERM" . "truecolor")
                 ;; where the search corpora are mounted (below)
                 ("LISPLY_SEARCH_CORPORA" . "/lisply/corpora")
                 ;; The console flies the deployment's own marquee
                 ;; (dot-files/console-banner.txt, mounted read-only
                 ;; below) rather than the image's built-in guises;
                 ;; honored by the dashboard once the image carries the
                 ;; banner-override hook.
                 ("SKEWED_DASHBOARD_BANNER_FILE" . "/basalt/console-banner.txt")
                 ("SKEWED_DASHBOARD_BANNER_TITLE" . "Ready when you are.")
                 ("SKEWED_DASHBOARD_FOOTER" . "Brought to you by 𝙶𝚎𝚗𝚠𝚘𝚛𝚔𝚜 𝙸𝚗𝚝𝚎𝚛𝚗𝚊𝚝𝚒𝚘𝚗𝚊𝚕"))
   ;; The search corpora, refreshed at every startup from the engine
   ;; images' own corpora and the :search-corpora above; the console
   ;; merges them over its built-in index, a corpus here replacing a
   ;; same-named built-in one, so the Gendl searched is the Gendl
   ;; running.  They live in the deployment's own volume (`corpora'),
   ;; since the console writes them.  Then the banner, read-only from
   ;; this clone: the clone lies OUTSIDE the projects directory
   ;; (2026-12-04), where no container can rewrite what the base camp
   ;; runs, and that file is all of it a container sees.  It is mounted
   ;; at /basalt rather than at a path under /projects: Docker would
   ;; make the mount point inside the projects directory, as root.
   ;; Then what the console may take from the host.
   ;;
   ;; The AI tools' credentials (Claude Code, Gemini CLI, Codex, Grok)
   ;; are OPT-IN: mounted only while AI_CREDENTIALS is on
   ;; (AI_CREDENTIALS=1 ./basalt up, or pinned in systemd/host.env), so
   ;; the agents in the console use the logins of the host's own
   ;; tools.  Off, nothing under the home directory is mounted or
   ;; created, and an agent in the console logs in for itself.
   ;; ~/.emacs-local and ~/.emacs-local-early are mounted only when the
   ;; first exists (generate-env.sh sets EMACS_LOCAL_SRC then), so a
   ;; host without them gets no empty directories made for them.
   :volumes ((:source "corpora" :target "/lisply/corpora" :mode "rw")
             (:source "./dot-files/console-banner.txt"
              :target "/basalt/console-banner.txt" :mode "ro")
             (:source "${USER_HOME}/.claude/.credentials.json"
              :target "/home/emacs-user/.claude/.credentials.json"
              :opt-in "AI_CREDENTIALS")
             (:source "${USER_HOME}/.gemini/google_accounts.json"
              :target "/home/emacs-user/.gemini/google_accounts.json"
              :opt-in "AI_CREDENTIALS")
             (:source "${USER_HOME}/.gemini/oauth_creds.json"
              :target "/home/emacs-user/.gemini/oauth_creds.json"
              :opt-in "AI_CREDENTIALS")
             (:source "${USER_HOME}/.codex/auth.json"
              :target "/home/emacs-user/.codex/auth.json"
              :opt-in "AI_CREDENTIALS")
             ;; Credentials only -- never mount all of ~/.grok: it
             ;; would shadow the image's own grok binary under
             ;; ~/.grok/bin and downloads.
             (:source "${USER_HOME}/.grok/auth.json"
              :target "/home/emacs-user/.grok/auth.json"
              :opt-in "AI_CREDENTIALS")
             ;; The base camp's X11 socket directory, for graphical
             ;; frames (grmacs), mounted only while X11 is on.  A client
             ;; of an X display can read its keystrokes and screen and
             ;; type into its windows, so with it the console reaches
             ;; down into the base camp (the host outside Docker): the
             ;; desktop session of the person running the deployment.
             (:source "/tmp/.X11-unix" :target "/tmp/.X11-unix" :mode "rw"
              :opt-in "X11")
             (:source "${EMACS_LOCAL_SRC:-/nonexistent}/.emacs-local"
              :target "/home/emacs-user/.emacs-local" :mode "ro"
              :opt-in "EMACS_LOCAL_SRC")
             (:source "${EMACS_LOCAL_SRC:-/nonexistent}/.emacs-local-early"
              :target "/home/emacs-user/.emacs-local-early" :mode "ro"
              :opt-in "EMACS_LOCAL_SRC"))
   ;; How this service shows on a monitoring dashboard.  :in-stack is
   ;; the ONLY routing allowed for the :emacs kind -- emacs lisply
   ;; has no token gate, so it never rides a public path.  From
   ;; outside the stack, the console is sampled through that
   ;; deployment's own gendl-ccl proxy (publish-emacs-metrics!),
   ;; which is gated.
   :probe (:in-stack (:kind :emacs
                      :url "http://console:7080/lisply/lisp-eval"
                      :alert-mb 2000)
           :remote (:kind :metrics
                    :path "/eyes-only-metrics/skewed-emacs"
                    :alert-mb 2000))
   ;; No memory cap unless CONSOLE_MEM_LIMIT names one (4g, say); 0,
   ;; the default, means none.  ENGINE_MEM_LIMIT does the same for
   ;; each engine.  A cap suits a shared or small host; a large model
   ;; in an engine may need more than a guess would allow.
   :mem-limit "${CONSOLE_MEM_LIMIT:-0}"
   ;; SELF-RESTART (2026-12-04): after :restart-after failed checks in a
   ;; row the service ends itself, and its restart policy starts it
   ;; again -- the recovery a monitor would make, with no Docker socket.
   ;; It needs an init as PID 1 (:init? t, docker's tini), so that the
   ;; container exits when its process is killed.  Same for each engine.
   :init? t
   :healthcheck (:endpoint "/lisply/ping-lisp" :interval "30s" :restart-after 3))

  ;; The CCL engine: the interactive engine that assists the console
  ;; and its users.  The service name says the duty and the
  ;; implementation (engine, on CCL); the image name says the
  ;; software (gendl, ccl variant); the :image pin is what GUARANTEES
  ;; the match -- the role states the duty, the image states the
  ;; software.  The engine-sbcl service below is the same engine on
  ;; SBCL.
  (:role :engine-ccl
   :hostname "engine-ccl"
   :description "The CCL engine: Gendl on Clozure CL; the interactive engine that assists the console and its users."
   :type "common-lisp"
   :registry-namespace "${IMAGE_REGISTRY:-docker.io}/${GENDL_IMAGE_NAMESPACE:-genworks}"
   :image "${GENDL_IMAGE_BASE:-gendl}:${GENDL_IMAGE_BRANCH:-devo}-ccl"
   :ports ((:name "http" :host "${BIND_ADDRESS:-127.0.0.1}:${GENDL_CCL_HOST_PORT:-19080}" :container 9080)
           (:name "swank" :container 4200))
   :mcp t
   ;; One probe for the pair of engine services, and it rides here:
   ;; this one carries the metrics publisher; the sbcl service
   ;; publishes nothing, so there is no tile to ask for.  No
   ;; :in-stack form either -- a local dashboard samples its own
   ;; deployment's image without a probe entry.
   :probe (:remote (:kind :metrics
                    :path "/eyes-only-metrics/gendl-ccl"
                    :alert-mb 1200))
   :mem-limit "${ENGINE_MEM_LIMIT:-0}"
   :init? t
   :healthcheck (:endpoint "/lisply/ping-lisp" :interval "72s" :restart-after 3))

  ;; The SBCL engine: Gendl on SBCL.
  (:role :engine-sbcl
   :hostname "engine-sbcl"
   :description "The SBCL engine: Gendl on SBCL; computation and geometry for the stack and its users, and the second implementation to check against."
   :type "common-lisp"
   :registry-namespace "${IMAGE_REGISTRY:-docker.io}/${GENDL_IMAGE_NAMESPACE:-genworks}"
   :image "${GENDL_IMAGE_BASE:-gendl}:${GENDL_IMAGE_BRANCH:-devo}-sbcl"
   :ports ((:name "http" :host "${BIND_ADDRESS:-127.0.0.1}:${GENDL_SBCL_HOST_PORT:-29080}" :container 9090)
           (:name "swank" :container 4210))
   :mcp t
   :mem-limit "${ENGINE_MEM_LIMIT:-0}"
   :init? t
   :healthcheck (:endpoint "/lisply/ping-lisp" :interval "90s" :restart-after 3))

  ;; The monitor (added 2026-07-26, after a console fell into an
  ;; unbounded call and could not recover from within) restarts any
  ;; service of THIS deployment that fails its healthcheck: every
  ;; generated service carries the label autoheal.<compose
  ;; project>=true, and the monitor watches that label alone.
  ;;
  ;; OFF unless AUTOHEAL is on (2026-12-04): the services restart
  ;; themselves now (SELF-RESTART, on the console above), and the
  ;; monitor works through the Docker socket: the Docker API itself,
  ;; the controls of the whole mountain (every container on the host,
  ;; any other cave's included).  The label limits what autoheal DOES,
  ;; not what it CAN do, and through the socket the base camp (the host
  ;; outside Docker) is reached too: a container started through it can
  ;; mount any of the host's files as root.  So the
  ;; entry opts in whole (generated/opt-in-AUTOHEAL.yml), its image is
  ;; pinned by digest to the last release (1.2.0), and it takes none of
  ;; the default volumes: it needs the socket and nothing else.
  (:role :monitor
   :hostname "monitor"
   :description "Watches for hung services and restarts them."
   :type "utility"
   :opt-in "AUTOHEAL"
   :registry-namespace "willfarrell"
   :image "autoheal:1.2.0@sha256:31f580ef0279eaced5b38d631b08c474d70d8403c1c2fdd6ddcf2e879d5f3f7c"
   :environment (("AUTOHEAL_CONTAINER_LABEL" . "autoheal.${COMPOSE_PROJECT_NAME:-default}")
                 ("AUTOHEAL_INTERVAL" . "15")
                 ("AUTOHEAL_START_PERIOD" . "60"))
   :no-default-volumes t
   :volumes ((:source "/var/run/docker.sock"
              :target "/var/run/docker.sock")))
  )
 )
