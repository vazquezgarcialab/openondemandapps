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

What happens next depends on the app's approval setting (recorded in the session files on 2026-12-20):

| Approval setting | Result |
|---|---|
| Auto-review (a second AI model decides) | The command is retried **outside the sandbox** with your full access to `/data`, `/scratch` and home. `hostname` was approved and run within 3 seconds, without asking the user |
| Approvals by the user | Codex was not allowed to ask to leave the sandbox, so every command and file edit failed |

Neither gives you isolation or a say over each command, so use this app for **chat only**. Full access removes
the checks altogether; do not choose it. For agent work on cluster files, use `claude_desktop`.

## Signing in

Click **Continue to sign in**. The page opens in Firefox in the same VNC desktop and returns to the app
through `127.0.0.1:1455` on the node. There is no taskbar: **Alt+Tab** switches windows. If someone else on
the same node is using port 1455, sign-in may fail; start a new session or use **Sign in another way**.

If Google rejects a password typed into the remote desktop, use "Try another way", or sign in with a code
from your own computer:

```bash
module load Apptainer/1.4.2-1.el9
CODEX_HOME=~/.config/chatgpt-desktop/codex apptainer exec -B /data \
  /data/vazquez/users/iv064/ondemand/images/chatgpt-desktop/chatgpt-desktop.sif \
  /usr/lib/chatgpt/resources/codex login --device-auth
```

## Where things are kept

| What | Where |
|---|---|
| Settings, login, chat state (about 1.2 GB, owner only) | `/data/vazquez/users/<you>/.chatgpt-desktop/`, linked from `~/.config/chatgpt-desktop`; in home if you have no folder there |
| Browser cache and Codex runtime (about 3 GB) | `/scratch/<first letter>/<user>/chatgpt-desktop-cache/` |
| Work with no folder chosen | `~/Documents/Codex`, linked to `/scratch/<first letter>/<user>/chatgpt-scratch-workspaces/` |
| Stored secrets | GNOME keyring in `~/.local/share/keyrings/`, shared with `claude_desktop`: no password, protected only by file permissions |

Treat the default work folder as temporary, as in `claude_desktop`: for anything that matters, open a folder
under `/data/vazquez/users/<you>/` instead. If `~/Documents/Codex` already holds files, the launcher leaves it
in home; move them out and the next session makes the link.

If `~/.config/chatgpt-desktop` is already a real folder, the launcher leaves it alone. To move it off your
home quota, end the session first, then:

```bash
[ ! -L ~/.config/chatgpt-desktop ] && chmod -R u+w ~/.config/chatgpt-desktop &&
  mv -T ~/.config/chatgpt-desktop /data/vazquez/users/$USER/.chatgpt-desktop &&
  ln -s /data/vazquez/users/$USER/.chatgpt-desktop ~/.config/chatgpt-desktop
```

This takes several minutes. The `chmod` is needed because the app makes some of its folders read-only, which
stops `mv` from removing the originals. Errors about `setting attribute 'user.panfs...'` are harmless.

Use one session at a time. When a session is deleted or times out, the app's lock file stays behind; the next
session clears it, unless another ChatGPT session is active.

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

- **Works:** signing in, staying signed in between sessions, chat, and Codex running `hostname` (outside its
  sandbox, see above).
- **Does not work safely:** Codex running commands or editing files (see above).
- **Not tested:** clearing a leftover app lock in a real session.
