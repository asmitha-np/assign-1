#!/usr/bin/env bash
set -euo pipefail

# variant-calling pipeline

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
