# .computer — Agent Instructions

This is a dotfiles/configuration repository managed with [GNU Stow](https://www.gnu.org/software/stow/). Nearly everything lives in one stow package, `home/.config/`, stowed with `--target=~/.config` (**not** `$HOME`) — so its own contents map onto `~/.config/` one-to-one, with no per-tool wrapper folder and no name repeated twice in the path. The one other package is `home/zen-profile/`, for a location that can't be redirected (see [Zen profile](#zen-profile-homezen-profile)).

**Why `--target` is `~/.config`, not `$HOME`:** stow never uses the package name when computing target paths, only `--target` plus the package's own internal relative paths. So `home/.config/tmux/tmux.conf`, stowed with `--target=~/.config`, lands at `~/.config/tmux/tmux.conf` — correct, and "tmux" appears once. Stowing the same tree with `--target=$HOME` instead would need an extra `.config/tmux/` wrapper *inside* the package just to reach the same place (`home/.config/tmux/.config/tmux/tmux.conf` → `~/.config/tmux/tmux.conf`) — that redundant doubled nesting is exactly what this structure avoids. See `dotfiles_stow()` in `scripts/dotfiles.sh` for the working implementation.

**Default to `~/.config/<tool>/` over a home-root dotfile whenever the tool actually supports it** (git via `include.path`, zsh via `ZDOTDIR` — see below). A tool that hardcodes its own location and can't be redirected (e.g. Factory's `~/.factory/`) needs its own sibling package next to `home/.config/`, targeting that real directory the same way. `home/zen-profile/` is the one such package today.

## Repo Structure

```
.computer/
├── bin/computer                  # CLI: init, install, stow, linux-stow, upgrade, pull, os, mutagen, help
├── scripts/
│   ├── init.sh                   # Xcode CLI tools, Rosetta, Homebrew
│   ├── install.sh                # submodules + brew bundle + stow + package extras + OS settings
│   ├── pull.sh                   # git pull, then install.sh (which updates submodules)
│   ├── homebrew.sh               # select the platform's Homebrew before shell config is loaded
│   ├── dotfiles.sh               # shared helpers: stow, Zen profile stow, submodule update, skill linking, Discord launch watcher (sourced, never run)
│   ├── stow.sh                   # stow dotfiles only (no package install)
│   ├── linux-stow.sh             # Linux-focused stow (skips oh-my-zsh bootstrap)
│   ├── os.sh                     # macOS defaults + login items (idempotent)
│   ├── upgrade.sh                # brew update / upgrade / cleanup
│   ├── mutagen-sync.sh           # set up / ensure workbench <-> ~/projects file sync
│   └── ignore-skillset-skills.sh # keep skillset symlinks out of git
├── packages                      # Brewfile
├── bun-packages                  # bun global packages (one per line)
├── gh-extensions                 # gh extensions (one per line)
├── curl-packages                 # curl | bash installers, "<url> [args...]" per line
├── chrome-extensions             # Chrome Web Store extension IDs (one per line) — see "Chrome extensions" below
└── home/
    ├── .config/                  # stowed with --target=~/.config — mirrors it directly
    │   ├── .stow-local-ignore    # stow's ignore list — see note below
    │   ├── aerospace/            # → ~/.config/aerospace/
    │   ├── agents/               # → ~/.config/agents/  (skills/ is a git submodule)
    │   ├── ghostty/              # → ~/.config/ghostty/
    │   ├── git/                  # → ~/.config/git/  (gitconfig-computer only — ~/.config/git/ is a real, pre-existing dir with other unrelated content)
    │   ├── nvim/                 # → ~/.config/nvim/
    │   ├── tmux/                 # → ~/.config/tmux/  (plugins/{tpm,tmux-floax} are git submodules)
    │   └── zsh/                  # → ~/.config/zsh/  (.zshrc lives here too, via ZDOTDIR — see below)
    └── zen-profile/              # stowed into Zen's default profile dir, looked up per machine — see below
        ├── user.js               # → <profile>/user.js
        └── chrome/userChrome.css # → <profile>/chrome/userChrome.css
```

**Stow's ignore list lives at `home/.config/.stow-local-ignore`.** Stow reads it from
`<stow-dir>/<package>/.stow-local-ignore` — the stow dir is `home/` and the package is
`.config`, so that path is the only one it consults. A copy at the repo root is inert; there
used to be one, and it was removed for that reason. Don't add one back.

opencode, gh-dash, tuicr, and Factory (`~/.factory/settings.json`) used to be managed here
too — removed by request. The apps/CLIs themselves are untouched (still installed, still
work); only this repo's management of their config was dropped. `packages` (Brewfile) still
has `tuicr` and `opencode` taps, and `gh-extensions` still lists `dlvhdr/gh-dash` — those
were intentionally left alone since removing *config management* is a different question
from removing *installation*; ask before touching those if it comes up.

Two things need something *outside* this repo to actually take effect, because the tool has to be told to look in `~/.config/` in the first place:

- **git** — `~/.gitconfig` (the user's real, unmanaged main gitconfig — never lives in this repo) has `[include] path = ~/.config/git/gitconfig-computer`, set via `git config --global include.path '~/.config/git/gitconfig-computer'` in `scripts/install.sh`. Without that include line, `home/.config/git/gitconfig-computer` is inert — git doesn't look for it on its own the way it does `~/.gitconfig`.
- **zsh** — `~/.zshenv` (unmanaged, lives outside this repo — see below) sets `export ZDOTDIR="$HOME/.config/zsh"`. zsh always reads `~/.zshenv` from the fixed default location first, *then* looks for `.zshrc`/`.zshenv`-siblings under `$ZDOTDIR`; that's the only way to make zsh read `.zshrc` from `~/.config/zsh/` instead of `~/`.

**Agent skills also get linked into other tools that don't use stow at all** — handled automatically by `dotfiles_link_skill_compat()` in `scripts/dotfiles.sh`, called at the end of every `dotfiles_stow()` (so every `computer stow`/`install`/`pull`, on any machine, keeps these current — nothing here needs a manual fix):

- **`~/.agents -> .config/agents`** — a few skills in the `kylemcd/skills` submodule itself (`worktree`, `fix-pr-comments`, `auto-build`) hardcode `~/.agents/skills/...` as an absolute path in their own scripts. That's a separate repo, so fixing it here would mean editing and pushing to `kylemcd/skills` too, out of scope for this repo. The symlink is what keeps those hardcoded paths working.
- **`~/.claude/skills/<name>`** and **`~/.codex/skills/<name>`** — one symlink *per skill*, never a whole-directory symlink. Both agents read user skills as direct children of their own skills dir (`<dir>/<name>/SKILL.md`), and both already hold real directories that aren't ours: Codex bundles its own under `~/.codex/skills/.system/`, and `~/.claude/skills/` collects skills installed by other tools (the plannotator set, the Cloudflare set). Shared helper: `dotfiles_link_skills_into()`.

  **Why not a single directory symlink — this bit already bit us once.** `~/.claude/skills` used to be `ln -sfn "${skills_dir}" "${HOME}/.claude/skills"`. Because `~/.claude/skills` already existed as a *real directory*, `ln` didn't replace it — it created the link *inside* it, as `~/.claude/skills/skills`, leaving every skill at `~/.claude/skills/skills/<name>/SKILL.md`: one level too deep, silently invisible to Claude Code, with no error anywhere. The whole submodule was unreadable by Claude Code while appearing correct in the logs. `dotfiles_link_skills_into()` now removes that stale nested link if it finds one.

  **Name collisions are skipped, never overwritten.** If `<dir>/<name>` already exists as a real directory, another installer owns it — the plannotator installer in `curl-packages` writes `plannotator*/` straight into `~/.claude/skills/`, which collides with the submodule's own copies of those skills. Linking onto it would nest one level down all over again, so the helper skips it and prints a `[warn]` naming the path. Currently 4 skills are skipped this way for Claude (`plannotator`, `plannotator-annotate`, `plannotator-last`, `plannotator-review`); the other 35 link fine, and all 39 link for Codex. To make the submodule copy win, delete the real directory in `~/.claude/skills/` and re-run `computer stow`.

  Sync is two-way for links we own: a link is added for every skill in the submodule, and any link we previously made is removed once it dangles (skill renamed or deleted). It only ever touches symlinks pointing back into `home/.config/agents/skills/` — `.system/` and every other real directory is left alone.

### Plannotator must not install its own skills

Plannotator's installer writes its own copies of the `plannotator-*` skills into every agent scope it knows about, and can shell out to `npx skills add` for its extras. Those skills are maintained in the skills submodule instead, so that's suppressed in two places:

- **`curl-packages`** passes `--skip-skills` on the installer line. That flag turns off both the skill writing and the `npx skills add` extras step.
- **`dotfiles_configure_plannotator()`** (`scripts/dotfiles.sh`, called from `install.sh` after the curl installers) sets `skipInstall.skills: true` in `~/.plannotator/config.json` and `extras=no` in `~/.plannotator/install-prefs`, so the same choice holds for a run this repo doesn't drive — a manual `curl | bash`, or a reinstall. Both files hold live app state and can't be stowed over, so they're edited in place, the same way `dotfiles_configure_zsh()` edits `~/.zshenv`. Needs `jq` (in `packages`); warns and moves on without it.

**Why it matters beyond duplication:** one of the scopes the installer writes is `~/.agents/skills`, which symlinks back into this repo — so an unsuppressed install drops untracked files directly into the working tree. `home/.config/agents/skills/plannotator/` arrived exactly that way.

**Which variant the submodule holds, and why.** Upstream ships two bodies for the same skill names, on purpose:

- `apps/skills/core/*` — plain prose. The model reads it and runs `plannotator …` through its own shell. Works in any agent.
- `apps/skills/claude/*` — same skills using Claude Code's dynamic-context injection (`` !`plannotator … $ARGUMENTS` ``) plus `allowed-tools` and `disable-model-invocation`, so `/plannotator-*` runs the binary with no permission prompt. That injection is a Claude-Code-only extension.

`home/.config/agents/skills/` tracks the **`core/`** variant, byte-identical to upstream (v0.27.11 at time of writing). That's required for the one-source-linked-everywhere model: the `claude/` body says "The output above will be one of:", which only makes sense *after* injection — in Codex or any other agent there is no output above, so that body is actively wrong outside Claude Code. A single shared skill therefore has to be `core/`.

The tradeoff is real and deliberate: Claude Code gives up the auto-run/`allowed-tools` form for `plannotator-annotate`, `-last`, and `-review`, and may prompt for permission when running the binary. To get that form back, drop upstream's `apps/skills/claude/*` copies into `~/.claude/skills/` as real directories — `dotfiles_link_skills_into()` detects real directories it doesn't own, skips them with a warning, and leaves them alone. That is upstream's intended split, at the cost of those three skills no longer coming from one source.

To resync with a newer upstream, copy `apps/skills/core/*` from the release tag over `home/.config/agents/skills/plannotator*` and commit to `kylemcd/skills`.

### Playwriter (browser control through the user's own Chrome)

[Playwriter](https://playwriter.dev) lets agents drive tabs in the real Chrome with Playwright snippets. It has three parts, and each one lives in a different place:

- **Skill:** `home/.config/agents/skills/playwriter/SKILL.md`. It is a byte-identical copy of upstream's `skills/playwriter/SKILL.md` in [remorses/playwriter](https://github.com/remorses/playwriter), taken at commit `b7ee082`. It is a short stub that tells the agent to run `playwriter skill` for the full docs, so the skill does not work without the CLI. Upstream's install command, `npx -y skills add https://playwriter.dev -g -y`, is not used. Like plannotator's extras, a global `skills add` writes into `~/.agents/skills`, which symlinks back into this repo. To resync, copy that file from upstream over this one and commit to `kylemcd/skills`.
- **CLI:** `playwriter` in `bun-packages`. Upstream documents `npm i -g playwriter`. Installing it with `bun install -g` works too: the binary runs under the asdf `node`.
- **Chrome extension:** ID `jfeammnjpkecdekppnclgkkffahnhfhe` in `chrome-extensions` (see [Chrome extensions](#chrome-extensions-chrome-extensions)). Chrome asks to enable it the next time it starts. Once it is enabled, agents open their own tabs with `context.newPage()` and control them without any click from the user. The extension icon is only for sharing a tab the user already has open: agents can see only those tabs and their own, and the icon turns green on a shared tab. `playwriter browser start` starts a separate Chrome for Testing that already has the extension loaded.

**No MCP server is configured, on purpose.** Upstream says the CLI with the skill is the recommended setup, and the MCP server (`npx -y playwriter@latest`) is for clients that cannot load skills. Claude Code and Codex can both load skills.

The CLI sends anonymous usage stats unless `PLAYWRITER_TELEMETRY=0` or `DO_NOT_TRACK=1` is set.

### Chrome extensions (`chrome-extensions`)

`dotfiles_install_chrome_extensions()` in `scripts/dotfiles.sh` is called by `install.sh`, so `computer install` and `computer pull` both run it. For each Chrome Web Store ID in `chrome-extensions`, it writes `<id>.json` into `~/Library/Application Support/Google/Chrome/External Extensions/`. That is Chrome's own per-user mechanism for preinstalling extensions on macOS. [Chrome's docs](https://developer.chrome.com/docs/extensions/how-to/distribute/install-extensions) describe it.

- **Chrome reads the folder only when it starts.** After a new ID is added, quit Chrome fully (Cmd+Q) and open it again.
- **Chrome does not enable the extension silently.** It shows a dialog that asks the user to enable it. That approval is the user's; an agent must not click it.
- **Removing a line does not uninstall the extension.** Remove the extension in Chrome. Chrome then blocklists it and ignores the file from then on.
- **Only Web Store IDs work.** On macOS, Chrome refuses external installs that do not come from the Web Store.
- **An agent's shell may not be able to write there.** Run from Claude Code's shell, the write failed with "Operation not permitted" on Chrome's profile folder. The function warns and the install goes on. Run `computer install` from your own terminal to write the file.

**The per-skill links also have a live watcher, not just a per-stow sync** — unlike `~/.agents` (a whole-directory symlink, live the moment a file exists on disk), the per-skill links for Claude and Codex only update when `dotfiles_link_skill_compat()` actually runs. `dotfiles_install_skill_watcher()` (also in `scripts/dotfiles.sh`, called right after it in `dotfiles_stow()`) registers a per-user launchd agent — `~/Library/LaunchAgents/dev.kylemcd.computer.skill-sync.plist`, `WatchPaths` on `home/.config/agents/skills` — that reruns the linking function the moment a skill is added, removed, or renamed there, with no `computer stow`/`pull` needed. Verified end-to-end: a new skill dir shows up under `~/.codex/skills/` in about a second, no command run. macOS only (no-op on Linux); logs to `~/.local/state/computer/skill-sync.log`. Re-registering (every `dotfiles_stow()` run) unloads and reloads it, so editing the plist logic here and re-running `computer stow` is enough to pick up changes — no manual `launchctl` needed. To inspect or remove it by hand: `launchctl list | grep skill-sync`, `launchctl unload ~/Library/LaunchAgents/dev.kylemcd.computer.skill-sync.plist`.

Also worth knowing: Codex separately has `/Users/kyle/Code/skills` registered as a project in `~/.codex/config.toml` — a fully independent manual clone of the same `kylemcd/skills.git` remote, unrelated to this repo's submodule and *not* touched by `dotfiles_link_skill_compat()` or the watcher. It needs its own occasional `git pull` and won't update just because the submodule here does.

### `~/.zshenv` is intentionally NOT in this repo

`~/.zshenv` holds live secrets (API keys) alongside the `ZDOTDIR` export, so it's a plain unmanaged file directly in `$HOME` — same reasoning as `~/.agent/memory/` below. **Never add it to this repo or symlink it in via stow.** If it needs a new line (like the `ZDOTDIR` export was), edit `~/.zshenv` directly, the same way `scripts/install.sh` edits `~/.gitconfig` directly with `git config --global`.

### Zen profile (`home/zen-profile/`)

Zen (Firefox-based) only reads `user.js` and `chrome/userChrome.css` from inside a profile directory, `~/Library/Application Support/zen/Profiles/<id>/`. That can't be pointed at `~/.config`, and `<id>` differs per machine, so `home/zen-profile/` is a sibling stow package whose `--target` is looked up at stow time by `dotfiles_stow_zen_profile()` in `scripts/dotfiles.sh`. `dotfiles_stow()` calls it, so every `computer stow`/`install`/`pull` keeps it current. macOS only; a no-op until Zen has created a profile.

- **Which profile:** every `Default=` path in Zen's `installs.ini` (and the `[Install…]` sections of `profiles.ini`), i.e. the profile Zen actually launches with. `profiles.ini`'s `Default=1` entry is ignored; on this Mac it points at an older profile Zen no longer opens.
- **`chrome/` is created before stowing**, for the same reason `~/.config` is: if it doesn't exist, stow folds it into one symlink into this repo, and Zen then writes its Mods file (`chrome/zen-themes.css`) straight into the working tree. That file is Zen's own; leave it unmanaged.
- **Restart Zen after a change.** Both files are only read at launch.
- **`user.js` wins over about:config** on every launch, so change a pref it sets here, not in the browser.

What it holds today:

- `user.js` sets `toolkit.legacyUserProfileCustomizations.stylesheets = true` (without it Zen ignores `userChrome.css`) and pins Website appearance to Light (`layout.css.prefers-color-scheme.content-override = 1`). Zen's window theme stays Dark; Automatic (`2`) would follow that window theme, not macOS.
- `chrome/userChrome.css` stops fullscreen videos on X closing about half a second after they open. Zen gives pages the *Website appearance* color-scheme only outside DOM fullscreen; inside it they get Zen's own window theme. With Zen set to Dark and websites to Light, the page's `prefers-color-scheme` flips the moment fullscreen starts, X re-renders the whole page, the fullscreened `<video>` is removed, and fullscreen ends. The CSS pins pages to the Website appearance value in and out of fullscreen, with explicit `light`/`dark` values: Zen's own `env(-moz-content-preferred-color-scheme)` doesn't resolve from `userChrome.css` and left every page dark. Upstream: [zen-browser/desktop#10074](https://github.com/zen-browser/desktop/issues/10074). It looks like an AeroSpace problem (a native-fullscreen Space appears and is torn down) but isn't: it reproduces with `aerospace enable off`.

### AeroSpace: config version and workspaces

`aerospace.toml` sets `config-version = 2`. Without it AeroSpace falls back to version 1 and prints a deprecation warning on every reload (`aerospace reload-config --dry-run --warnings-as-errors` exits 2).

Version 2 no longer infers `persistent-workspaces` from the bindings; it defaults to `[]`, and empty workspaces then disappear. The config lists them explicitly instead, the same 26 that version 1 inferred. **When you add or remove an `alt-<key>` workspace binding, update `persistent-workspaces` too.**

### AeroSpace: Discord and its launcher

Discord has no workspace rule on purpose. It is meant to be an ordinary managed window that goes wherever it is moved.

**AeroSpace cannot manage Discord when it starts through `/Applications/Discord.app`.** Since Discord 0.0.427 that bundle is a 17 MB launcher with the same bundle id (`com.hnc.Discord`). It starts the real app from `~/Library/Application Support/discord/app-<version>/Discord.app`, and after that handoff macOS reports the app's pid as `-1` (`NSRunningApplication.processIdentifier`; `lsappinfo` shows no `pid =` line). AeroSpace reaches each app through its pid, so it never sees Discord: `aerospace list-apps` leaves it out, and its window stays on screen on every workspace. This happened both for a Raycast launch and for `open -a Discord`.

Opening the real bundle directly (`open "$HOME/Library/Application Support/discord/app-0.0.427/Discord.app"`) gives a real pid. A launchd agent does that automatically:

- **Source:** `home/.config/aerospace/discord-direct-launch.swift`. It listens for app launches, and when Discord comes up without a pid it sends the real app `SIGTERM` and opens the same bundle directly. That is one restart about a second after Discord opens, whichever way it was opened (Raycast, the Dock, login). It never runs on a workspace switch. It uses a signal, not an Apple Event, so it needs no Automation permission. Its guards, each found by testing:
  - **It does nothing while any Discord has a real pid.** Opening the launcher while Discord already runs (`NSWorkspace.launchApplication("Discord.app")`, which the Stream Deck Discord plugin uses) adds a second, pid-less record next to the working one. An earlier version restarted the working Discord when that happened.
  - **It never stops a Discord process older than 2 minutes**, so a call in progress is never cut off.
  - **Discord restarts itself through the launcher to apply an update**, sometimes a second after a reopen. The agent waits 5 seconds after its own reopen, then fixes that restart too. An earlier one-minute cooldown left the updated Discord unmanaged.
  - **At most 3 reopens in 5 minutes**, so a reopen that keeps ending with no pid cannot loop.
- **Install:** `dotfiles_install_discord_watcher()` in `scripts/dotfiles.sh`, called from `dotfiles_stow()`. It builds the binary with `swiftc` into `~/.local/state/computer/bin/` when the source is newer, writes `~/Library/LaunchAgents/dev.kylemcd.computer.discord-direct-launch.plist` (`KeepAlive`), and reloads it. It skips machines without `/Applications/Discord.app`, and warns without `swiftc`.
- **Logs:** `~/.local/state/computer/discord-direct-launch.log`, one line per fix.

To check a running Discord, compare `aerospace list-apps | grep -i discord` (empty means unmanaged) with `pgrep -fl 'Discord.app/Contents/MacOS/Discord$'`. **Removing it** (for example once Discord's launcher keeps the pid): `dotfiles_uninstall_discord_watcher()` stops the agent and deletes its plist, binary and log on one Mac. Deleting the code alone would leave the agent running on every Mac that has it, so retire it in two steps:

1. In `dotfiles_stow()`, call `dotfiles_uninstall_discord_watcher` in place of `dotfiles_install_discord_watcher`, and push. Every Mac cleans itself up on its next `computer pull`.
2. Once they all have, delete both functions, their call, `home/.config/aerospace/discord-direct-launch.swift`, and this section.

### AeroSpace: Zoom meeting layout

The Zoom `[[on-window-detected]]` callback in `aerospace.toml` runs `home/.config/aerospace/zoom-meeting.sh` for every new Zoom window. Once a `Zoom Meeting` window exists, the script:

- minimizes Zoom's main `Zoom Workplace` window (`macos-native-minimize`), so only the call stays up;
- opens Granola with `open -g` if its main window isn't open (Granola's floating `Nub` and popups are ignored);
- moves Granola to the call's workspace (normally `z`), moves it right until it is the rightmost window there, and resizes it to `GRANOLA_WIDTH`.

Things to know before changing it:

- **`GRANOLA_WIDTH` is 504, not 500.** AeroSpace's `resize width` includes half of the 8pt inner gap, so 504 gives a 500pt window. 500pt is also as narrow as Granola goes; asking for 500 pushes the window 4pt into the right-hand gap.
- **The layout runs once per meeting window.** Zoom opens more windows during a call (chat, the share toolbar), and each one runs the callback again. The script records the meeting's window id in `~/.local/state/computer/zoom-meeting-last-window` and does nothing more for that id, so those windows don't undo a resize made by hand. The one exception: if the window that ran the callback is the main Zoom window (Zoom shows it late when a meeting link starts Zoom), it is minimized.
- **Commands pass `--window-id` every time** and the script unsets `AEROSPACE_WINDOW_ID`/`AEROSPACE_WORKSPACE`. AeroSpace sets those for callbacks, and a command without `--window-id` would act on the window that ran the callback.
- Logs go to `~/.local/state/computer/zoom-meeting.log`. Runs are serialized with a lock directory next to it; a lock older than a minute is treated as left over from a killed run.

## workbench sync (mutagen)

`computer mutagen` runs `scripts/mutagen-sync.sh`, which keeps `~/projects` in
two-way sync with the workbench homelab box
(`kyle@workbench.tail43f50e.ts.net:/home/kyle/projects`) over Tailscale, via
[mutagen](https://mutagen.io). Key points:

- **Idempotent + opt-in per machine.** It is NOT run by `computer install`,
  because it needs Tailscale up and this machine's SSH key authorized on
  workbench (two one-time, per-machine prerequisites the script can't automate).
- **mutagen is installed on demand** by the script, so it's deliberately kept
  out of the `packages` Brewfile (only machines that sync should have it).
- **No `~/.ssh/config` alias needed** — the endpoint is a full Tailscale
  MagicDNS name + user, so it resolves and authenticates from any network.
- The project file (`~/projects/mutagen.yml`) and its lock are generated by the
  script and are self-ignored, so they never sync to workbench.
- Full rationale + manual walkthrough: `~/projects/homelab/docs/mutagen-mac-setup.md`.

## Submodules

Three, all declared in `.gitmodules` and all tracking a branch rather than a
pinned SHA:

| Path | Remote | Branch |
|---|---|---|
| `home/.config/agents/skills` | `kylemcd/skills` (private) | `main` |
| `home/.config/tmux/plugins/tpm` | `tmux-plugins/tpm` | `master` (its default; it has no `main`) |
| `home/.config/tmux/plugins/tmux-floax` | `omerxx/tmux-floax` | `main` |

**Kept current automatically.** `dotfiles_update_submodules()` in
`scripts/dotfiles.sh` runs `git submodule update --init --recursive --remote`,
and `scripts/install.sh` calls it before anything reads from those directories.
So `computer install` and `computer pull` (which ends by running `install.sh`)
both populate a fresh clone *and* fast-forward every submodule to the tip of its
tracked branch. A failure there is a warning, not fatal — being offline
shouldn't block a stow of what's already on disk.

The tmux plugins were previously gitlinks with **no** `.gitmodules` entry and
empty working directories, so `tpm` and `tmux-floax` were never actually
installed — `run '~/.config/tmux/plugins/tpm/tpm'` and the `C-S-f` floax binding
in `tmux.conf` both silently did nothing, and `git submodule status` errored out
on the unregistered paths. They're real submodules now; don't re-create a
gitlink without a matching `.gitmodules` entry.

### The skills submodule specifically

`home/.config/agents/skills/` points at the private
[kylemcd/skills](https://github.com/kylemcd/skills) repo. That keeps all skill
content in one place, shared across every repo/machine that wants it, instead of
living only inside this dotfiles repo.

- **Cloning fresh?** `computer install` populates it. By hand:
  `git submodule update --init` (or clone with `--recurse-submodules`).
- **Editing a skill?** Just commit and push from inside
  `home/.config/agents/skills/` itself (it's its own repo) — `dotfiles_update_submodules()`
  passes `--merge`, so it stays on `main` rather than the detached HEAD plain
  `--remote` would leave, and an in-place commit lands on a real branch. No need
  to also bump the gitlink here — the next `computer pull` (on any machine)
  picks it up automatically. This means `git status` here may show the
  submodule as "modified" after a pull that picked up new commits; that's
  expected and safe to leave uncommitted. If you do want to lock in a
  specific skills version in this repo's history (e.g. for reproducibility),
  `git add home/.config/agents/skills && git commit` records the
  currently-checked-out commit as the pointer.
- **skillset symlinks** (`skillset install <name>`, used for shared Knock
  work skills) land inside this submodule directory too. They're excluded via
  the submodule's own `.git/info/exclude` — see
  `scripts/ignore-skillset-skills.sh` — so internal skill names never land in
  either repo's history. Re-run that script after `skillset install`/`uninstall`.

## Key Rules

- **Always check this repo first** before looking elsewhere for config files. If the user asks about a tool's config (AeroSpace, Ghostty, Neovim, Zsh, etc.), look in `home/.config/<tool>/` here first.
- Config files are stowed, so `home/.config/aerospace/aerospace.toml` here maps to `~/.config/aerospace/aerospace.toml` — everything under `home/.config/` mirrors `~/.config/` directly, with no wrapper folder.
- Do not create new top-level config directories without also updating `scripts/install.sh` to stow them (or, for anything under `~/.config/`, just add it under `home/.config/` — the `.config` package already covers it, no script change needed).
- If stow hits unmanaged-file conflicts during install/pull, `scripts/dotfiles.sh` now auto-backs up the conflicting targets to `~/.local/state/computer/stow-conflicts/<timestamp>/` before retrying.
- Dangling symlinks left by the old repo layout are also backed up before stow retries. Live foreign symlinks remain conflicts.
- After successfully stowing Zsh, `dotfiles_configure_zsh()` appends the `ZDOTDIR` export to the unmanaged `~/.zshenv` if missing, preserving existing content and secrets. It never puts `.zshenv` in version control.
- `install.sh`, `init.sh`, and `stow.sh` select the platform's Homebrew through `scripts/homebrew.sh` before checking tools. Installation uses `brew bundle --verbose` to show child output as it runs; the final listed package can otherwise hide an entire batch of downloads or builds.
- **Keep this file up to date.** When new tools, configs, skills, or conventions are added to this repo, update AGENTS.md to reflect them.


## CRITICAL: Only Edit Files In This Repo

**NEVER write to `~/.config/`, `~/`, or any path outside this repo directly.**

All config changes MUST be made to the files inside this repo (under `home/`). Stow symlinks them to the correct locations automatically. Writing directly to `~/.config/` bypasses version control and will be overwritten or will conflict with stow.

Examples:
- To add an agent skill → edit files under `home/.config/agents/skills/`, NOT `~/.config/agents/skills/`
- To change Ghostty config → edit `home/.config/ghostty/config`, NOT `~/.config/ghostty/config`

If a tool's install script (like `ocx`, `brew`, etc.) writes files directly to `~/.config/`, copy the relevant output back into this repo and do not leave changes outside the repo.

## Skills

Agent skills live in `home/.config/agents/skills/` and are stowed to `~/.config/agents/skills/`.

**IMPORTANT:** Always use the `skill-creator` skill when creating or modifying any skill. Never write a skill manually without going through `skill-creator` unless explicitly told to skip it.

### Available skills

- **defuddle** — extract clean markdown from web pages (prefer over WebFetch for articles/docs)
- **emil-design-eng** — UI polish and component design philosophy
- **feedback-loop** — self-validate work with deterministic feedback loops
- **fix-pr-comments** — address unresolved GitHub PR review threads
- **gh-stack** — stacked PRs with GitHub's native `gh stack` CLI extension
- **graphite** — stacked PRs with Graphite (gt)
- **json-canvas** — create/edit Obsidian Canvas files
- **obsidian-bases** — create/edit Obsidian Bases (.base files)
- **obsidian-cli** — interact with Obsidian vault via CLI
- **obsidian-markdown** — Obsidian Flavored Markdown syntax
- **skill-creator** — create/modify/eval agent skills
- **agent-browser** — browser automation via `agent-browser` CLI with dev server management, auth state, and UI verification
- **write-pr-description** — compose PR description content based on repo template and diff
- **worktree** — create/manage git worktrees with per-project copy/symlink/hook config from `~/.agent/memory/worktree-projects.json`
- **auto-build** — end-to-end autonomous implementation: Linear ticket → worktree → code → self-review → PR → babysit CI/comments
- **playwriter** — control the user's own Chrome through the Playwriter extension and `playwriter` CLI (vendored from upstream; see [Playwriter](#playwriter-browser-control-through-the-users-own-chrome))

## Agent Memory

`~/.agent/memory/` is a persistent cross-session key-value store for agents. It lives outside this repo (never version controlled) to avoid committing secrets.

Each file is a named JSON blob written by tools/extensions and read by agent skills:

| File | Written by | Read by | Contents |
|---|---|---|---|
| `agent-browser-projects.json` | Manually edited | agent-browser skill | Per-project config: dev server (command, cwd, port, readyPattern), auth (stateFile, refreshInstructions, sourceOrigin) |
| `agent-browser-playbooks/index.json` | agent-browser skill | agent-browser skill | Index of browser playbooks. Each entry: `description`, `repos` (array of `org/repo`), `when_to_use` (plain-English guidance on which tasks benefit), `playbook` (path to `.md`), `last_updated` |
| `agent-browser-playbooks/<key>.md` | agent-browser skill | agent-browser skill | Per-project browser playbook: routes, complex flows, shortcuts/tricks, auth notes. Loaded on demand when index entry matches current repo and task. |
| `worktree-projects.json` | Manually edited / worktree skill | worktree skill | Per-project worktree config: files to copy, dirs to symlink, postCreate/preDelete hooks. `_worktrees` key stores per-worktree metadata (stacking tool) keyed by absolute path. |

### Adding new memory files

Skills that need cross-session persistence should read/write named JSON files in `~/.agent/memory/`. Document the file in the table above when adding one.
