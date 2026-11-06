#!/usr/bin/env bash
#-----------------------------------------------------------------------------
# write_manifest.sh — the receipt your pipeline writes when it finishes.
#
#   bash write_manifest.sh <manifest.json> <samplesheet> <reference> [region]
#
# Put this file in your pipeline's repository (lib/ is a good place) and call it
# as the last thing stage 9 does:
#
#   bash "${HERE}/lib/write_manifest.sh" "${RES}/manifest.json" "${SHEET}" "${REF}" "${REGION}"
#
# It records what produced the results, so that somebody holding only the
# results can find out which code, which data, which machine and which software
# made them:
#
#   git_sha        the commit your pipeline's code was on; "-dirty" means you had
#                  edited a tracked file since that commit; "unknown" means the
#                  code is not in a git repository at all
#   host, slurm_*  the machine, and the Slurm job if it ran as one ("none" if not)
#   container      the .sif it ran inside, if it ran inside one ("none" if not)
#   tools          the version each tool reports about itself, for every course
#                  tool that is on PATH when the manifest is written
#
# Every week's acceptance test reads some of these fields, so use this script as
# it is. Nothing in it needs changing from week to week.
#-----------------------------------------------------------------------------
set -euo pipefail

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 3) )); then
    printf 'write_manifest.sh: bash >= 4.3 required, found %s\n' "${BASH_VERSION}" >&2; exit 70
fi
[[ $# -ge 3 ]] || { printf 'usage: bash write_manifest.sh <manifest.json> <samplesheet> <reference> [region]\n' >&2; exit 64; }

OUT=$1 SHEET=$2 REFERENCE=$3 REGION=${4:-}
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# A JSON string: backslashes and double quotes escaped, nothing else to worry
# about for paths and version numbers.
js() { local s=${1//\\/\\\\}; s=${s//\"/\\\"}; printf '"%s"' "${s}"; }

# The commit of the repository this script lives in -- which is your pipeline's
# repository, wherever the job happens to be running from.
git_sha() {
    command -v git >/dev/null 2>&1 || { echo unknown; return; }
    local sha
    sha=$(git -C "${HERE}" rev-parse HEAD 2>/dev/null) || { echo unknown; return; }
    if [[ -n "$(git -C "${HERE}" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
        echo "${sha}-dirty"
    else
        echo "${sha}"
    fi
}

# name <TAB> how to ask it for its version
TOOLS=(
    "bwa|bwa 2>&1 | awk '/^Version/ { print \$2 }'"
    "samtools|samtools --version 2>/dev/null | awk 'NR == 1 { print \$2 }'"
    "bcftools|bcftools --version 2>/dev/null | awk 'NR == 1 { print \$2 }'"
    "gatk|gatk --version 2>&1 | awk '/Toolkit/ { sub(/^v/, \"\", \$NF); print \$NF }'"
    "fastqc|fastqc --version 2>/dev/null | awk '{ sub(/^v/, \"\", \$2); print \$2 }'"
    "fastp|fastp --version 2>&1 | awk '{ print \$2 }'"
    "multiqc|multiqc --version 2>/dev/null | awk '{ print \$NF }'"
    "hisat2|hisat2 --version 2>/dev/null | awk 'NR == 1 { for (i = 1; i < NF; i++) if (\$i == \"version\") print \$(i + 1) }'"
    "featureCounts|featureCounts -v 2>&1 | awk '/featureCounts v/ { sub(/^v/, \"\", \$2); print \$2 }'"
)

tools_json() {
    local entry name cmd ver first=1
    printf '{'
    for entry in "${TOOLS[@]}"; do
        name=${entry%%|*}; cmd=${entry#*|}
        command -v "${name}" >/dev/null 2>&1 || continue
        ver=$(eval "${cmd}" | head -1)
        (( first )) || printf ','
        printf '\n    %s: %s' "$(js "${name}")" "$(js "${ver:-unknown}")"
        first=0
    done
    (( first )) || printf '\n  '
    printf '}'
}

mkdir -p -- "$(dirname -- "${OUT}")"
{
    printf '{\n'
    printf '  "run_finished": %s,\n' "$(js "$(date -u +%Y-%m-%dT%H:%M:%SZ)")"
    printf '  "samplesheet": %s,\n'  "$(js "${SHEET}")"
    printf '  "reference": %s,\n'    "$(js "${REFERENCE}")"
    printf '  "region": %s,\n'       "$(js "${REGION:-none}")"
    printf '  "git_sha": %s,\n'      "$(js "$(git_sha)")"
    printf '  "host": %s,\n'         "$(js "$(hostname)")"
    printf '  "slurm_job_id": %s,\n' "$(js "${SLURM_JOB_ID:-none}")"
    printf '  "slurm_cpus": %s,\n'   "$(js "${SLURM_CPUS_PER_TASK:-none}")"
    printf '  "batch_job_id": %s,\n' "$(js "${AWS_BATCH_JOB_ID:-none}")"
    printf '  "batch_queue": %s,\n' "$(js "${AWS_BATCH_JQ_NAME:-none}")"
    printf '  "batch_compute_environment": %s,\n' "$(js "${AWS_BATCH_CE_NAME:-none}")"
    printf '  "container": %s,\n'    "$(js "${APPTAINER_CONTAINER:-none}")"
    printf '  "tools": %s\n'         "$(tools_json)"
    printf '}\n'
} > "${OUT}.tmp" && mv -- "${OUT}.tmp" "${OUT}"
