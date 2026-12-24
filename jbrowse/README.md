# JBrowse 2 — ERIS Nucleus

Launches the [JBrowse 2](https://jbrowse.org/jb2/) desktop genome browser inside a VNC session on an
ERIS Nucleus compute node. It opens alignments, variants and signal tracks straight from `/data`, and
adds views IGV doesn't have: synteny, dotplot, circular, and breakpoint split views for structural
variants.

This is a **desktop GUI** app: it uses OnDemand's `vnc` Batch Connect template (TurboVNC + noVNC) and an
Apptainer image. We use JBrowse *Desktop* rather than JBrowse *Web* because the web version would need a
file server exposing lab data over HTTP.

## Form options

- **Partition / Number of cores / Memory / Number of hours**: job resources
- **Session file (optional)**: full path to a saved `.jbrowse` session to open. If it can't be read, a
  message says so and JBrowse opens its start screen.
- **JBrowse Apptainer image**: path to the `.sif` (default
  `/data/vazquez/ondemand/images/jbrowse/jbrowse.sif`)

## Opening your data

1. On the start screen, click **Open new genome**. The lab's GRCh38 is already indexed:
   ```
   /data/vazquez/isabl_data_lake/assemblies/gencode-ref-GRCh38-P14/GRCh38.primary_assembly.genome.fa
   /data/vazquez/isabl_data_lake/assemblies/gencode-ref-GRCh38-P14/GRCh38.primary_assembly.genome.fa.fai
   ```
2. Add tracks by file path. These need an index beside the file: BAM (`.bai`), CRAM (`.crai`), and
   bgzipped VCF (`.tbi`). bigWig, bigBed and `.hic` don't.
3. Save the session as a `.jbrowse` file to come back to it or share it. It records where the data
   files are, not the data, so whoever opens it needs access to the same paths.

## Build the image

The recipe is [`container/jbrowse.def`](container/jbrowse.def). Build it on a compute node; see "Building
the container images" in the top-level README.

```bash
apptainer build "$IMG/jbrowse/jbrowse-<ver>.sif" jbrowse/container/jbrowse.def
```

To update JBrowse, change `JB_VER` and `JB_SHA256` together. The digest is on the GitHub release page.

## Notes

- JBrowse normally offers to update itself on start. It can't update a read-only image, so the launcher
  sets `CI=1`, which makes JBrowse skip the check.
- The app's log is `jbrowse.log` in the session directory.
- No GPU partition is offered: the launcher turns Electron's GPU process off.
- `cluster: "nucleus"` in `form.yml.erb` must match the cluster id in `/etc/ood/config/clusters.d/*.yml`
  on the portal host.
