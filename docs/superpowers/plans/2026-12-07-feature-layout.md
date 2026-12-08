# Feature-Based Module Layout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move `~/nixos` from the `modules/system` / `modules/home` layer split to `hosts/` + `modules/{core,desktop,apps}` feature modules, after a cleanup PR, without changing the built system.

**Architecture:** Two PRs. Phase 0 (`chore/layout-cleanup`, #50) refreshes the lock and removes stale workarounds and dead packages. Phase 1 (`refactor/feature-layout`, #51) moves every line into feature files that are plain NixOS modules carrying their Home Manager half under `home-manager.users.jftx`; the old aggregators keep working until the last move, so every task ends with an evaluating config whose closure equals the baseline. #32 (DNS) is a separate PR with its own design and is not in this plan.

**Tech Stack:** NixOS flake (nixos-unstable), Home Manager as a NixOS module, caelestia 2.5.0, `nix store diff-closures`, `nix-diff`, `alejandra`, `gh`.

**Spec:** `docs/superpowers/specs/2026-12-07-feature-layout-design.md` (file-by-file mapping in §3.2; decisions D1–D16). Epic #52.

## Global Constraints

- Claude never runs `rb`, `nixos-rebuild switch` or `nixos-rebuild boot`. `nix flake check`, `nix build` and `trb` are fine. jftx activates and pastes the output.
- `git add` new and moved files before any flake evaluation (untracked files are invisible to the flake).
- Phase 1 is a pure move (spec D4): after every Phase 1 task, `nix store diff-closures` against the phase baseline prints nothing. Value changes are bugs.
- Never edit `hardware-configuration.nix` contents; never edit `flake.lock` by hand.
- `git mv` whenever a file moves whole. Comments travel with the lines they explain.
- Run `alejandra -q <file>` on every `.nix` file you create or edit.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. PR bodies end with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- Merge a PR only after jftx confirms activation, and before the next Monday `nixos-upgrade.timer` run (it builds GitHub `main` and reverts unmerged activations).
- Any change under `greetd.service` or PAM means jftx activates with `nixos-rebuild boot --flake ~/nixos#blackgarden --sudo && reboot`, never `rb`.

## Verification kit (used by every task)

Shell state does not persist between tool calls: start every command block with these assignments.

```bash
V=/tmp/feature-layout; mkdir -p "$V"
F=nixosConfigurations.blackgarden
TOP=$F.config.system.build.toplevel
HF=$F.config.home-manager.users.jftx.home-files
# build a committed revision:  nix build "git+file://$HOME/nixos?rev=$(git rev-parse <ref>)#$TOP" -o "$V/<name>"
# build the working tree:      git add -A && nix build ".#$TOP" -o "$V/<name>"
```

**Pure-move check** (Phase 1, end of every task):

```bash
git add -A && nix flake check
nix build ".#$TOP" -o "$V/p1-head"
nix store diff-closures "$V/p1-base" "$V/p1-head"     # Expected: no output at all
nix run ".#$F.pkgs.nix-diff" -- "$(nix-store -q --deriver "$V/p1-base")" "$(nix-store -q --deriver "$V/p1-head")" > "$V/nix-diff.txt"
# Expected: only list-order differences. diff-closures hides same-version
# changes under 8 KiB, so a dropped setting shows up only here.
```

## Review Focus

1. A setting silently dropped because its new file isn't imported, or its lines landed outside `home-manager.users.jftx` → system must be identical. Pinned by Task 12 (`nix-diff`, home-files diff, orphan check).
2. caelestia's `wallpaperDir` evaluated against the NixOS `config` instead of Home Manager's → wrong wallpaper path. Pinned by Task 10's `CAELESTIA_WALLPAPERS_DIR` eval.
3. Relative paths broken by a move (`./hypr`, `../../fonts/anthropic`) → missing Lua or fonts. Pinned by Task 9's home-files and fonts checks.
4. A live switch grabbing VT1 because greetd's unit changed → Pinned by Task 12's greetd grep, which decides `rb` vs boot variant.
5. kitty only on the per-user profile after Phase 0 → terminal keybind must still work. Pinned by Task 5's post-activation check.

---

## Phase 0 — cleanup (`chore/layout-cleanup`, issue #50)

The branch already exists and carries the spec and this plan.

### Task 1: Refresh the lock and record the baseline

**Files:** Modify: `flake.lock` (via `nix flake update` only)

**Interfaces:** Produces `$V/p0-base` (toplevel at the flake-update commit) for Tasks 2–3.

- [ ] **Step 1:** `nix flake update` → Expected: "Updated input" lines for at least `nixpkgs`.
- [ ] **Step 2:** `nix flake check` → exit 0.
- [ ] **Step 3: Re-verify F1.** `nix path-info --store https://cache.nixos.org "$(nix eval --raw .#$F.pkgs.codex.outPath)"` → prints the path, exit 0. If it fails, stop and tell jftx: keep the override and drop codex from Task 2.
- [ ] **Step 4: Re-verify F2.** `grep -c gtk2 "$(nix eval --raw .#$F.pkgs.path)/pkgs/by-name/lu/lutris/package.nix"` → `0`.
- [ ] **Step 5: Re-verify F7.** `nix eval --raw .#$F.pkgs.caelestia-shell.version` → `2.5.0`. If newer, confirm `services.clockFormat` still exists in that release's `plugin/src/Caelestia/Config/serviceconfig.hpp` before Task 3.
- [ ] **Step 6:** Commit `chore: nix flake update`.
- [ ] **Step 7:** `nix build ".#$TOP" -o "$V/p0-base"` → succeeds (downloads, does not switch).

### Task 2: Remove workarounds and dead packages

**Files:**
- Modify: `modules/system/packages.nix` (codex override block + its TEMPORARY comment; `hyprpolkitagent`; `kitty` → `kitty.terminfo`). Review correction: `networkmanagerapplet` stays (spec F5/D13).
- Modify: `modules/system/nix.nix` (the `problems.handlers."gtk+".broken` line + its 4-line comment)
- Modify: `modules/system/hardening.nix` (rp_filter comment)
- Delete: `modules/home/programs/gh.nix`

**Interfaces:** Consumes `$V/p0-base`. Produces `$V/p0-head`.

- [ ] **Step 1:** In `packages.nix` replace the `(codex.overrideAttrs …)` block and its comment with `codex`; delete the `hyprpolkitagent` and `kitty` entries; add `kitty.terminfo` with a comment.
- [ ] **Step 2:** In `nix.nix` delete the gtk2 handler and its comment.
- [ ] **Step 3:** In `hardening.nix` rewrite "(strict reverse-path filtering; single NIC, no VPN routing)": Proton's kill-switch fwmark policy routing coexists with strict rp_filter.
- [ ] **Step 4:** `git rm modules/home/programs/gh.nix`.
- [ ] **Step 5:** `git add -A && nix flake check` → exit 0.
- [ ] **Step 6:** `nix build ".#$TOP" --dry-run 2>&1 | grep -i codex` → codex appears only under "will be fetched" (or not at all), never as a `.drv` to build.
- [ ] **Step 7:** `nix build ".#$TOP" -o "$V/p0-head" && nix store diff-closures "$V/p0-base" "$V/p0-head"` → only removals: `hyprpolkitagent` (after the review correction). No additions, no version changes. `kitty` must not appear (still installed by Home Manager).
- [ ] **Step 8:** Commit `chore: drop codex/gtk2 workarounds and unused packages (#48, #50)`.

### Task 3: caelestia 2.5.0 settings

**Files:** Modify: `modules/home/desktop/caelestia.nix`

- [ ] **Step 1:** Replace `services.useTwelveHourClock = false;` with `services.clockFormat = "TwentyFourHour";`; its comment says 2.5.0's enum (`Auto`/`TwelveHour`/`TwentyFourHour`) and that `Auto` + en_US gives 12-hour.
- [ ] **Step 2:** In `launcher.actions`, Calculator's description becomes `"Do simple maths equations (powered by Qalc)"`; the list's comment says "Stock 2.5.0 list verbatim except Sleep".
- [ ] **Step 3:** Update the remaining 2.3.0 comments: `package` ("nixpkgs 2.3.0") and `audio` ("2.3.0 default is pavucontrol" → also the 2.5.0 default, kept explicit). Do not remove the `audio` setting.
- [ ] **Step 4:** `git add -A && nix flake check` → exit 0.
- [ ] **Step 5:** `nix eval --json .#$F.config.home-manager.users.jftx.programs.caelestia.settings.services` → `{"clockFormat":"TwentyFourHour"}`.
- [ ] **Step 6:** `nix build ".#$HF" -o "$V/hf-p0" && grep -c useTwelveHourClock "$V/hf-p0/.config/caelestia/shell.json"` → `0`, and `grep -c TwentyFourHour` on the same file → `1`.
- [ ] **Step 7:** Commit `fix(caelestia): 24-hour clock via 2.5.0 clockFormat; refresh 2.5.0 notes (#50)`.

### Task 4: Phase 0 docs

**Files:** Modify: `CLAUDE.md`; outside the repo: `~/.claude/projects/-home-jftx-nixos/memory/{codex-aws-lc-workaround,gtk2-lutris-workaround,feature-layout-track}.md` and `MEMORY.md`

- [ ] **Step 1:** CLAUDE.md: delete the sentence about caelestia 2.3.0's "Failed to save config" toast; replace "the router's DNS is deliberately ignored" with: the `ignore-auto-dns` keys are rejected by NetworkManager, so the router's DNS still lands on the wired link until #32 is fixed.
- [ ] **Step 2:** `grep -nE "2\.3\.0|deliberately ignored|hyprpolkitagent|gh\.nix" CLAUDE.md` → no output.
- [ ] **Step 3:** Mark the codex and gtk2 memories resolved (removed in #50); update the track memory's status.
- [ ] **Step 4:** Commit `docs: CLAUDE.md after phase 0 cleanup (#50)`.

### Task 5: Ship Phase 0

- [ ] **Step 1:** `trb` → builds.
- [ ] **Step 2:** `git push -u origin chore/layout-cleanup`; `gh pr create` titled `Feature layout phase 0: cleanup before the move`; body: summary, `Closes #48`, `Closes #50`, `Part of #52`, the Task 2 Step 7 diff-closures output, the activation checklist below.
- [ ] **Step 3:** Ask jftx to run `rb` and paste the output, then check: bar, dashboard and lock-screen clocks show 24-hour time; `journalctl --user -u caelestia -b | grep 'Unknown option'` → no output; `systemctl --user is-active 'app-nm\\x2dapplet@autostart.service'` → `active`; `command -v kitty` → `/etc/profiles/per-user/jftx/bin/kitty` and the terminal keybind opens kitty; `codex --version` works; `systemctl --user is-active caelestia` → `active`.
- [ ] **Step 4:** On jftx's OK: `gh pr merge --squash --delete-branch`; `git switch main && git pull --ff-only`.

## Phase 1 — move (`refactor/feature-layout`, issue #51)

Transitional rules for Tasks 7–11: `flake.nix` keeps `users.jftx = import ./modules/home;` and `extraSpecialArgs` until Task 12, so old Home Manager modules and new `home-manager.users.jftx` blocks merge side by side. The host file keeps importing `../../modules/system` until Task 12. User groups that haven't reached their feature yet stay in the host file as `users.users.jftx.extraGroups`.

### Task 6: Branch and baseline

**Interfaces:** Produces `$BASE` (commit), `$V/p1-base`, `$V/hf-base`.

- [ ] **Step 1:** `git switch main && git pull --ff-only && git switch -c refactor/feature-layout && BASE=$(git rev-parse HEAD)`.
- [ ] **Step 2:** `nix build "git+file://$HOME/nixos?rev=$BASE#$TOP" -o "$V/p1-base"` and `nix build "git+file://$HOME/nixos?rev=$BASE#$HF" -o "$V/hf-base"` → both succeed. Note `$BASE` for the PR body.

### Task 7: `hosts/blackgarden/` owns this machine's hardware and boot

**Files:**
- Move: `hardware-configuration.nix` → `hosts/blackgarden/hardware-configuration.nix`; `modules/system/boot.nix` → `hosts/blackgarden/boot.nix`
- Create: `hosts/blackgarden/hardware.nix` (body of `modules/system/graphics.nix` + the `hardware.bluetooth` block from `modules/system/network.nix`)
- Delete: `modules/system/graphics.nix`
- Modify: `modules/system/default.nix` (drop `boot.nix`, `graphics.nix`), `modules/system/network.nix` (drop bluetooth), `hosts/blackgarden/default.nix` (imports `./hardware-configuration.nix ./hardware.nix ./boot.nix` instead of `../../hardware-configuration.nix`)

- [ ] **Step 1:** Make the moves and edits above.
- [ ] **Step 2:** Pure-move check → no output.
- [ ] **Step 3:** Commit `refactor: hosts/blackgarden holds hardware and boot (#51)`.

### Task 8: `modules/core/`

**Files:**
- Move: `modules/system/{nix,network,hardening}.nix` → `modules/core/`
- Create: `modules/core/default.nix` (imports the five core files), `modules/core/user.nix`, `modules/core/shell.nix`
- Delete: `modules/home/programs/{bash,git}.nix`, `modules/home/services/ssh-agent.nix`
- Modify: `modules/core/nix.nix`, `modules/system/default.nix`, `modules/system/packages.nix`, `modules/home/default.nix`, `hosts/blackgarden/default.nix`

**Interfaces:** Produces `modules/core` (imported by the host file; a future homelab imports only this).

- [ ] **Step 1:** `user.nix`: `users.users.jftx = {isNormalUser = true; extraGroups = ["wheel"]; packages = [];}` plus `home-manager.users.jftx` with `home.username`, `home.homeDirectory`, `home.stateVersion = "26.05"`, `systemd.user.sessionVariables.TZDIR` (and its comment) taken from `modules/home/default.nix`. The host file keeps `users.users.jftx.extraGroups = ["gamemode" "i2c" "networkmanager"];` for now.
- [ ] **Step 2:** `shell.nix`: `environment.systemPackages` vim wget curl unzip btop tree (removed from `system/packages.nix`); `home-manager.users.jftx` gets the whole `programs.bash` (including the caelestia replay snippet for now), `programs.git`, `services.ssh-agent.enable`.
- [ ] **Step 3:** `nix.nix`: `system.autoUpgrade.flake = "github:fettabit/nixos-config#${config.networking.hostName}";` (spec D9; add `config` to the module args).
- [ ] **Step 4:** Remove the moved imports from `modules/system/default.nix` and `modules/home/default.nix`; add `../../modules/core` to the host file.
- [ ] **Step 5:** `nix eval --raw .#$F.config.system.autoUpgrade.flake` → `github:fettabit/nixos-config#blackgarden`.
- [ ] **Step 6:** Pure-move check → no output.
- [ ] **Step 7:** Commit `refactor: modules/core for every machine (#51)`.

### Task 9: `modules/desktop/` (everything except caelestia)

**Files:**
- Move: `modules/home/desktop/hypr/` → `modules/desktop/hyprland/hypr/`; `modules/system/{login,audio,fonts}.nix` → `modules/desktop/`; `modules/home/desktop/theme.nix` → `modules/desktop/theme.nix`; `modules/home/programs/kitty.nix` → `modules/desktop/kitty.nix`
- Create: `modules/desktop/default.nix`, `modules/desktop/hyprland/default.nix`
- Delete: `modules/home/desktop/hyprland.nix`
- Modify: `modules/system/hyprland.nix` (programs.hyprland and dconf leave; PPD and i2c stay until Task 10), `modules/system/default.nix`, `modules/system/packages.nix`, `modules/home/default.nix`, host file

- [ ] **Step 1:** `desktop/default.nix`: imports `./hyprland ./login.nix ./theme.nix ./kitty.nix ./audio.nix ./fonts.nix`; `environment.systemPackages` nautilus celluloid networkmanagerapplet; `home-manager.users.jftx = {home.sessionVariables.NIXOS_OZONE_WL = "1"; xdg.mimeApps.enable = true;}`.
- [ ] **Step 2:** `hyprland/default.nix`: `programs.hyprland` block from `system/hyprland.nix`; `home-manager.users.jftx.xdg.configFile."hypr" = {source = ./hypr; recursive = true;}` with the comment from `home/desktop/hyprland.nix`.
- [ ] **Step 3:** `theme.nix` and `kitty.nix` become NixOS modules: their Home Manager body moves under `home-manager.users.jftx`; `theme.nix` also gets `programs.dconf.enable = true;` with its comment from `system/hyprland.nix`; `kitty.nix` also gets `environment.systemPackages = [pkgs.kitty.terminfo];` with its comment from `system/packages.nix`.
- [ ] **Step 4:** Remove the moved imports from both old aggregators; add `../../modules/desktop` to the host file.
- [ ] **Step 5:** Pure-move check → no output.
- [ ] **Step 6:** `nix build ".#$HF" -o "$V/hf-head" && ls "$V/hf-head/.config/hypr/modules" | wc -l` → `9`, and `test -e "$V/hf-head/.config/hypr/hyprland.lua"` → exit 0.
- [ ] **Step 7:** `nix eval --json .#$F.config.fonts.packages --apply 'map (p: p.name)'` → contains `"anthropic-fonts"`.
- [ ] **Step 8:** Commit `refactor: modules/desktop (#51)`.

### Task 10: `modules/desktop/caelestia.nix`

**Files:**
- Move: `modules/home/desktop/caelestia.nix` → `modules/desktop/caelestia.nix`
- Delete: `modules/system/hyprland.nix`
- Modify: `modules/desktop/default.nix` (import `./caelestia.nix`), `modules/core/shell.nix` (replay snippet leaves), `modules/system/packages.nix` (cava, wl-clipboard leave), `modules/home/packages.nix` (libnotify leaves), `modules/home/default.nix`, `modules/system/default.nix`, host file (`"i2c"` leaves the temporary group list)

- [ ] **Step 1:** Outer NixOS module `{pkgs, inputs, ...}:` keeps the `caelestia-theme-hook` let-binding. NixOS side: `services.power-profiles-daemon.enable`, `hardware.i2c.enable` (comments from `system/hyprland.nix`), `users.users.jftx.extraGroups = ["i2c"]`, `environment.systemPackages` cava wl-clipboard.
- [ ] **Step 2:** `home-manager.users.jftx = {config, ...}: let wallpaperDir = "${config.home.homeDirectory}/wallpapers"; in { … }` (function form, spec §1.3). It holds `imports = [inputs.caelestia-shell.homeManagerModules.default];`, `programs.caelestia`, `home.sessionVariables.CAELESTIA_WALLPAPERS_DIR`, `home.packages` pwvucontrol cliphist ddcutil libnotify, `systemd.user.services.cliphist-wipe`, the swappy config, and `programs.bash.initExtra` with the colour-replay snippet and its comment (moved out of `core/shell.nix`).
- [ ] **Step 3:** Remove the moved imports and entries from the old files listed above.
- [ ] **Step 4:** Pure-move check → no output.
- [ ] **Step 5:** `nix eval --raw .#$F.config.home-manager.users.jftx.home.sessionVariables.CAELESTIA_WALLPAPERS_DIR` → `/home/jftx/wallpapers`.
- [ ] **Step 6:** Commit `refactor: caelestia owns its helpers (#51)`.

### Task 11: `modules/apps/`

**Files:**
- Move: `modules/system/flatpak.nix` → `modules/apps/brave.nix`; `modules/system/gaming.nix` → `modules/apps/gaming.nix`; `modules/home/programs/spicetify.nix` → `modules/apps/spotify.nix`; `modules/home/programs/obs-studio.nix` → `modules/apps/obs.nix`; `modules/home/programs/proton-vpn.nix` → `modules/apps/proton.nix`
- Create: `modules/apps/{dev,obsidian,vesktop,fun}.nix`
- Delete: `modules/system/packages.nix`, `modules/home/packages.nix`, `modules/home/desktop/mime.nix`
- Modify: old aggregators; host file (imports the nine apps in the order of spec §3.2; the temporary group list is gone)

Contents per file are fixed by spec §3.2. Link handlers leave `mime.nix` for their app: http/https/text/html/application/xhtml+xml (with the `browser` let and its comment) → `brave.nix`; `proton-inbox` → `proton.nix`; `obsidian` (with its comment) → `obsidian.nix`; `discord` → `vesktop.nix`; `text/plain` and `claude-cli` → `dev.nix`. Moved Home Manager modules (spotify, obs, proton) become NixOS modules with their body under `home-manager.users.jftx`; spicetify's flake module goes in `home-manager.users.jftx.imports`. `proton.nix` also gets the six Proton packages and `extraGroups = ["networkmanager"]`; `gaming.nix` gets `extraGroups = ["gamemode"]` and the eight gaming packages.

- [ ] **Step 1:** Make the moves and edits above.
- [ ] **Step 2:** Pure-move check → no output.
- [ ] **Step 3:** `nix eval --json .#$F.config.users.users.jftx.extraGroups` → exactly `wheel`, `gamemode`, `i2c`, `networkmanager` in any order.
- [ ] **Step 4:** Commit `refactor: modules/apps, one file per app (#51)`.

### Task 12: Remove the layer scaffolding and prove equality

**Files:** Modify: `flake.nix` (drop `users.jftx = import ./modules/home;` and `extraSpecialArgs`), host file (drop `../../modules/system`). Delete: `modules/system/default.nix`, `modules/home/default.nix` (both now import nothing).

- [ ] **Step 1:** Make the edits; `test ! -e modules/system && test ! -e modules/home` → exit 0.
- [ ] **Step 2:** Pure-move check → no output.
- [ ] **Step 3:** `nix run .#$F.pkgs.nix-diff -- "$(nix-store -q --deriver "$V/p1-base")" "$(nix-store -q --deriver "$V/p1-head")"` → differences only in list order (system-path / home-manager-path inputs, `.bashrc` snippet order). Any value difference: fix before continuing.
- [ ] **Step 4:** `nix build ".#$HF" -o "$V/hf-head" && diff -r "$V/hf-base" "$V/hf-head"` → only reordered lines in `.bashrc`.
- [ ] **Step 5: Orphan check** → no output:

```bash
for f in $(git ls-files 'hosts/*.nix' 'modules/*.nix'); do
  [ "$f" = hosts/blackgarden/default.nix ] && continue
  n=$(basename "$f"); [ "$n" = default.nix ] && n=$(basename "$(dirname "$f")")
  grep -qF -- "$n" $(git ls-files 'hosts/*default.nix' 'modules/*default.nix') || echo "ORPHAN: $f"
done
```

- [ ] **Step 6:** The Step 3 output must contain no `greetd` or `pam` difference. If it does, the activation in Task 14 uses the boot variant.
- [ ] **Step 7:** Commit `refactor: drop modules/system and modules/home (#51)`.

### Task 13: Paths, CLAUDE.md, memory

**Files:** Modify: `modules/core/shell.nix` (`hyprcfg` alias → `cd ~/nixos/modules/desktop/hyprland/hypr && code .`), any `.nix`/`.lua` comment naming an old path, `CLAUDE.md`; memory files that name old paths.

- [ ] **Step 1:** `grep -rnE "modules/(system|home)|programs/|desktop/(mime|hyprland)\.nix|\.\./\.\./hardware" --include=*.nix --include=*.lua hosts modules flake.nix` → fix every hit, then the same grep → no output.
- [ ] **Step 2:** CLAUDE.md: rewrite **Layout & Entry Point** (new tree; the host file is the inventory; a feature file's Home Manager half lives under `home-manager.users.jftx`, function form when it needs Home Manager's own `config`) and **Where to make a change** (machine basics → `core/`; anything needing a screen → `desktop/`; an app → its own file in `apps/` plus a host import; hardware/boot → `hosts/<name>/`; link handlers live with their app; a new file must be imported or it does nothing). Update every path in **Architecture Notes** and the `hyprcfg` line in **Key Commands**. Then `grep -nE "modules/(system|home)" CLAUDE.md` → no output.
- [ ] **Step 3:** `grep -rlE "modules/(system|home)" ~/.claude/projects/-home-jftx-nixos/memory/` → update each hit to the new path (history lines may keep old paths if marked as history).
- [ ] **Step 4:** Pure-move check → no output (the alias change is below `diff-closures`' size threshold).
- [ ] **Step 5:** Commit `docs: CLAUDE.md for the feature layout (#51)`.

### Task 14: Ship Phase 1

- [ ] **Step 1:** `trb` → builds.
- [ ] **Step 2:** `git push -u origin refactor/feature-layout`; `gh pr create` titled `Feature layout phase 1: move to hosts/core/desktop/apps`; body: `Closes #51`, `Part of #52`, `$BASE`, the empty diff-closures result, a summary of the nix-diff (ordering only), the home-files diff, the orphan check result, and which activation command to use (Task 12 Step 6).
- [ ] **Step 3:** Ask jftx to activate (`rb`, or the boot variant if greetd/PAM changed) and paste the output, then check: `systemctl --user is-active caelestia` → `active`; `xdg-mime query default x-scheme-handler/https` → `com.brave.Browser.desktop`; `hyprctl reload` → `ok`; `id -nG` includes `wheel gamemode i2c networkmanager`; after the next login, Proton VPN starts by itself.
- [ ] **Step 4:** On jftx's OK: `gh pr merge --squash --delete-branch`; `git switch main && git pull --ff-only`; `rm -f /tmp/feature-layout/*` (drops the GC roots); update the track memory. #52 stays open for #32.
