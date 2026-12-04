;;; glossary.sexp - the Basalt register dictionary
;;; -*- mode: lisp-data; -*-

;; Copyright © 2026 Genworks International
;;
;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU Affero General Public License as
;; published by the Free Software Foundation, either version 3 of the
;; License, or (at your option) any later version.  Distributed WITHOUT
;; ANY WARRANTY; see <https://www.gnu.org/licenses/agpl-3.0.html>.

;;; A LIVING DOCUMENT.  This fork writes its configuration in the
;;; Basalt register; the generator upstream reads its own keys
;;; natively.  :terms maps this register's keys onto the ones the
;;; generator reads -- substituted immediately after reading, so no
;;; shipped code changes.  Terms may be used only as KEYS in
;;; basalt.sexp, never as values.  (String values -- hostnames, image
;;; references, :requires tokens -- pass through untranslated.)
;;;
;;; :vocabulary is the dictionary's other half: the strings the
;;; generator and startup COIN (roster prefixes, startup titles,
;;; absence warnings, the shell hailing-call names).  Entries here
;;; override the upstream defaults via generated/vocabulary.env;
;;; anything omitted falls back.

(
 :terms
 (:services           :crew
  :mcp                :cyborg-passengers-allowed?
  :mcp-wrapper        :mcp
  :environment        :space-suit
  :volumes            :cargo-bays
  :source             :dockside
  :target             :stowed-at
  :ports              :hailing-frequencies
  :container          :aboard
  :host               :galaxy
  :hostname           :module
  :registry-namespace :provenance
  :no-default-volumes :no-default-cargo?
  :search-corpora     :chart-locker
  :image-variant      :strain
  :image              :species
  ;; The role system.  Substitution is position-blind, so these carry
  ;; role NAMES (value position) as well as the table keys.  A term
  ;; must therefore never be reused elsewhere in basalt.sexp with a
  ;; different meaning.
  :roles              :postings
  :role               :post
  :console            :captain
  :engine-ccl         :first-officer
  :engine-sbcl        :ships-engineer
  :ingress            :transporter-chief
  :dashboard          :communications-officer
  :monitor            :doctor)

 ;; THE LORE (2026-12-04): the words Basalt's prose uses for where a
 ;; deployment runs, each with its plain technical meaning.  Prose
 ;; only -- no key, variable or command takes these names -- and where
 ;; a sentence is about security, the plain meaning is stated with the
 ;; word.  The generator reads nothing here.
 :lore
 (:host      "the host: the computer or VM, the base camp plus the mountain"
  :base-camp "the base camp: the host outside Docker -- its files, its display, its users and their tools; where the people stay (visitors and users, and operators and agents on their way up)"
  :mountain  "the mountain: everything in Docker -- the engine and all its containers, networks and volumes; the Docker socket is the controls of the whole mountain"
  :cave      "a cave: one deployment, a compose stack and its network up in the mountain, self-contained and outfitted by its opt-ins; its services talk to each other freely on its own network, but a cave is isolated from every other cave, in control and in traffic, and reaches down into the base camp only as far as its opt-ins say")

 ;; Every string-valued key here emits as BASILISK_VOCAB_<KEY> in
 ;; generated/vocabulary.env, and the startup scripts read those in
 ;; place of their upstream defaults.  Values may be printf formats
 ;; (%s slots must match the upstream default's).  The :nocap-* group
 ;; lands inside a single-quoted printf format via sed, so those
 ;; values must avoid single quotes, `|' and `&'.
 ;;
 ;; The register here is deliberately NEUTRAL, PRECISE IT/computer
 ;; terminology -- serving an open-source Lisp/Linux hacker and a
 ;; corporate IT professional alike (the user, 2026-09-02).
 :vocabulary
 (:stowaway-designator "unassigned"
  ;; the lore's words (:lore above), for startup's prose
  :base-camp "base camp"
  :mountain "mountain"
  :cave "cave"
  :muster-titles (:captain       "Console"
                  :first-officer "Engine (CCL)"
                  :engineer      "Engine (SBCL)"
                  :pilot         "Ingress"
                  :comm          "Dashboard"
                  :doctor        "Monitor"
                  :stowaway      "Unassigned"
                  :crew          "Service")
  :no-ingress-warning "no ingress service configured: nothing fronts HTTP; ports publish directly"
  ;; The shell convenience commands for reaching the containerized
  ;; Emacs (the upstream words are rmax/grmax).
  :hail-term "rmacs"
  :hail-gui  "grmacs"
  ;; Startup's report on the console's search corpora (the upstream
  ;; words are "chart locker").
  :locker-lodged   "search corpora: %s provides %s"
  :locker-empty    "search corpora: no engine image carries a corpus (lisply.corpus label); the console searches its built-in index"
  :locker-indexing "search corpora: indexing %s from %s, in the background"

  ;; Deployment naming (generate-env.sh)
  :ship-minted "Generated deployment name: %s (recorded in %s)"
  :ship-buried "Previous deployment name %s retired to the deployment log (%s)"

  ;; Startup lock and lifecycle
  :slipway-busy "another start or stop holds the startup lock; waiting (up to 120s)..."
  :slipway-timeout "could not acquire the startup lock after 120s -- is another start wedged? (lock: %s)"
  :slipway-take "Starting deployment %s"
  :rouse "Starting services on the standing deployment%s: %s"
  :old-ship-retires "Stopping the standing deployment '%s' before the new start"
  :old-ship-protest "the previous deployment did not stop cleanly (see generated/last-stand-down.log)"
  :stand-down "Stopping deployment %s"
  :net-released "Deployment network '%s' was left in use by down; released it (try %s)"
  :net-held "Deployment network '%s' is still in use after down%s"

  ;; Instance naming
  :muster-head "Assigning container instance names:"
  :muster-stands "%s stays in place as the %s"
  :muster-relieves "%s replaces %s as the %s"
  :muster-joins "%s starts as the %s"
  :crew-by-net "(containers found by network lookup instead)"
  :no-ledger "no service ledger in generated/; services start without instance names (service-slug container names)"
  :oath "records its identity"
  :oath-to "with deployment %s"

  ;; Ledger-driven templates
  :templates-no-ledger "templates/ present but no service ledger in generated/; templates NOT rewritten"
  :template-rewrote "Rewrote %s -> generated/%s from the service ledger"

  ;; Health validation
  :validate-head "Health validation: polling each service every %ss (%ss budget and %s restarts allowed each)"
  :validated-all "All services validated in %ss; the deployment is up"
  :unhurried "warming up in the background (start-on-demand; not gating startup)"
  :cap-missing "%s: fills a role requiring \"%s\" but image %s does not list it (provided at runtime?)"
  :empty-head "DEPLOYMENT IS EMPTY: compose reports NO running containers."
  :empty-why1 "Either nothing started (check the compose output and the journal"
  :empty-why2 "above) or it is deliberately running with no services."
  :empty-validate "Nothing to validate; reporting success on an EMPTY deployment."

  ;; Image pulls
  :pull-all "Pulling every image fresh (PULL_ALWAYS set)"
  :pull-none "All images already present; nothing to pull"
  :pull-some "Pulling: %s"

  ;; MCP client configuration
  :mcp-open "Generating MCP client configurations (JSON + TOML)..."
  :mcp-posted "MCP client configurations written for container CLI, Windows, Codex, and Grok"
  :roster-head "Service roster:"
  :no-keeper-up "no container found for the %s -- is the deployment up?"
  :no-keeper-merge "no container found for the %s; skipping MCP config merge"
  :no-keeper-refresh "no container for the %s; skipping Emacs service refresh"

  ;; The berth check: a published port already held before the raise
  :berth-taken "Port %s (the %s) is already held by container %s, which is not part of this deployment"
  :berth-clear "Remove it:"
  :berth-host "Port %s (the %s) is already held by a process on this host, not a container"
  :berth-host-find "Find it:"
  :berth-move "Or publish elsewhere:"
  :berth-abort "Startup stops here; nothing was created."

  ;; The welcome block and the generated shell helpers
  :welcome "Services are up."
  :welcome-head "Reaching the console (Emacs)"
  :hail-term-desc "terminal emacsclient into the console, right here (detach with ctrl-^)"
  :hail-web-desc "the same console in a browser (ttyd)"
  :hail-instance-desc "reach another deployment on this box"
  :mcp-head "Connecting AI clients (MCP registries, written to mcp/)"
  :hail-activate "(just written: open a new terminal, or run  . %s  to use them in this one)"
  :welcome-note1 "(The next bare 'up' creates a NEW deployment under a fresh name;"
  :welcome-note2 "the old name is retired to the deployment log, containers and all.)"

  ;; `help'.  The command list and examples are the same in both
  ;; registers; only the prose blocks and the coined descriptions are
  ;; ours.  The prose blocks are printf formats and may span lines
  ;; (the value is emitted single-quoted, and sh reads it back whole);
  ;; keep the %s slots of the upstream default.  The service names
  ;; are not listed here: startup reads them from the generated
  ;; ledger, so they follow basalt.sexp on their own.
  :module-word "service"
  :help-intro "Basalt -- runs a Basalt deployment: the standard one runs an
interactive console (Emacs) and two engine services (Gendl on CCL and
on SBCL), joined on one Docker network and health-validated; each
restarts itself when its healthcheck keeps failing, and a monitor
(autoheal, with the Docker socket) runs only with AUTOHEAL on.
Anything more (an ingress, licensed engine variants) arrives by
overlay: a *-stack repo installed beside this one.

Services answer to their names (listed under SERVICES below);
containers carry a generated instance name, fresh at every full start
(read them with '%s status', or from .muster).
%s and ./compose-dev are the same file, so nothing that
already says compose-dev breaks.  See BASALT.md and README.md."
  :help-cmd-up "Start the deployment, or named services only (default: all)"
  :help-cmd-down "Stop and remove the whole deployment"
  :help-cmd-restart "Restart one service, or all"
  :help-cmd-stop "Stop without removing containers"
  :help-cmd-logs "A service's logs"
  :help-cmd-status "Each service, its instance name, and its health"
  :help-cmd-emacs "Attach an emacsclient terminal to the console"
  :help-modules "    Services are defined in docker-compose.yml and any other .yml
    files in this directory (generated from %s, the editable
    configuration).  The services of this deployment:
    %s,
    plus whatever an installed overlay adds."
  :help-variant-of "console image"
  :help-network "    Services communicate via one Docker network per deployment,
    carrying the deployment name (generate-env.sh records it in .ship;
    DOCKER_NETWORK_NAME in .env)"
  :nocap-no-docker "%s: docker not found on this host -- no way to reach the console."
  :nocap-not-running "%s: the console is present but not running (container \"%s\" is stopped)."
  :nocap-start "  Start it:  docker start %s"
  :nocap-absent "%s: no console container on this deployment (no \"%s\" container)."
  :nocap-bring-up "  Create one:  ./basalt up"
  :nocap-instance "  Another deployment on this box?  %s @<instance>"))
