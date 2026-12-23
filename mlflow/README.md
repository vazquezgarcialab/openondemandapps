# MLflow — ERIS Nucleus

Launches an [MLflow](https://mlflow.org/) Tracking server on an ERIS Nucleus compute node, opened in the
browser via the OnDemand "Connect" button. Browse experiments, runs, parameters, metrics, and artifacts
from an MLflow tracking directory.

## Form options

- **Partition** — ERIS Nucleus SLURM partition (`normal`, `bigmem`, `long`, `short`, `interactive`)
- **Number of cores / Memory / Number of hours** — job resources (the tracking server is light)
- **Tracking directory (mlruns)** — full path to your MLflow tracking directory (the `mlruns` dir a
  training run writes). Defaults to a small shared example so you can try the app immediately.
- **MLflow binary** — path to the `mlflow` executable (a conda env), or `mlflow` on PATH

## Prerequisites on ERIS Nucleus

- An `mlflow` install. The form defaults to a shared conda env
  (`…/miniforge3/envs/mlflow_env/bin/mlflow`); point it at your own env if you prefer.

## How it works

Launched with `mlflow server --backend-store-uri file:<dir> --static-prefix /node/<host>/<port>` and
served through OnDemand's `/node` reverse proxy. MLflow's `--static-prefix` makes the UI's asset and API
URLs resolve under the proxy subpath (the `/node` proxy does not strip the prefix), analogous to
TensorBoard's `--path_prefix`. (`basic` Batch Connect template.)

Point a training script at the same directory to populate it, e.g.:

```python
import mlflow
mlflow.set_tracking_uri("file:/path/to/mlruns")   # same dir as the form field
with mlflow.start_run():
    mlflow.log_param("lr", 0.01)
    mlflow.log_metric("loss", 0.1)
```

## Notes

- A **file-based** backend store shows runs/metrics/artifacts. MLflow 3.x puts the file store in
  "maintenance mode" and refuses to start on it unless `MLFLOW_ALLOW_FILE_STORE=true` — the launcher sets
  this for you. The **model registry** and newest features need a **database** backend: put a
  `sqlite:///…/mlflow.db` URI in the *Tracking directory* field (the launcher passes any `scheme://…`
  value through to `--backend-store-uri` unchanged).
- **Database stores need a migration after an MLflow upgrade.** Back up the database, stop anything using
  it, then run `mlflow db upgrade sqlite:////path/to/mlflow.db` with the new version. File-based
  directories need nothing.
- MLflow itself has no login here. The OnDemand login covers the portal route, but the server listens on
  the compute node's network port, so anyone who can reach that node and port can use it. Keep `mlflow`
  up to date: versions before 3.17.0 allow remote code execution on a server like this
  (GHSA-26p8-2jq9-3vq9).
- `cluster: "nucleus"` in `form.yml` must match the cluster id in
  `/etc/ood/config/clusters.d/*.yml` on the portal host.
