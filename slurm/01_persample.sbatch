#!/bin/bash
#SBATCH --job-name=w3-persample
#SBATCH --array=1-8
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=00:20:00
#SBATCH --output=logs/persample_%A_%a.out
#SBATCH --export=NONE

#-----------------------------------------------------------------------------
# Stages 0-5 for ONE sample.
#
# There is no bioinformatics in this file. It decides WHICH sample runs and
# with what resources; the pipeline decides what to do to it.
#
# These are initial resource requests. Final resource choices will be based on
# measurements from Explorer and documented in RESOURCES.md.
#-----------------------------------------------------------------------------
set -euo pipefail

# SLURM_SUBMIT_DIR is the directory from which sbatch was submitted.
# submit.sh will ensure that jobs are submitted from slurm/.
if [[ ! -s "${SLURM_SUBMIT_DIR}/conf/slurm.env" ]]; then
    printf 'no conf/slurm.env in %s\n' "${SLURM_SUBMIT_DIR}" >&2
    printf 'submit from the slurm/ directory, or use: bash submit.sh\n' >&2
    exit 78
fi

source "${SLURM_SUBMIT_DIR}/conf/slurm.env"

# Pass the CPUs allocated by Slurm to the pipeline.
export THREADS="${SLURM_CPUS_PER_TASK}"
export REF REGION

# Use job-specific node-local temporary storage.
export TMPDIR="/tmp/${SLURM_JOB_ID}"
mkdir -p "${TMPDIR}"
trap 'rm -rf "${TMPDIR}"' EXIT

# One array task corresponds to one samplesheet row after the header.
SAMPLE=$(awk -F, -v n="${SLURM_ARRAY_TASK_ID}" \
    'NR == n + 1 { print $1 }' "${SHEET}")

# Refuse an array task that does not correspond to a samplesheet row.
[[ -n "${SAMPLE}" ]] || {
    echo "task ${SLURM_ARRAY_TASK_ID}: no row ${SLURM_ARRAY_TASK_ID} in ${SHEET}" >&2
    exit 64
}

echo "task ${SLURM_ARRAY_TASK_ID} on $(hostname): ${SAMPLE}, ${SLURM_CPUS_PER_TASK} cores"

apptainer exec --cleanenv \
    --bind /courses/BINF6610.202710,/scratch/${USER} \
    --env THREADS="${THREADS}" \
    --env TMPDIR="${TMPDIR}" \
    --env SLURM_JOB_ID="${SLURM_JOB_ID}" \
    --env SLURM_CPUS_PER_TASK="${SLURM_CPUS_PER_TASK}" \
    --env REF="${REF}" \
    --env REGION="${REGION}" \
    "${SIF}" \
    bash "${PIPELINE_DIR}/run_sample.sh" \
    "${SHEET}" \
    "${RUN_ROOT}/run" \
    "${SAMPLE}" \
    quantify
