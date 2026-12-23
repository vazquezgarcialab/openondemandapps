# Claude Desktop — ERIS Nucleus

Anthropic's [Claude desktop app](https://code.claude.com/docs/en/desktop-linux) (Linux beta) in a VNC
session on a Nucleus **compute node**: chat, Cowork and Claude Code in one window, with `/data` and your
home directory available to it. It replaces the retired
`claude_science` app (see [Coming from the Claude Science app](#coming-from-the-claude-science-app)).

For Claude Code alone, the `vscode` / `vscode_tunnel` apps already work: install the Claude Code
extension from the marketplace, or run `claude` in the terminal. This app is for the full desktop app.

## Coming from the Claude Science app

Anthropic ended access to the standalone Claude Science app on 2026-12-16 (Enterprise plans:
2027-01-08), so the `claude_science` OnDemand app was removed from this repo. Claude Science continues
in beta inside Claude; on Team and Enterprise plans an Owner has to turn it on. Check
<https://claude.ai/science> for your account.

**Old work is not deleted, but does not move by itself.** Keep your Claude Science data directory
(`~/.claude-science`, or the one you set in the form). To copy projects into Claude, make sure no
Claude Science session is running, go to <https://claude.ai/move-claude-science> and choose the `orgs`
folder inside that directory. This uploads a copy. Files over 250 MB, saved credentials and connector
sign-ins are among the things that stay behind, and on Team and Enterprise an admin may have to allow
it first. Details: [migration FAQ](https://claude.com/docs/claude-science/migration-faq).

**Claude Science in Claude runs code in the cloud by default**, not on the compute node as the old app
did. Check where a session runs before using it with cluster data.

## Form options

- **Partition / cores / memory / hours** — CPU only. Claude runs in Anthropic's cloud; the node hosts
  the app, the code Claude Code runs, and Cowork's VM. 4 cores / 16 GB is a comfortable default.
- **Run on a Cowork-capable node** (default off) — keeps the job off nodes without `/dev/kvm`, where
  Cowork's VM cannot start (see below). Off by default because no account we tested offers that VM:
  on an organization account the environment choices are This computer / SSH / Remote Control, so
  tasks run directly on the node, which works on every node. Tick it if your account offers the VM.
- **Claude Desktop Apptainer image** — the shared lab image (see below).

## Signing in

Click **Get started**. The sign-in page opens in Firefox inside the same VNC desktop; after you sign
in, click **Open Claude** on the "Finish sign-in in the Claude app" page and allow the `claude://`
link — the app then signs in. If your organization requires SSO, the app says so after a Google
sign-in: type your **work email** into the Claude window's "Enter your email" box instead, finish the
SSO login in Firefox, and click **Open Claude** again. The desktop has no taskbar: if Firefox seems
to vanish it is behind the maximized Claude window — **Alt+Tab** brings it back.

The sign-in is kept in a GNOME keyring at `~/.local/share/keyrings/`, so later sessions start signed
in. A batch job has nobody to type a keyring password, so on first launch the launcher creates the
default keyring with **no password**: its contents are protected only by the file's permissions
(mode 0600, owner only), not by encryption. An existing keyring is left alone; if it has a real
password, GNOME will ask for it to unlock.

App state (settings, Claude Code config) lives in `~/.config/Claude`.

## Where tasks run and where files go

With **Environment: This computer** (the default), tasks run directly on the compute node, inside the
container, with your own access to `/data`, `/scratch` and your home directory, and the approval mode
set in the chat box ("Accept edits" by default).

With no folder chosen, a task works in a throwaway **scratch workspace**. The app keeps these under
`~/.config/Claude/scratch-workspaces`, which would fill the home quota, so the launcher makes that a
symlink to `/scratch/<first letter>/<user>/claude-scratch-workspaces` (moving anything already there,
once). Treat it as scratch: keep anything that matters with the app's "Save as environment", or use
**Choose folder…** to work in a folder under `/data/vazquez/users/<you>/` from the start.


### Three launcher details that sign-in depends on

Each was found by a real sign-in through the portal (2026-12-10):

- **`XDG_DATA_DIRS=/usr/local/share:/usr/share`.** The job inherits `XDG_DATA_DIRS` from the host's
  environment modules (`/apps/software/...`), which hides the image's `/usr/share`. Firefox then
  cannot find the `.desktop` file registering Claude as the `claude://` handler, and **Open Claude**
  silently does nothing. Checked with the same GIO lookup Firefox uses: no handler before, 
  `com.anthropic.Claude.desktop` after.
- **A pre-created keyring.** Without one, GNOME pops up "Choose password for new keyring" in the
  middle of sign-in.
- **`--password-store=gnome-libsecret`.** Chromium chooses its secret store from the desktop
  environment; a bare xfwm4 session is not one it knows, so it silently used plaintext "basic"
  storage and Claude warned "No system keyring is available … sign-in can't be saved", with the
  keyring running. With the flag it writes its `Chrome Safe Storage Control` item to the keyring,
  which it does not do without it.

## Why a container

The official Linux app ships only as a `.deb` for Ubuntu 22.04+ / Debian 12+; Nucleus is EL9. The
image (`container/claude-desktop.def`) is Ubuntu 24.04 with TurboVNC, xfwm4, gnome-keyring, Firefox
(Mozilla's deb — Ubuntu's own is a snap) and `claude-desktop` from Anthropic's apt repository, whose
signing key fingerprint the build checks. The package's recommended QEMU/OVMF/virtiofsd stack is
installed on purpose: it is Cowork's VM.

## Updating

The Linux app **does not update itself**. To pick up a new release, rebuild the image and replace the
shared copy; running sessions keep the old version until restarted.

```bash
module load Apptainer/1.4.2-1.el9
export APPTAINER_CACHEDIR=/data/vazquez/users/$USER/.apptainer/cache
srun -p short -c 4 --mem 16G -t 60 \
  apptainer build claude-desktop-new.sif claude_desktop/container/claude-desktop.def
IMG=/data/vazquez/ondemand/images/claude-desktop
cp claude-desktop-new.sif "$IMG/"
mv "$IMG/claude-desktop.sif" "$IMG/claude-desktop-<old ver>.sif"   # don't overwrite: sessions may be using it
mv "$IMG/claude-desktop-new.sif" "$IMG/claude-desktop.sif"
```

## Measured on Nucleus (2026-12-10, app 18.57950.2)

- **The app starts and renders** inside Apptainer on a compute node (`short` partition), under Xvnc,
  with software rendering (`--disable-gpu`: Xvnc has no GLX). It starts without `--no-sandbox`
  and logs no sandbox errors — unlike Claude Science's bubblewrap, which cannot run on these nodes.
- **Cowork's VM could only run on some nodes.** On `erishpc-compute-062`, inside the container,
  `qemu-system-x86_64 -accel kvm` reports `kvm support: enabled` with a `vhost-vsock-pci` device
  attached. But `/dev/kvm` exists on only **35 of the 61 nodes probed**; the other 26 have no
  `/dev/kvm` at all (the kvm module is evidently not loaded there), and Slurm has no node feature to
  select on. `/dev/vhost-vsock` is present and world-writable everywhere; where `/dev/kvm` exists it
  is world-writable too, so no `kvm` group membership is needed.

  | Partition | Nodes | Without `/dev/kvm` |
  |---|---|---|
  | `interactive` | 4 | 2 |
  | `short` | 15 | 8 |
  | `normal` | 8 | 0 |
  | `bigmem` | 23 | 2 |
  | `long` | 17 | 14 |

  Without KVM: `erishpc-compute-[004,006,015,017,019,021,032-038,044,051-053,055-057,064-067,077-078]`.
  Not probed (down/reserved at the time): 030, 039, 058, 059, 063, 080. The form's Cowork checkbox
  `--exclude`s the known list (set in `submit.yml.erb`), and the launcher logs whether `/dev/kvm` and
  `/dev/vhost-vsock` are usable to the session's `output.log`. Asking MGB to load the kvm module on
  every node would remove the restriction.
- **Verified end to end through the portal** (organization SSO account, `erishpc-compute-026` and
  `-010`): sign-in, staying signed in across sessions (no keyring prompt or warning), a task on
  "This computer" producing a spreadsheet and chart, and scratch workspaces landing in `/scratch`.
- **Cowork's VM is not offered to that account:** environments are This computer, SSH and Remote
  Control only, and no `qemu` ever started. The node side is ready if an account does offer it.
- **Claude Science** is a per-organization plugin: "Claude Science isn't turned on for your
  organization" until an admin enables it (Organization settings → Claude Science → Set up). Not an
  app issue; check `claude.ai/science` in any browser.

## Known limitations

- **One session at a time.** `~/.config/Claude` is locked by the running app (Electron's profile
  lock), so expect a second concurrent session to fail to start the app. Not tested.
- **Software rendering over VNC** — usable, but less smooth than the native app.
- Computer Use and dictation are not available on Linux at all.
- The app's own log is `claude-desktop.log` in the session directory. If the app exits three times
  in quick succession, the launcher stops restarting it and opens an xterm showing that log.
