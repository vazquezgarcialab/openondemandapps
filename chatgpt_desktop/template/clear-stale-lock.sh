#!/usr/bin/env bash

# A session that is deleted or times out leaves the app's single-instance lock
# behind, naming the old node, and the app may then refuse to start elsewhere.
# Clear it, but only when squeue confirms no other session of this app is active.
# submit.yml.erb runs this on the host, before the container: the container has no
# squeue, and OOD runs before.sh inside it.
clear_stale_lock() {
  local dir="${HOME}/.config/chatgpt-desktop/config/Codex" jobs
  [[ -L "${dir}/SingletonLock" ]] || return 0
  if [[ -z "${SLURM_JOB_ID}" ]] ||
     ! jobs="$(squeue -h -u "${USER}" -t RUNNING,COMPLETING,CONFIGURING,SUSPENDED -o '%A %j' 2>/dev/null)" ||
     ! grep -q "^${SLURM_JOB_ID} " <<< "${jobs}"; then
    echo "Could not check for other ChatGPT sessions; leaving the app lock in place"
  elif grep -v "^${SLURM_JOB_ID} " <<< "${jobs}" | grep -q 'chatgpt_desktop$'; then
    echo "Another ChatGPT session is active; leaving the app lock in place"
  else
    echo "Clearing a leftover app lock: $(readlink "${dir}/SingletonLock")"
    rm -f "${dir}/SingletonLock" "${dir}/SingletonCookie" "${dir}/SingletonSocket"
  fi
}
clear_stale_lock
