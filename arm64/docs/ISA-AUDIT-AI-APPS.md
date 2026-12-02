# ISA audit of the apps Omarchy's AI menu installs (arm64 image)

Static ARMv8.0-A check of every app that Omarchy 4.5.0-3's AI menu
(Install > AI, `/usr/share/omarchy/default/omarchy/omarchy-menu.jsonc`,
entries `install.ai.*`, mirrored by `remove.ai.*`) and the image's first-run
AI step (`omamobile-onboarding`, patch 0015 of `pkg/omamobile-shell`) install
on demand. The tablet's CPU (Exynos 5433: Cortex-A53 + A57) implements
ARMv8.0-A only (fp, asimd, aes, pmull, sha1, sha2, crc32); code built for a
later CPU dies there with SIGILL.

Method: `arm64/tools/t715-isa-audit-ai-apps` installs each app in the aarch64
dev container exactly the way the menu does (Omarchy's `[omarchy]` channel,
`https://pkgs.omarchy.org/stable/aarch64`, signatures enforced with the
pinned `omarchy-keyring`), plus the three installers that fetch more on top,
and runs `arm64/tools/t715-isa-audit --json` over what each installed. The
apps are never run — the container's CPU is newer than ARMv8.0, so running
proves nothing. No credential, account or login is used; no install needed
one, so nothing was skipped. Reports: `arm64/rootfs/out/isa-audit-ai-apps/json/`
(git-ignored), one JSON per app; summary: `.../summary.txt`.

`RISK` means "can fault": `t715-isa-audit` counts fault-class instructions
statically, including code a library only runs after checking the CPU
(ifunc/AT_HWCAP dispatch, as in ollama's libggml variants or a Go binary's
LSE + LL/SC pair). The dynamic answer comes from the tablet: see "On the
tablet" below.

Run date: 2026-11-28. Versions are the channel's as of that date; the channel
moves, the script re-reads them on every run (`versions.txt` next to the
reports).

## The app list and how each installs

From the menu's `install.ai.*` actions and the helpers they call
(`omarchy-pkg-add` = `pacman -S --needed`; `omarchy-install-and-launch` /
`omarchy-install-app` wrap `omarchy-pkg-add`):

| Menu entry | Install command | How it installs |
|---|---|---|
| Amp Desktop | `omarchy-install-and-launch 'Amp Desktop' amp-desktop-bin amp-desktop` | pacman `amp-desktop-bin` |
| ChatGPT Desktop | `omarchy-install-ai-chatgpt` | pacman `openai-codex-desktop` |
| Claude Desktop | `omarchy-install-ai-claude` | pacman `claude-desktop` |
| Grok Bot | `omarchy-install-and-launch 'Grok Bot' grok-bot grok-bot` | pacman `grok-bot` |
| Hermes Desktop | `omarchy-install-ai-hermes` → `omarchy-install-hermes-cli --now` | pacman `hermes-desktop`, then the app's own `install.sh` seeds a self-updating git checkout + venv into `~/.hermes` |
| LM Studio | `omarchy-install-app 'LM Studio' lmstudio-bin` | pacman `lmstudio-bin` (ships `/opt/lm-studio/lm-studio.AppImage`) |
| Ollama | `omarchy-install-app Ollama ollama` | pacman `ollama` |
| OpenClaw | `omarchy-install-ai-openclaw` → `omarchy-install-openclaw-cli --now` | pacman `openclaw`, then the package's seed `install-cli.sh --install-method npm` installs a private Node + the bundled `openclaw.tgz` into `~/.openclaw` |
| Perplexity | `omarchy-install-and-launch Perplexity perplexity perplexity` | pacman `perplexity` |
| T3 Code | `omarchy-install-ai-t3-code` → `omarchy-install-t3code-app stable` | arm64 AppImage from `github.com/pingdotgg/t3code` latest release, sha512-verified against the release feed, into `~/.local/share/t3code/T3-Code.AppImage` (plus pacman `fuse3`) |

The first-run setup's AI step (patch 0015) offers the same two desktop apps
(`claude-desktop`, `openai-codex-desktop`, via the same two
`omarchy-install-ai-*` commands) — already in the table. Its default-agent
pick (`omarchy-default-agent --install claude|codex|opencode|gemini|copilot|grok`)
installs mise-backed CLIs; `mise-bin` 2026.11.14-1 was already checked on the
tablet on 2026-11-25 (see `arm64/rootfs/omarchy-pins`). Those npm/http agent
tools are not menu apps and are not covered here; they are the possible
follow-up.

## Results (one row per app)

Counts are ELF files scanned (`checked`), verdicts OK/RISK, and the
fault-class instruction counts summed over the RISK files as scanned (a
hardlinked path such as `/usr/bin/amp-desktop` = `/opt/amp/amp-desktop` is
counted once per path). `lse i/o` is LSE inline / outline-helper;
`pac_bti` hint-space counts are omitted as harmless on ARMv8.0.
"Files scanned" is the installed files of the package, or the install
directory for the fetching installers.

| App | Version | Checked | OK | RISK | Instruction classes found (sums over RISK files) |
|---|---|---|---|---|---|
| amp-desktop | 0.1.29927281-1 | 8 | 4 | 4 | lse 112/153, dotprod 12952, sve 11277, i8mm 2888, crypto2 545, pauth 100, rcpc 6, sme 32 |
| claude-desktop | 6.28899.6-1 | 14 | 9 | 5 | lse 2392/245, dotprod 6494, sve 5794, crypto2 846, i8mm 1444, pauth 51, rcpc 2, sme 16 |
| chatgpt-desktop (openai-codex-desktop) | 26.1120.50957-1 | 33 | 25 | 8 | lse 116/314, sve 13555, crypto2 10254, dotprod 7897, i8mm 2203, sme 94, rdm 68, rcpc 10, pauth 56, fcma 2, rng 20 |
| grok-bot | 1.3.0-1 | 17 | 15 | 2 | lse 0/61, dotprod 6325, sve 5370, i8mm 1440, crypto2 197, pauth 48, rcpc 2, sme 16 |
| hermes-desktop (package) | 2026.9.7-7 | 9 | 8 | 1 | lse 0/100, dotprod 4534, sve 5961, i8mm 1440, crypto2 144, pauth 52, rcpc 2, sme 11 |
| hermes runtime (`~/.hermes`, commit 2237be35) | — | 63 | 55 | 8 | lse 1776/239, crypto2 4521, sve 3285, dotprod 808, i8mm 899, sme 46, rcpc 6, rng 6, jscvt 2 |
| lmstudio (package) | 0.4.29-1 | 2 | 2 | 0 | — (the wrapper and the AppImage runtime are ARMv8.0-clean; the app inside is not) |
| lmstudio AppImage contents | 0.4.29 | 54 | 46 | 8 | lse 4876/255, sve 13711, crypto2 2265, dotprod 4704, i8mm 1819, rcpc 6, pauth 2, sme 34, rng 5 |
| ollama | 0.35.0-1 | 28 | 20 | 8 | lse 1581/99, sve 75216, dotprod 8820, fp16 1755, rcpc 132, i8mm 1104, crypto2 208 |
| openclaw (package) | 2026.10.5-1 | 0 (5 non-ELF files: installer, tgz, icons) | 0 | 0 | — |
| openclaw runtime (`~/.openclaw`) | 2026.10.5 (1b58cb9), node v24.21.0 | 12 | 9 | 3 | lse 1776/108, sve 1253, crypto2 1555, rng 4 |
| perplexity | 26.11.3+build183701-2 | 14 | 4 | 10 | lse 56/314, fp16 4546, dotprod 10376, sve 7068, crypto2 3163, i8mm 2162, bf16 592, sme 45, pauth 51, rcpc 4, rng 6 |
| t3code AppImage contents | 0.1.13 (arm64) | 42 | 29 | 13 | lse 91/183, sve 76177, dotprod 15150, i8mm 2548, rcpc 138, fp16 1743, pauth 50, crypto2 222, sme 16 |
| AppImage runtimes (both files themselves) | — | 2 | 2 | 0 | — |

## RISK executables, per app

Paths are as installed on the tablet; `~` is the desktop user's home (the
container used `/audit-home`, AppImages were scanned extracted).

- **amp-desktop**: `/opt/amp/amp-desktop` (same inode as `/usr/bin/amp-desktop`), `/opt/amp/libffmpeg.so`, `/opt/amp/resources/amp-passkey-helper`
- **claude-desktop**: `/usr/lib/claude-desktop/claude-desktop`, `/usr/lib/claude-desktop/libffmpeg.so`, `/usr/lib/claude-desktop/resources/app.asar.unpacked/resources/github-mcp/github-mcp-server`, `/usr/lib/claude-desktop/resources/claude-ssh-askpass`, `/usr/lib/claude-desktop/resources/cowork-linux-helper`
- **chatgpt-desktop**: `/usr/lib/chatgpt/ChatGPT`, `/usr/lib/chatgpt/resources/codex`, `/usr/lib/chatgpt/resources/codex-code-mode-host`, `/usr/lib/chatgpt/resources/node`, `/usr/lib/chatgpt/resources/cua_node/bin/node`, `/usr/lib/chatgpt/resources/cua_node/bin/node_repl`, `/usr/lib/chatgpt/resources/cua_node/lib/node_modules/@img/sharp-libvips-linux-arm64/lib/libvips-cpp.so.8.18.7`, `/usr/lib/chatgpt/resources/tectonic/tectonic`
- **grok-bot**: `/opt/Grok Bot/grok-bot`, `/opt/Grok Bot/libffmpeg.so`
- **hermes-desktop**: `/opt/hermes-desktop/Hermes`; runtime: `~/.hermes/bin/uv`, `~/.hermes/hermes-agent/node_modules/@esbuild/linux-arm64/bin/esbuild`, `~/.hermes/hermes-agent/node_modules/esbuild/bin/esbuild`, `~/.hermes/hermes-agent/node_modules/@rolldown/binding-linux-arm64-gnu/rolldown-binding.linux-arm64-gnu.node`, `~/.hermes/hermes-agent/node_modules/@rolldown/binding-linux-arm64-musl/rolldown-binding.linux-arm64-musl.node`, `~/.hermes/hermes-agent/venv/lib/python3.11/site-packages/cryptography/hazmat/bindings/_rust.abi3.so`, `~/.hermes/hermes-agent/venv/lib/python3.11/site-packages/nemo_relay/_native.abi3.so`, `~/.hermes/hermes-agent/venv/lib/python3.11/site-packages/pillow.libs/libavif-f796425e.so.16.4.2`
- **lmstudio**: everything inside `/opt/lm-studio/lm-studio.AppImage`: `lm-studio`, `resources/app/.webpack/lms`, `resources/app/.webpack/bin/deno`, `resources/app/.webpack/bin/esbuild`, `resources/app/.webpack/bin/node`, `resources/app/.webpack/bin/extensions/backends/vendor/linux-llama-cuda13-arm-vendor-v1/libcublasLt.so.13`, `resources/app/.webpack/bin/extensions/frameworks/lmlink-connector-linux-arm64-0.2.2/lmlink-connector`, `resources/app/.webpack/lib/libvips-cpp.so.8.17.3`
- **ollama**: `/usr/bin/ollama` (Go: LSE and LL/SC paths both present — it ran on the tablet on 2026-11-25, the LL/SC path is taken), `/usr/lib/ollama/libggml-cpu-armv8.2_{1,2,3}.so`, `libggml-cpu-armv8.6_{1,2}.so`, `libggml-cpu-armv9.2_{1,2}.so` (ggml loads only the variant the CPU matches; on ARMv8.0 that is `libggml-cpu-armv8.0_1.so`, which is OK)
- **openclaw**: runtime `~/.openclaw/tools/node-v24.21.0/bin/node`, `~/.openclaw/tools/node-v24.21.0/lib/node_modules/openclaw/node_modules/@esbuild/linux-arm64/bin/esbuild`, `~/.openclaw/tools/node-v24.21.0/lib/node_modules/openclaw/node_modules/esbuild/bin/esbuild`
- **perplexity**: `/opt/Perplexity/perplexity`, `/opt/Perplexity/libffmpeg.so`, `/opt/Perplexity/resources/native/bin/appserver`, `.../asi`, `.../asi_exec`, `.../gws`, `.../pplx-landlock-exec`, `.../pplx-search`, `.../rg`, `.../uv`
- **t3code**: inside `~/.local/share/t3code/T3-Code.AppImage`: `t3code`, `libffmpeg.so`, `resources/app.asar.unpacked/node_modules/@ff-labs/fff-bin-linux-arm64-{gnu,musl}/libfff_c.so`, `resources/app.asar.unpacked/node_modules/@napi-rs/keyring{,-linux-arm64-gnu}/keyring.linux-arm64-gnu.node` (2 files), `resources/app.asar.unpacked/node_modules/@transcribe-cpp/linux-arm64-cpu-vulkan/libggml-cpu-armv8.{2_1,2_2,2_3,6_1,6_2,9.2_1,9.2_2}.so`

## On the tablet (2026-11-28)

The static scan says "can fault"; only a run on the CPU decides. Each app was downloaded on the
reference tablet (kernel 6.12.114, Exynos 5433) from the same channel, into a scratch folder with
its own pacman database (nothing installed), then, as user `nobody`:

- `t810-isa-audit --run` over the whole package: every ELF executable once with `--version`
  (then `--help`), 10 s each;
- the main binary started for 30 s (Electron: `--no-sandbox --ozone-platform=headless`), then
  killed; SIGILL looked for in its log and in systemd-coredump;
- the runtimes the OpenClaw and Hermes installers fetch, from their upstreams, checksum-verified:
  Node 24.21.0 (SHA-512, Ed25519, zlib, a regex, a float loop), esbuild 0.28.2 (a bundle),
  uv 0.13.10 (a venv); T3 Code 0.1.13's arm64 AppImage (sha512 from its release feed) as above.

| App | Executables run | SIGILL | Main binary, 30 s |
|---|---|---|---|
| ollama 0.35.0-1 | 18 | 0 | `serve`, then `list` answers |
| amp-desktop-bin 0.1.29927281-1 | 7 | 0 | headless: SIGSEGV in libgtk-3; on screen: running (see below) |
| claude-desktop 6.28899.6-1 | 14 | 0 | running |
| grok-bot 1.3.0-1 | 17 | 0 | running |
| hermes-desktop 2026.9.7-7 | 9 | 0 | running |
| perplexity 26.11.3+build183701-2 | 14 | 0 | headless: SIGSEGV in libgtk-3; on screen: running (see below) |
| openai-codex-desktop 26.1120.50957-1 | 33 | 0 | running |
| lmstudio-bin 0.4.29-1 (the AppImage's contents) | 54 | 0 | running |
| T3 Code 0.1.13 (the AppImage's contents) | 42 | 0 | running |
| Node 24.21.0, esbuild 0.28.2, uv 0.13.10 | 3 | 0 | each did its work, exit 0 |

**No SIGILL anywhere.** Headless, Amp and Perplexity crash at the same offset of libgtk-3 when
GTK creates a widget with no display (signal 11, not 4). On 2026-11-29 both were started in the
owner's Wayland session on the tablet (screen on, session unlocked, `--ozone-platform=wayland`,
a scratch HOME), 25 s each: both were still running when killed, with no SIGILL in their logs and
no core dump; Perplexity had loaded its sign-in page. The crash was the missing display, not the
CPU.

## Reading of the results

- RISK does not mean "cannot run". The image's own Chromium 158 (`/usr/lib/chromium/chromium`)
  is RISK too, with about 8,000 SVE and 6,500 dotprod instructions, and it runs on the
  tablet: Chromium, V8, BoringSSL, libvpx, dav1d and XNNPACK pick their code from the CPU's
  features at run time. The Electron apps, their `libffmpeg.so` and the npm, uv and Python
  payloads are built the same way.
- ollama shows the same: its ggml variants for ARMv8.2 to ARMv9.2 are RISK, ggml loads the one
  the CPU matches (`libggml-cpu-armv8.0_1.so`, OK), and the Go binary keeps an LL/SC fallback.
- What the scan is good for: it lists what to run. A binary built for a later CPU as a whole
  (`-march=armv8.2-a`) usually faults early, and `--run` catches that. None of the AI menu's apps is
  such a binary today. The channel moves: run the script again, and the tablet run, when a menu
  app changes version.
- Not run: the Python wheels of the Hermes runtime (`cryptography`, pillow's libavif,
  `nemo_relay`), installed by Hermes' own installer; they are manylinux aarch64 wheels, whose
  baseline is ARMv8.0.

## Could not be installed

None. All ten menu apps installed in the container without an account or a
login (the OpenClaw and Hermes seed installers are anonymous; T3 Code's
AppImage is a public GitHub release, checksum-verified against its feed).

## Reproduce

```
arm64/tools/t810-isa-audit-ai-apps          # one throwaway dev container
arm64/rootfs/out/isa-audit-ai-apps/summary.txt   # one line per app
arm64/rootfs/out/isa-audit-ai-apps/json/*.json   # full t810-isa-audit reports
```
