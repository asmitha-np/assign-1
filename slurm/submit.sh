#!/usr/bin/env bash

set -euo pipefail

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd "$HERE"

source conf/slurm.env

RANGE=${1:-}

# Slurm will not create this directory automatically.
mkdir -p logs

ARRAY_ARGS=()
[[ -z "$RANGE" ]] || ARRAY_ARGS=(--array="$RANGE")

# Submit the per-sample array and capture its job ID.
ARRAY_ID=$(sbatch --parsable \
    -p "$PARTITION" \
    -A "$ACCOUNT" \
    "${ARRAY_ARGS[@]}" \
    01_persample.sbatch)

echo "array   ${ARRAY_ID}"

# Run the cohort job only if every array task succeeds.
COHORT_ID=$(sbatch --parsable \
    -p "$PARTITION" \
    -A "$ACCOUNT" \
    --dependency=afterok:"${ARRAY_ID}" \
    --kill-on-invalid-dep=yes \
    02_cohort.sbatch)

echo "cohort  ${COHORT_ID}   (waits for ${ARRAY_ID})"
echo
echo "watch:   squeue -u \$USER"
echo "measure: seff ${ARRAY_ID}_1 ; seff ${COHORT_ID}"
