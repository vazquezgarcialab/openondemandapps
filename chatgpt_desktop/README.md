# ChatGPT Desktop (trial) — ERIS Nucleus

OpenAI's [ChatGPT desktop app](https://learn.chatgpt.com/docs/linux/linux-app) (Linux preview, includes
Codex) in a VNC session on a Nucleus **compute node**, built the same way as
[`claude_desktop`](../claude_desktop/README.md).

**This is a trial, not a lab-supported app.** Before using it with data under `/data/vazquez`, check that
MGB allows OpenAI's service for that data: whatever the app reads is sent to OpenAI.

## Codex's sandbox does not work here

Codex confines the commands it runs with bubblewrap, which cannot work on Nucleus compute nodes. Measured
on 2026-12-20 with the bundled `codex` 0.179.0-alpha.5.1, inside the container:

| Mode | Result |
|---|---|
| Default sandbox | `bwrap: Can't bind mount /oldroot/ on /newroot/` |
| `use_legacy_landlock` (deprecated) | refuses: "requires bubblewrap" |

The app leaves Codex's sandbox setting at its default, so expect commands to fail. Turning the sandbox off
in the app would let Codex run commands with **your full access** to `/data`, `/scratch` and your home
directory, with only its approval prompts in between. The launcher does not do that for you. For agent work
on cluster files, `claude_desktop` is the tested option.

## Signing in

Click **Continue to sign in**. The page opens in Firefox in the same VNC desktop and returns to the app
through `127.0.0.1:1455` on the node. There is no taskbar: **Alt+Tab** switches windows. If someone else on
the same node is using port 1455, sign-in may fail; start a new session or use **Sign in another way**.

## Where things are kept

| What | Where |
|---|---|
| Settings, login, chat state | `~/.config/chatgpt-desktop/` (about 150 MB at first launch; owner only) |
| Browser cache and Codex runtime (about 400 MB) | `/scratch/<first letter>/<user>/chatgpt-desktop-cache/` |
| Stored secrets | GNOME keyring in `~/.local/share/keyrings/`, shared with `claude_desktop`: no password, protected only by file permissions |

A Codex CLI's `~/.codex` is not used or changed, so the two have separate logins and settings. The app
always downloads its runtime to `~/.cache/codex-runtimes`, so the launcher makes that a link to scratch
unless a real directory is already there.

## Image

OpenAI supports Ubuntu, Debian, Fedora and Arch, not EL9, so the app runs in an Ubuntu 24.04 container. The
app does not update itself; rebuild the image:

```bash
module load Apptainer/1.4.2-1.el9
export APPTAINER_CACHEDIR=/data/vazquez/users/$USER/.apptainer/cache
srun -p short -c 4 --mem 16G -t 60 \
  apptainer build chatgpt-desktop.sif chatgpt_desktop/container/chatgpt-desktop.def
```

For the trial, the form points at a personal image under `/data/vazquez/users/iv064/ondemand/images/`. Move
it to `/data/vazquez/ondemand/images/` before offering the app to the lab.

## Status (2026-12-20, app 26.1215.41732)

- **Works:** the app starts on a compute node and reaches its sign-in screen, and web links open in Firefox.
- **Not tested:** signing in, staying signed in between sessions, and Codex running commands with the
  sandbox off.
