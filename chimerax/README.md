# ChimeraX — ERIS Nucleus

Launches [UCSF ChimeraX](https://www.cgl.ucsf.edu/chimerax/) inside a VNC session on an ERIS Nucleus
compute node, to view and analyze molecular structures, AlphaFold models and cryo-EM maps.

This is a **desktop GUI** app: it uses OnDemand's `vnc` Batch Connect template (TurboVNC + noVNC) and an
Apptainer image.

## Before you use it

- **Non-commercial research only.** Read the
  [ChimeraX licence](https://www.cgl.ucsf.edu/chimerax/docs/license.html). Commercial use needs a separate
  agreement with UCSF.
- **Don't pass the image on.** The licence doesn't allow giving the software to third parties. The
  shared image is readable by the lab group only; keep it that way. Send
  anyone outside the lab to the ChimeraX website.
- **UCSF doesn't support this setup.** Its
  [system requirements](https://www.cgl.ucsf.edu/chimerax/system_requirements.html) exclude VNC and
  VirtualGL. If you hit a display problem, reproduce it on your own computer before reporting it to them.

## Form options

- **Partition / Number of cores / Memory / Number of hours**: job resources
- **Number of GPUs**: used only on `gpu-l40s`, where one is enough for display
- **ChimeraX Apptainer image**: path to the `.sif` (default
  `/data/vazquez/ondemand/images/chimerax/chimerax.sif`)

**When to pick `gpu-l40s`:** for large complexes, big cryo-EM maps, or if rotating the model feels slow.
Otherwise use a CPU partition, which draws in software (Mesa llvmpipe).
Cartoons rotate smoothly there; showing every atom as spheres takes about a second per frame. To see which one a session is
using, run `graphics driver` in the ChimeraX command line.

## Lighting without a GPU

ChimeraX turns on soft shadows when you open a structure with five or more chains. Without a GPU the first
frame then takes most of a minute (49 s for PDB 1TUP) and ChimeraX looks frozen. So on CPU nodes
[`template/cpu_lighting.py`](template/cpu_lighting.py) switches to simple lighting as such a structure
opens, and says so in the log. Lighting you choose yourself, or that is saved in a session file, is left
alone. For the shadows, run `lighting soft`, or use `gpu-l40s`.

## Build the image

The recipe is [`container/chimerax.def`](container/chimerax.def). It doesn't download ChimeraX, because
each licensee accepts the licence with UCSF. Download the **Ubuntu 24.04** package from the
[download page](https://www.cgl.ucsf.edu/chimerax/download.html), then on a compute node:

```bash
apptainer build --build-arg deb=/path/to/ucsf-chimerax_1.13ubuntu24.04_amd64.deb \
  "$IMG/chimerax/chimerax-1.13.sif" chimerax/container/chimerax.def
```

For another version, also pass `--build-arg sha256=<digest>`. UCSF lists the digests in
<https://www.cgl.ucsf.edu/chimerax/data/release-info/production.json>.

## Notes

- `icon.png` is our own drawing: the official logo is covered by the ChimeraX licence.
- `cluster: "nucleus"` in `form.yml.erb` must match the cluster id in `/etc/ood/config/clusters.d/*.yml`
  on the portal host.
