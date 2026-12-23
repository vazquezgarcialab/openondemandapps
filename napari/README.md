# napari — ERIS Nucleus

Launches the [napari](https://napari.org/) multi-dimensional image viewer inside an XFCE/VNC session
on an ERIS Nucleus compute node — for interactive visualization and analysis of large n-dimensional
imaging data (microscopy, whole-slide, volumetric). The image also bundles
[cellpose](https://www.cellpose.org/) for deep-learning cell/nucleus segmentation, and
[napari-spatialdata](https://spatialdata.scverse.org/projects/napari/) for 10x Xenium, Atera and Visium
data (see [10x spatial data](#10x-spatial-data-xenium-atera-visium)).

This is a **desktop GUI** app: it uses OnDemand's `vnc` Batch Connect template (TurboVNC + noVNC) and
runs an Apptainer image bundling TurboVNC + a minimal XFCE window manager + napari.

## Form options

- **Partition** — ERIS Nucleus SLURM partition (`normal`, `bigmem`, `long`, `short`, `interactive`)
- **Number of cores / Memory / Number of hours** — job resources (napari benefits from more memory for
  large multi-dimensional images)
- **napari Apptainer image** — path to the `.sif` (default the shared lab image under
  `/data/vazquez/ondemand/images/napari/`)

## Build the image

A build recipe is included at [`container/napari.def`](container/napari.def) (Ubuntu 22.04 + XFCE
window manager + TurboVNC + VirtualGL; napari, cellpose and the spatialdata packages in a separate
Python 3.12 environment at `/opt/napari-env`, because napari-spatialdata needs Python 3.11 or newer).
The image records the package versions it was built with in `/opt/napari-env/requirements.lock.txt`.

```bash
module load Apptainer/1.4.2-1.el9
export APPTAINER_CACHEDIR=/data/vazquez/users/$USER/.apptainer/cache
apptainer build /data/vazquez/ondemand/images/napari/napari-<ver>.sif napari/container/napari.def
```

Test the new file by entering its path in the form's image field, then swap it in: rename the current
`napari.sif` to `napari-<old build date>.sif` and the new file to `napari.sif`.

Build on a compute node (the login node's memory cap kills `mksquashfs`); use a node-local
`APPTAINER_TMPDIR` (see the repo README).

## GPU note

Pick the **`gpu-l40s`** partition to run on an NVIDIA L40S (48 GB); the form then requests a GPU
automatically and caps wall time at 8 h.

- **Display:** software OpenGL (Mesa `llvmpipe`) on the CPU partitions; on `gpu-l40s` the launcher runs
  napari under `vglrun -d egl` for hardware-accelerated OpenGL. (The EGL back end is required — the
  compute nodes are headless, so VirtualGL's default GLX back end has no X server on the GPU to attach
  to.) It falls back to software GL if the probe fails.
- **cellpose:** the image ships the **CUDA 13.0 PyTorch** wheels, so cellpose segmentation runs on the
  GPU when one is allocated and on the CPU otherwise. The container is started with `apptainer --nv`,
  which exposes the host NVIDIA driver inside it.

## 10x spatial data (Xenium, Atera, Visium)

10x's own viewers (Xenium Explorer, 10x Explorer, Loupe) run only on Windows and macOS. In this app,
[napari-spatialdata](https://spatialdata.scverse.org/projects/napari/) shows the same data on the cluster:
morphology images, cell boundaries, transcripts and the cell-by-gene table.

**1. Convert the 10x output folder once** to a SpatialData `.zarr`, using the `to-spatialdata` command
in the image. Small datasets can be converted from the session's terminal. For a full run, use a Slurm
job: a whole Xenium or Atera run can need 64 GB of memory or more.

```bash
module load Apptainer/1.4.2-1.el9
apptainer exec -B /data /data/vazquez/ondemand/images/napari/napari.sif \
  to-spatialdata xenium /data/.../output-XETG... /data/.../sample.zarr
```

The first argument is `xenium`, `atera`, `visium` or `visium_hd`. The converter also gives cell
outlines numeric IDs, keeping the 10x text IDs in a column: napari-spatialdata 0.7.5 can't display
outlines with text IDs ([scverse/napari-spatialdata#404](https://github.com/scverse/napari-spatialdata/issues/404)). Write the `.zarr` next to the data
under `/data` or `/scratch`, not in your home folder (`/scratch` files are deleted after 20 days).

**2. Open it in napari:** in the session's terminal run `napari --plugin napari-spatialdata
/data/.../sample.zarr`, or open the folder from napari's File menu. In the SpatialData panel (bottom left),
click the coordinate system (`global`), then double-click the elements to show.

Large datasets display more smoothly on the `gpu-l40s` partition.

### Atera

As of December 2026, `spatialdata-io` has no released Atera reader. It is in open pull requests
[#426](https://github.com/scverse/spatialdata-io/pull/426) and
[#444](https://github.com/scverse/spatialdata-io/pull/444). Until it ships, `to-spatialdata atera` uses
the Xenium reader, which opens 10x's **preview** Atera data (laid out like Xenium Onboard Analysis v4)
but not the final Atera Onboard Analysis format. Rebuilding the image after a `spatialdata-io` release
with the reader enables it, with no other change. In the meantime, R users can read Atera output with
Seurat's [`ReadAtera`](https://satijalab.org/seurat/reference/readatera).

## Prerequisites on ERIS Nucleus

- An **Apptainer image** bundling **TurboVNC + XFCE WM + napari**, staged at the path in the form.
  Inside the image, `napari` is on `PATH` and TurboVNC under `/opt/TurboVNC/bin`.
- The OnDemand **`vnc` template** enabled on the portal (needs `websockify`/noVNC).
- Apptainer available as a module (`Apptainer/1.4.2-1.el9`, falls back to `singularity/latest`).

The container binds `/data`, `/scratch`, `/PHShome`, and `/PHShome_actual`.

## Install

Copy this directory into `~/ondemand/dev/` (sandbox) or the admin apps root on the OnDemand host,
then launch **napari** from *Interactive Apps*. napari starts automatically; if closed, relaunch it
from a terminal (`xterm` is available).

## Notes

- The session runs only the `xfwm4` window manager (no `xfce4-panel`): a single full-screen app
  doesn't need a taskbar, and it sidesteps a gdk-pixbuf/PNG issue on this base image that crashes the
  panel.
- `cluster: "nucleus"` in `form.yml.erb` must match the cluster id in
  `/etc/ood/config/clusters.d/*.yml` on the portal host.
