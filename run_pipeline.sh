#!/usr/bin/env bash
set -euo pipefail

# variant-calling pipeline

# positional arguments
SHEET=${1:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
OUT=${2:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
LAST=${3:-publish}

# execution order
STAGES=(validate qc_raw trim align postprocess quantify merge analyze qc_report publish)


stage_validate() {
	echo "stage 0"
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
