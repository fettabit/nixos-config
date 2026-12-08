# Feature-Based Module Layout — Design

**Date:** 2026-12-07 · **Status:** approved by jftx 2026-12-07 · **Epic:** #52 (sub-issues #50 phase 0, #51 phase 1, #32 DNS) · **Plan:** `docs/superpowers/plans/2026-12-07-feature-layout.md` · **Branches:** `chore/layout-cleanup` (Phase 0; also carries this spec and the plan), `refactor/feature-layout` (Phase 1) · **Visual walkthrough:** https://claude.ai/artifact/1m6MkXZqrmQBEj8Ecx9vGn (private)

Reorganize `~/nixos` from a **layer** split (`modules/system/` vs `modules/home/`)
to a **feature** split (`hosts/<name>/`, `modules/core/`, `modules/desktop/`,
`modules/apps/`). Every file stays a plain NixOS module; a file that needs
user-level config carries it inline under `home-manager.users.jftx`. No new
flake inputs. A small cleanup PR of stale items lands first, so the move
itself can be verified as "same system, different files".

**Why.** jftx is learning NixOS and Linux and came back to this repo after
weeks away. Today one feature is spread over several files on both sides of
the layer split (Proton: 4 files, caelestia: 6), and two grab-bag package
lists hold everything else. A home lab / server is planned "in time"; it
should be able to import a clean set of machine basics without inheriting
Hyprland, greetd, Steam and Flatpak.

This document carries the survey, every decision with its alternatives, the
target layout file by file, verification and rollback, so it can be executed
without the chat history.

---

## 1. Context

### 1.1 What exists today (`main` @ `3e85aab`)

- **Entry:** `flake.nix` builds `nixosConfigurations.blackgarden` from `./hosts/blackgarden` plus the Home Manager NixOS module with `users.jftx = import ./modules/home`, `useGlobalPkgs`, `useUserPackages`, `backupFileExtension = "backup"`, and `inputs` passed via both `specialArgs` and `extraSpecialArgs`.
- **30 `.nix` files:** `flake.nix`, `hardware-configuration.nix` (repo root, generated), `hosts/blackgarden/default.nix` (hostname, user + 4 groups, stateVersion), `modules/system/` (13, aggregated by its `default.nix`), `modules/home/` (14, aggregated by its `default.nix`). Hyprland Lua (10 files) under `modules/home/desktop/hypr/`.
- **Scattered features:** Proton = `system/packages.nix` + `hosts/…` (group) + `home/programs/proton-vpn.nix` + `home/desktop/mime.nix`. caelestia = `home/desktop/caelestia.nix` + `system/hyprland.nix` (PPD, i2c) + `hosts/…` (i2c group) + `system/packages.nix` (cava, wl-clipboard) + `home/programs/bash.nix` (colour replay) + `home/packages.nix` (libnotify). Gaming = `system/gaming.nix` + `system/packages.nix` + `hosts/…`. Brave = `system/flatpak.nix` + `home/desktop/mime.nix`.
- **Grab bags:** `modules/system/packages.nix` (40 entries), `modules/home/packages.nix` (7), and `modules/home/desktop/mime.nix` (every link handler).
- **Running system:** generation 122, nixpkgs `c555305` (2026-12-01), activated by `system.autoUpgrade` on 2026-12-07 21:08. The local `flake.lock` pins nixpkgs `e713fda` (2026-11-28), so a plain local `rb` today rolls nixpkgs back three days.

### 1.2 Survey findings (2026-12-07, read-only)

| # | Finding | Evidence |
|---|---------|----------|
| F1 | **codex override (#48) forces a local Rust compile** on every codex bump, and is no longer needed | Running codex `/nix/store/zdgpmwal…-codex-0.172.0` is not on cache.nixos.org; plain `pkgs.codex` (`n4sbiqjc…-codex-0.172.0`) is. The locked nixpkgs' `pkgs/by-name/co/codex/package.nix` lists `aws-lc` and `oniguruma` itself (upstream fix landed). |
| F2 | **gtk2 problems handler (#46 PR, issue #45) no longer needed** | Locked `pkgs/by-name/lu/lutris/package.nix` has no `gtk2`; evaluating the toplevel prints no gtk2 warning (only two `stdenv.isLinux`/`isDarwin` deprecation warnings from some input). |
| F3 | **`modules/home/programs/gh.nix` was never imported**, and its values disagree with reality | `git log -S` finds no import ever. It sets `git_protocol = "ssh"`, `editor = "vscode"`, `gitCredentialHelper.enable`. Reality: `~/.config/gh/config.yml` has `git_protocol: https`, no editor; `origin` is https; `credential.helper = !gh auth git-credential` is set only in this repo's `.git/config` (imperative). |
| F4 | `hyprpolkitagent` installed, never started | System package; nothing enables its unit (#33, open, low). |
| F5 | ~~`networkmanagerapplet` installed, never started~~ **Corrected in review:** it runs at every login | The package ships `/etc/xdg/autostart/nm-applet.desktop`; systemd's xdg-autostart generator runs it as `app-nm\x2dapplet@autostart.service` (NetworkManager secret agent + notifications). The survey only looked for explicit launches. Kept (D13). |
| F6 | `kitty` installed twice | `modules/system/packages.nix` and HM `programs.kitty.enable`. |
| F7 | caelestia notes are stale, and **the 24-hour clock setting is ignored** | nixpkgs ships caelestia-shell **2.5.0** / caelestia-cli 1.1.3. 2.5.0 replaced `services.useTwelveHourClock` (bool) with `services.clockFormat` (`"Auto"` / `"TwelveHour"` / `"TwentyFourHour"`; `plugin/src/Caelestia/Config/serviceconfig.hpp`, `enums.hpp`); the old key is no longer read, so `Auto` + en_US gives a 12-hour clock again (#26 regressed). 2.5.0's default `launcher.actions` (`launcherconfig.hpp`) equal ours except Calculator's description ("Do simple maths equations (powered by Qalc)") and our deliberate Sleep → `suspend`. Its default `general.apps.audio` is already `pwvucontrol`. Comments and CLAUDE.md say 2.3.0; the "Failed to save config" toast note is obsolete (fixed in 2.4.0). Every other key we set still exists in 2.5.0. |
| F8 | **#32 still broken**: router DNS is in use | NetworkManager at boot 2026-12-07 21:05: `unknown key 'ipv4.ignore-auto-dns' in section [connection]` (same for ipv6). CLAUDE.md's "router's DNS is deliberately ignored" is false. |
| F9 | `hardening.nix` comment "single NIC, no VPN routing" is stale | Proton VPN routes through a tunnel since #34/#37. Comment only. |
| F10 | `system.autoUpgrade.flake` hard-codes `#blackgarden` | Correct today; wrong for any second host that imports the same module. |

### 1.3 Nix facts the design relies on

- `home-manager.users.<name>` is an attribute set of Home Manager modules. Every NixOS module that defines `home-manager.users.jftx` contributes one more module to jftx's Home Manager configuration; they merge exactly like `imports`.
- Inside `home-manager.users.jftx = { … };` (attribute-set form) the names `pkgs`, `lib`, `config` and `inputs` resolve lexically to the **NixOS** module's arguments. With `useGlobalPkgs` the two `pkgs` are the same. When Home Manager's own `config` is needed (e.g. `config.home.homeDirectory`), use the function form `home-manager.users.jftx = {config, ...}: { … };`.
- Home Manager modules shipped by flakes (spicetify-nix, caelestia-shell) go into `home-manager.users.jftx.imports = [ … ];`.
- List options (`environment.systemPackages`, `users.users.jftx.extraGroups`, `home.packages`, `xdg.autostart.entries`) concatenate across files. `lines` options (`programs.bash.initExtra`) concatenate in module order. Attribute-set options (`shellAliases`, `xdg.mimeApps.defaultApplications`) merge per key and only conflict when two files give one key different values.
- `imports` cannot depend on `config` (no `lib.mkIf` around imports).

## 2. Decisions

| # | Decision | Alternatives considered | Why |
|---|----------|------------------------|-----|
| D1 | **Feature-based plain NixOS modules**, HM config inline via `home-manager.users.jftx` | (A) dendritic pattern: flake-parts + import-tree, every file a flake-parts module exporting `flake.modules.nixos.*` / `flake.modules.homeManager.*`; (C) keep the layer split | jftx picked this after comparing. Dendritic adds two inputs and a wrapping layer between him and the NixOS manual/examples while he is learning, and its main payoff (sharing features across hosts) doesn't exist with one host. (C) keeps features scattered. This layout is also the natural stepping stone if dendritic is revisited when the homelab exists: files are already one feature each. |
| D2 | **Grouping:** `hosts/<name>/` = this hardware; `modules/core/` = every machine incl. a future server; `modules/desktop/` = machines with a screen; `modules/apps/` = picked per machine | flat `modules/<feature>.nix`; split by system/user inside features | Approved by jftx in the visual walkthrough. A server imports `core/` only. |
| D3 | **Placement calls** (approved with the layout): caelestia absorbs its helpers (PPD, i2c + group, cava, wl-clipboard, libnotify, bash colour replay); hardware (amdgpu, 32-bit graphics, bluetooth) and boot go to `hosts/blackgarden/`; each app that owns a link handler gets its own small file (obsidian, vesktop) | helpers in a generic desktop file; boot in core | They exist only for caelestia. Boot (lanzaboote keys, Windows dual boot) and the GPU are this machine's, not every machine's. |
| D4 | **Phase 1 is a pure move.** No package switches sides (system ↔ user), no value changes, no new features | fold the CLAUDE.md "user tools → home" preference into the move | Keeps the move mechanically verifiable (§3.4). Behaviour changes go to Phase 0 or follow-ups. |
| D5 | **Three PRs under one epic:** Phase 0 cleanup → Phase 1 move; #32 is its own PR with its own short design | one big PR; cleanup inside the move | Phase 0 removes packages; mixed into the move, an intended removal and a mistake look identical in the closure diff. #32 touches DNS through the VPN tunnel and needs its own investigation (§4). |
| D6 | **Imports stay explicit.** `core/default.nix` and `desktop/default.nix` import their whole folder; each app is imported by name in the host file | auto-import via `builtins.readDir` | The host file becomes a readable inventory of the machine; nothing is live without being listed. The gh.nix risk is covered by a check in §3.4. |
| D7 | `hardware-configuration.nix` moves to `hosts/blackgarden/` with `git mv`, contents untouched (still "do not edit") | keep at repo root | The host folder becomes self-contained. |
| D8 | `flake.nix` loses `users.jftx = import ./modules/home;` and `extraSpecialArgs` | keep `extraSpecialArgs` | After the move nothing on the HM side takes `inputs` as a module argument; HM blocks see the NixOS `inputs` lexically. |
| D9 | `system.autoUpgrade.flake = "github:fettabit/nixos-config#${config.networking.hostName}"` | keep the literal `#blackgarden` | Evaluates to the identical string today (no closure change) and is correct for a second host importing `core/`. |
| D10 | Username stays hard-coded `jftx`; no custom option | a `my.user` option | One user; a homelab would reuse it. Revisit with the second host. |
| D11 | `rb`/`trb` aliases move unchanged into `core/shell.nix` (including `#blackgarden` and the `hyprctl`/caelestia chain) | split per host now | Changing alias text changes `.bashrc`, which breaks the pure-move check. Split when the homelab arrives (§4). |
| D12 | Lua moves to `modules/desktop/hyprland/hypr/`; only comments that name old paths change | leave Lua where it is | It belongs with the module that links it. |
| D13 | Phase 0 removes `hyprpolkitagent` (F4) and the system `kitty` package (F6), keeping `kitty.terminfo` in the system profile; **`networkmanagerapplet` stays** (F5 corrected in the branch review) | remove the applet too; start the polkit agent now (fix #33) | #33 stays open and comes back as `desktop/polkit.nix` when wanted. The applet is live (NM secret agent); removing it is jftx's call, not a cleanup. `kitty.terminfo` keeps `xterm-kitty` for root shells (`su -`, `run0`) started from kitty. |
| D14 | caelestia `launcher.actions` is re-based on the **2.5.0** upstream defaults, keeping the one deliberate deviation (Sleep → `suspend`) | keep the 2.3.0 copy | The original intent was "stock list verbatim except Sleep". |
| D15 | Historical docs (`docs/superpowers/*`, `docs/plans/*`) are not rewritten; CLAUDE.md is updated fully; auto-memory files that name old paths are updated | rewrite old specs | Specs are dated records. |
| D16 | **Delete `gh.nix`** (jftx, §5 Q1) | switch it on with values matching today's https setup | It was never imported, so deleting it changes nothing that runs. jftx doesn't need declarative gh config now. The `gh` package stays (`apps/dev.nix`); its login and this repo's credential helper keep working as configured by hand. |

## 3. Design

### 3.1 Phase 0 — cleanup PR (`chore/layout-cleanup`)

0. **First commit: `nix flake update`** on the branch (avoids a local `rb` rolling nixpkgs back, §1.1). Re-verify F1/F2 against the new lock. This commit is the **baseline** for the closure check below, so version bumps from the update don't hide the cleanup's own changes.
1. `modules/system/packages.nix`: `codex` back to plain `codex` (closes #48); remove `hyprpolkitagent` and `kitty`; add `kitty.terminfo` (D13).
2. `modules/system/nix.nix`: remove the `nixpkgs.config.problems.handlers."gtk+".broken` line and its comment.
3. `git rm modules/home/programs/gh.nix` (D16). No closure change: it was never imported.
4. `modules/home/desktop/caelestia.nix`: `services.useTwelveHourClock = false` → `services.clockFormat = "TwentyFourHour"` (restores #26); re-base `launcher.actions` on the 2.5.0 defaults (D14: only Calculator's description changes); replace "2.3.0" in comments, including the stale `audio` default note.
5. `modules/system/hardening.nix`: fix the stale comment (F9).
6. CLAUDE.md: drop the 2.3.0 toast note; fix the #32 sentence to say the setting is currently ineffective (link #32).
7. Add this spec and the implementation plan.

**Expected closure change** (`nix store diff-closures` baseline commit → branch head): `hyprpolkitagent` removed; codex same version, different store path; kitty stays (Home Manager). Anything else is unexpected. `nix build --dry-run` must list codex under "will be fetched", not "will be built". Against the *running* system a local `rb` also adds command-not-found + `programs.sqlite` (§4).

**Activation:** `rb` (no `login.nix` change). Then check: the bar, dashboard and lock-screen clocks are 24-hour; the terminal keybind and caelestia still open kitty (it now comes only from the per-user profile), `codex --version` works. Merge before the next Monday auto-upgrade (it builds `main`; an unmerged activation is reverted).

### 3.2 Phase 1 — target layout (`refactor/feature-layout`, branched from `main` after Phase 0 merges)

```
flake.nix                                  minus users.jftx import + extraSpecialArgs (D8)
hosts/blackgarden/
  default.nix                              imports (the inventory), hostName, stateVersion
  hardware-configuration.nix               git mv from repo root (D7)
  hardware.nix                             hardware.graphics (+32-bit), amdgpu, bluetooth
  boot.nix                                 = modules/system/boot.nix (lanzaboote, /boot masks, boot-windows)
modules/core/
  default.nix                              imports the 5 files below
  nix.nix                                  = system/nix.nix, autoUpgrade flake via hostName (D9)
  network.nix                              = system/network.nix minus bluetooth (NM, time zone, resolved DoT)
  hardening.nix                            = system/hardening.nix
  user.nix                                 users.users.jftx {isNormalUser, extraGroups=["wheel"], packages=[]};
                                           HM: home.username, homeDirectory, stateVersion "26.05", systemd.user.sessionVariables.TZDIR
  shell.nix                                systemPackages vim wget curl unzip btop tree;
                                           HM: programs.bash (aliases, SSH_AUTH_SOCK, TZDIR), programs.git, services.ssh-agent
modules/desktop/
  default.nix                              imports the files below; systemPackages nautilus celluloid networkmanagerapplet;
                                           HM: home.sessionVariables.NIXOS_OZONE_WL, xdg.mimeApps.enable
  hyprland/default.nix                     programs.hyprland {enable, xwayland, withUWSM};
                                           HM: xdg.configFile."hypr" = {source = ./hypr; recursive = true;}
  hyprland/hypr/                           git mv of the Lua tree (D12)
  login.nix                                = system/login.nix
  caelestia.nix                            power-profiles-daemon, hardware.i2c, extraGroups ["i2c"], systemPackages cava wl-clipboard;
                                           HM (function form, needs config.home.homeDirectory): imports caelestia HM module,
                                           programs.caelestia, CAELESTIA_WALLPAPERS_DIR, home.packages pwvucontrol cliphist ddcutil libnotify,
                                           cliphist-wipe unit, swappy config, programs.bash.initExtra colour replay
  theme.nix                                programs.dconf.enable; HM: gtk, qt, pointerCursor, papirus, darkly
  kitty.nix                                systemPackages kitty.terminfo; HM: programs.kitty
  audio.nix                                = system/audio.nix
  fonts.nix                                = system/fonts.nix (../../fonts/anthropic stays valid: same depth)
modules/apps/
  proton.nix                               systemPackages proton-vpn proton-vpn-cli proton-pass proton-pass-cli protonmail-desktop proton-cli;
                                           extraGroups ["networkmanager"]; HM: xdg.autostart (VPN app), mime proton-inbox
  brave.nix                                = system/flatpak.nix; HM: mime http, https, text/html, application/xhtml+xml
  gaming.nix                               = system/gaming.nix; extraGroups ["gamemode"]; systemPackages lutris wine-wayland
                                           winetricks wineWow64Packages.staging vulkan-tools vulkan-loader mangohud gamescope
  dev.nix                                  systemPackages gh claude-code codex python3 stylua alejandra;
                                           HM: home.packages vscode neovim uv nodejs; mime text/plain → code.desktop,
                                           claude-cli handler
  spotify.nix                              HM: imports spicetify-nix HM module; programs.spicetify
  obs.nix                                  HM: programs.obs-studio
  obsidian.nix                             HM: home.packages obsidian; mime obsidian handler
  vesktop.nix                              HM: home.packages vesktop; mime discord handler
  fun.nix                                  systemPackages cmatrix pipes-rs tty-clock figlet asciiquarium fastfetch
```

Deleted after the move: `modules/system/`, `modules/home/` (including both `default.nix` aggregators, both `packages.nix`, `mime.nix`). Use `git mv` wherever a file moves whole, so `git log --follow` keeps its history. Comments travel with the lines they explain.

**Host file:**

```nix
{...}: {
  imports = [
    ./hardware-configuration.nix
    ./hardware.nix
    ./boot.nix
    ../../modules/core
    ../../modules/desktop
    ../../modules/apps/proton.nix
    ../../modules/apps/brave.nix
    ../../modules/apps/gaming.nix
    ../../modules/apps/dev.nix
    ../../modules/apps/spotify.nix
    ../../modules/apps/obs.nix
    ../../modules/apps/obsidian.nix
    ../../modules/apps/vesktop.nix
    ../../modules/apps/fun.nix
  ];
  networking.hostName = "blackgarden";
  system.stateVersion = "26.05";
}
```

**Shape of a feature file** (`modules/apps/proton.nix`):

```nix
{pkgs, ...}: {
  # Proton VPN, Pass and Mail (secrets: gnome-keyring, desktop/login.nix)
  environment.systemPackages = with pkgs; [
    proton-vpn proton-vpn-cli proton-pass proton-pass-cli protonmail-desktop proton-cli
  ];
  # Kill switch commits NM connections unattended (#34)
  users.users.jftx.extraGroups = ["networkmanager"];

  home-manager.users.jftx = {
    # Start the VPN app at login (#36)
    xdg.autostart.enable = true;
    xdg.autostart.entries = ["${pkgs.proton-vpn}/share/applications/proton.vpn.app.gtk.desktop"];
    xdg.mimeApps.defaultApplications."x-scheme-handler/proton-inbox" = "proton-mail.desktop";
  };
}
```

### 3.3 Path-dependent edits in Phase 1

- `hyprcfg` alias → `cd ~/nixos/modules/desktop/hyprland/hypr && code .` (alias text change; the one intended `.bashrc` diff besides ordering).
- Every comment that names an old path (Nix and Lua: e.g. `autostart.lua`, `env.lua`, `hosts/…`, `caelestia.nix`, `mime.nix` references).
- CLAUDE.md: rewrite **Layout & Entry Point** and **Where to make a change** for the new tree; update every path in **Architecture Notes** and **Key Commands**; note the explicit-imports rule (new file → add it to its folder's `default.nix` or the host file).
- Auto-memory files under `~/.claude/projects/-home-jftx-nixos/memory/` that name moved paths.

### 3.4 Verification (Phase 1)

Baseline = `main` after Phase 0 merged; candidate = the branch.

1. `git add -A` (new files must be tracked for flake eval), `nix flake check`, `trb`.
2. Build both toplevels to out-links (`nix build .#nixosConfigurations.blackgarden.config.system.build.toplevel -o <dir>` in a `main` worktree and on the branch).
3. `nix store diff-closures <old> <new>` prints **nothing**.
4. `nix-diff` (`nix run nixpkgs#nix-diff -- <old.drv> <new.drv>`) shows only ordering differences (system-path, home-manager-path, `.bashrc` snippet order, group order) plus the `hyprcfg` alias. Any value difference is a bug.
5. Same comparison for `.#nixosConfigurations.blackgarden.config.home-manager.users.jftx.home-files`.
6. Orphan check: every `.nix` file under `hosts/` and `modules/` is named in some `imports` list (a `find` + `grep` loop; this is the gh.nix guard).
7. If step 4 shows any change under `greetd.service` or PAM, activate with the boot variant (CLAUDE.md rule for `login.nix`); otherwise `rb`.
8. After `rb`: caelestia up, Proton VPN autostarts at next login, `xdg-mime query default x-scheme-handler/https` = `com.brave.Browser.desktop`, `hyprctl reload` clean.

**Rollback:** nothing stateful changes. `sudo nixos-rebuild switch --rollback`, or revert the merge.

### 3.5 Left to the builder

Commit granularity inside each PR; comment wording; the exact orphan-check script; CLAUDE.md prose (structure is fixed by §3.3); the order of entries inside lists (ordering is not behaviour, §3.4).

## 4. Out of scope / follow-ups

- **#32 router DNS** — own PR in the epic with a short design first. Constraint: the fix must not override Proton's tunnel DNS (`10.2.0.1`, routing domain `~.`). Candidates: declare the wired profile via `networking.networkmanager.ensureProfiles` with `ipv4/ipv6.ignore-auto-dns`, vs NetworkManager global DNS.
- #33 polkit agent (would be `desktop/polkit.nix`); #31 greeter polish; #9 vscodium.
- When the homelab arrives: split `rb`/`trb` per host, decide on a user option, revisit dendritic.
- Moving user-facing packages from system to home (CLAUDE.md preference), deliberately and outside the pure move.
- Is the `pnpm` `allowInsecurePredicate` (since `311cc09`) still needed? Find the source of the `stdenv.isLinux`/`isDarwin` deprecation warnings.\n- **command-not-found flips weekly.** The lock pins nixpkgs as the releases.nixos.org tarball (ships `programs.sqlite`, so command-not-found is on), while `system.autoUpgrade` overrides nixpkgs with `github:NixOS/nixpkgs/nixos-unstable` (no `programs.sqlite`, so it is off). Every local `rb` turns it on and every Monday run turns it off. Fix by pointing the override at the same channel tarball, or by setting `programs.command-not-found.enable` explicitly.

## 5. Questions resolved with jftx

**Q1 — gh.nix → delete (2026-12-07).** It was never active; as written it would have switched gh to ssh while the remote and `~/.config/gh/config.yml` use https. Considered: switch it on with matching values (https, gh as credential helper for every GitHub repo, read-only `config.yml`). jftx: delete for now, not needed. Declarative gh config can come back later in `apps/dev.nix`.
