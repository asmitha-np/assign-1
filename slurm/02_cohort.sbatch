#!/bin/bash
#SBATCH --job-name=w3-cohort
#SBATCH --cpus-per-task=2
#SBATCH --mem=4G
#SBATCH --time=01:00:00
#SBATCH --output=logs/cohort_%j.out
#SBATCH --export=NONE

set -euo pipefail

if [[ ! -s "${SLURM_SUBMIT_DIR}/conf/slurm.env" ]]; then
    printf 'no conf/slurm.env in %s\n' "${SLURM_SUBMIT_DIR}" >&2
    printf 'submit from the slurm/ directory, or use: bash submit.sh\n' >&2
    exit 78
fi

source "${SLURM_SUBMIT_DIR}/conf/slurm.env"

export THREADS="${SLURM_CPUS_PER_TASK}"
export REF REGION

export TMPDIR="/tmp/${SLURM_JOB_ID}"
mkdir -p "${TMPDIR}"
trap 'rm -rf "${TMPDIR}"' EXIT

echo "cohort on $(hostname), ${SLURM_CPUS_PER_TASK} cores"

apptainer exec --cleanenv \
    --bind /courses/BINF6610.202710,/scratch/${USER} \
    --env THREADS="${THREADS}" \
    --env TMPDIR="${TMPDIR}" \
    --env SLURM_JOB_ID="${SLURM_JOB_ID}" \
    --env SLURM_CPUS_PER_TASK="${SLURM_CPUS_PER_TASK}" \
    --env REF="${REF}" \
    --env REGION="${REGION}" \
    "${SIF}" \
    bash "${PIPELINE_DIR}/run_pipeline.sh" \
    "${SHEET}" \
    "${RUN_ROOT}/run" \
    publish merge
