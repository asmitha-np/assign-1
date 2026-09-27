#!/usr/bin/env bash
set -euo pipefail

# variant-calling pipeline

# positional arguments
SHEET=${1:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
OUT=${2:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
LAST=${3:-publish}

# execution order
STAGES=(validate qc_raw trim align postprocess quantify merge analyze qc_report publish)

log() {
    printf '%s\n' "$*" >&2
}


stage_validate() {
    local id cond rep lt r1 r2
    local problems=0

    log "validating samplesheet: $SHEET"

    if [[ ! -s "$SHEET" ]]; then
        log "ERROR: samplesheet missing or empty: $SHEET"
        problems=$((problems + 1))
    else
        while IFS=, read -r id cond rep lt r1 r2; do

            # R1 should not be empty
            if [[ ! -s "$r1" ]]; then
                log "ERROR: $id: R1 missing or empty: $r1"
                problems=$((problems + 1))

            # If R1 exists, verify that the gzip file is intact
            elif ! gzip -t "$r1" 2>/dev/null; then
                log "ERROR: $id: R1 is not a valid gzip file: $r1"
                problems=$((problems + 1))
            fi

            # R2 is required only for paired-end
            if [[ "$lt" == "paired" ]]; then
                if [[ -z "$r2" ]]; then
                    log "ERROR: $id: paired library is missing R2"
                    problems=$((problems + 1))
                elif [[ ! -s "$r2" ]]; then
                    log "ERROR: $id: R2 missing or empty: $r2"
                    problems=$((problems + 1))
                elif ! gzip -t "$r2" 2>/dev/null; then
                    log "ERROR: $id: R2 is not a valid gzip file: $r2"
                    problems=$((problems + 1))
                fi
            fi

        done < <(tail -n +2 "$SHEET")
	
	 # Check for duplicate sample IDs
        local duplicates
        duplicates=$(awk -F, 'NR > 1 {print $1}' "$SHEET" | sort | uniq -d)

        if [[ -n "$duplicates" ]]; then
            log "Error: duplicate sample_id: $duplicates"
            problems=$((problems + 1))
        fi
    fi

    if (( problems > 0 )); then
        log "Error: validation failed with $problems problem(s)"
        return 1
    fi

    log "validation passed"
}


stage_qc_raw() {
	echo "stage 1 - FastQC"
}

stage_trim() {
	echo "stage 2 - fastp"
}

stage_align() {
	echo "stage 3 - BWA-MEM"	
}

stage_postprocess() {
	echo "stage 4 - samtools, GATK"
}

stage_quantify() {
	echo "stage 5 - GATK HaplotypeCaller"
}

stage_merge() {
	echo "stage 6 - GATK GenomicsDBImport+GenotypeGVCFs"
}

stage_analyze() {
	echo "stage 7 - GATK VariantFiltration"
}

stage_qc_report() {
	echo "stage 8 - MultiQC"
}

stage_publish() {
	echo "stage 9 - bash"
}


# Run stages in order and stop at LAST
for stage in "${STAGES[@]}"; do
    "stage_${stage}"

    [[ "$stage" == "$LAST" ]] && break
done
