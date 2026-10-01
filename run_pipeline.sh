#!/usr/bin/env bash
set -euo pipefail

# variant-calling pipeline
HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

# positional arguments
SHEET=${1:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
OUT=${2:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
LAST=${3:-publish}

source "${HERE}/lib/common.sh"

# execution order - directory set up
STAGES=(validate qc_raw trim align postprocess quantify merge analyze qc_report publish)

# STAGE 0
source "${HERE}/stages/00_validate.sh"


# STAGE 1
source "${HERE}/stages/01_qc_raw.sh"

# STAGE 2
source "${HERE}/stages/02_trim.sh"

# STAGE 3
source "${HERE}/stages/03_align.sh"

# STAGE 4
source "${HERE}/stages/04_postprocess.sh"


# STAGE 5
source "${HERE}/stages/05_quantify.sh"

# STAGE 6
source "${HERE}/stages/06_merge.sh"

# STAGE 7
source "${HERE}/stages/07_analyze.sh"

# STAGE 8
stage_qc_report() {
    log "generating cohort QC report"

    multiqc \
        -q \
        -o "$REPORT" \
        "$QC" "$LOG" \
        2> "$LOG/multiqc.log"

    if [[ ! -s "$REPORT/multiqc_report.html" ]]; then
        log "ERROR: MultiQC produced no report"
        return 1
    fi

    log "cohort QC report complete"
}


# STAGE 9
stage_publish() {
    local filtered_vcf variants_tsv manifest script_dir

    filtered_vcf="$COHORT/cohort.filtered.vcf.gz"
    variants_tsv="$RESULTS/variants.tsv"
    manifest="$RESULTS/manifest.json"
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    log "publishing final results"

    # write a tidy table from the filtered cohort VCF
    {
        printf 'CHROM\tPOS\tREF\tALT\tQUAL\tFILTER\n'
        bcftools query \
            -f '%CHROM\t%POS\t%REF\t%ALT\t%QUAL\t%FILTER\n' \
            "$filtered_vcf"
    } > "$variants_tsv"

    if [[ ! -s "$variants_tsv" ]]; then
        log "ERROR: variant TSV was not produced"
        return 1
    fi

    # write the run manifest using the supplied helper
    bash "$script_dir/lib/write_manifest.sh" \
        "$manifest" \
        "$SHEET" \
        "$REF" \
        "$REGION"

    if [[ ! -s "$manifest" ]]; then
        log "ERROR: manifest was not produced"
        return 1
    fi

    log "results in ${RESULTS}:"
    ls -1 "$RESULTS" >&2
}



# Run stages in order and stop at LAST
for stage in "${STAGES[@]}"; do
    "stage_${stage}"

    [[ "$stage" == "$LAST" ]] && break
done
