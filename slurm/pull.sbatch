#!/bin/bash
#SBATCH --job-name=w3-pull
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=00:30:00
#SBATCH --output=logs/pull_%j.out

set -euo pipefail

export APPTAINER_CACHEDIR="/scratch/${USER}/apptainer-cache"

mkdir -p "${APPTAINER_CACHEDIR}"
mkdir -p "/scratch/${USER}/containers"

apptainer pull "/scratch/${USER}/containers/variant-call.sif" \
    "docker://npa72/variant-call@sha256:945a3fb1aefc1bcdd577b1e2798c21e56149c10cf4b4eda771c49a8dddd951be"
