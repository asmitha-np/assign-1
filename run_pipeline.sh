#!/usr/bin/env bash
set -euo pipefail

# variant-calling pipeline

# positional arguments
SHEET=${1:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
OUT=${2:?usage: run_pipeline.sh <samplesheet.csv> <outdir> [last-stage]}
LAST=${3:-publish}

# load pipeline configuration
CONFIG="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/conf/pipeline.env"

if [[ ! -f "$CONFIG" ]]; then
    printf 'ERROR: configuration file not found: %s\n' "$CONFIG" >&2
    exit 1
fi

source "$CONFIG"


# location configuration
QC="${OUT}/qc_raw"
TRIM="${OUT}/trim"
ALIGN="${OUT}/align"
GVCF="${OUT}/gvcf"
COHORT="${OUT}/cohort"
REPORT="${OUT}/report"
RESULTS="${OUT}/results"
LOG="${OUT}/logs"

mkdir -p "$QC" "$TRIM" "$ALIGN" "$GVCF" "$COHORT" "$REPORT" "$RESULTS" "$LOG"


# execution order
STAGES=(validate qc_raw trim align postprocess quantify merge analyze qc_report publish)

log() {
    printf '%s\n' "$*" >&2
}

# STAGE 0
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


# STAGE 1
stage_qc_raw() {
    local id cond rep lt r1 r2

    log "running raw-read QC"

    while IFS=, read -r id cond rep lt r1 r2; do
        log "$id: running FastQC on R1"

        fastqc \
            -o "$QC" \
            "$r1" \
	    2> "$LOG/${id}_fastqc.log"
	local r1_base
	r1_base=$(basename "$r1" .fastq.gz)

	if [[ ! -s "$QC/${r1_base}_fastqc.zip" ]]; then
   	   log "ERROR: $id: FastQC produced no report for R1"
   	   return 1
	fi

        if [[ "$lt" == "paired" ]]; then
            log "$id: running FastQC on R2"

            fastqc \
                -o "$QC" \
                "$r2" \
		2>> "$LOG/${id}_fastqc.log"

	    local r2_base
    	    r2_base=$(basename "$r2" .fastq.gz)

    	    if [[ ! -s "$QC/${r2_base}_fastqc.zip" ]]; then
        	log "ERROR: $id: FastQC produced no report for R2"
        	return 1
    	    fi
	fi
        
    done < <(tail -n +2 "$SHEET")

    log "raw-reads QC complete"
}

# STAGE 2
stage_trim() {
    local id cond rep lt r1 r2
    local r1_out r2_out lines

    log "running adapter and quality trimming"

    while IFS=, read -r id cond rep lt r1 r2; do

        r1_out="$TRIM/${id}_R1.fastq.gz"

        if [[ "$lt" == "paired" ]]; then
            r2_out="$TRIM/${id}_R2.fastq.gz"

            log "$id: trimming paired-end reads"

            fastp \
                -i "$r1" \
                -I "$r2" \
                -o "$r1_out" \
                -O "$r2_out" \
                -j "$LOG/${id}_fastp.json" \
                -h "$LOG/${id}_fastp.html" \
                2> "$LOG/${id}_fastp.log"

            if [[ ! -s "$r2_out" ]]; then
                log "ERROR: $id: no trimmed R2 output produced"
                return 1
            fi

        else
            log "$id: trimming single-end reads"

            fastp \
                -i "$r1" \
                -o "$r1_out" \
                -j "$LOG/${id}_fastp.json" \
                -h "$LOG/${id}_fastp.html" \
                2> "$LOG/${id}_fastp.log"
        fi

        if [[ ! -s "$r1_out" ]]; then
            log "ERROR: $id: no trimmed R1 output produced"
            return 1
        fi

        lines=$(gzip -dc "$r1_out" | wc -l)

        if (( lines == 0 )); then
            log "ERROR: $id: no reads survived trimming"
            return 1
        fi

        log "$id: trimming complete - $((lines / 4)) reads survived"

    done < <(tail -n +2 "$SHEET")

    log "trimming complete"
}


# STAGE 3
stage_align() {
    local id cond rep lt r1 r2
    local trim_r1 trim_r2 sam_out read_group

    log "running BWA-MEM alignment"

    while IFS=, read -r id cond rep lt r1 r2; do

        trim_r1="$TRIM/${id}_R1.fastq.gz"
        sam_out="$ALIGN/${id}.sam"

        read_group="@RG\tID:${id}\tSM:${id}"

        if [[ "$lt" == "paired" ]]; then
            trim_r2="$TRIM/${id}_R2.fastq.gz"

            log "$id: aligning paired-end reads"

            bwa mem \
                -R "$read_group" \
                "$REF" \
                "$trim_r1" \
                "$trim_r2" \
                > "$sam_out" \
                2> "$LOG/${id}_bwa.log"

        else
            log "$id: aligning single-end reads"

            bwa mem \
                -R "$read_group" \
                "$REF" \
                "$trim_r1" \
                > "$sam_out" \
                2> "$LOG/${id}_bwa.log"
        fi

        if [[ ! -s "$sam_out" ]]; then
            log "ERROR: $id: BWA-MEM produced no alignment file"
            return 1
        fi

	local records
	records=$(samtools view -c "$sam_out")

	if (( records == 0 )); then
    	    log "ERROR: $id: BWA-MEM produced no alignment records"
    	    return 1
	fi

	log "$id: alignment complete - $records alignment records"

    done < <(tail -n +2 "$SHEET")

    log "alignment complete"
}


# STAGE 4
stage_postprocess() {
    local id cond rep lt r1 r2
    local sam_in sorted_bam dedup_bam metrics bai

    log "running alignment post-processing"

    while IFS=, read -r id cond rep lt r1 r2; do

        sam_in="$ALIGN/${id}.sam"
        sorted_bam="$ALIGN/${id}.sorted.bam"
        dedup_bam="$ALIGN/${id}.dedup.bam"
        metrics="$LOG/${id}_dup_metrics.txt"
        bai="${dedup_bam}.bai"

        # sort 
        log "$id: sorting alignment"

        samtools sort \
            -o "$sorted_bam" \
            "$sam_in" \
            2> "$LOG/${id}_sort.log"

        if [[ ! -s "$sorted_bam" ]]; then
            log "ERROR: $id: samtools sort produced no BAM file"
            return 1
        fi

        # mark duplicate reads
        log "$id: marking duplicates"

        gatk MarkDuplicates \
            -I "$sorted_bam" \
            -O "$dedup_bam" \
            -M "$metrics" \
            2> "$LOG/${id}_markduplicates.log"

        if [[ ! -s "$dedup_bam" ]]; then
            log "ERROR: $id: GATK MarkDuplicates produced no BAM file"
            return 1
        fi

        if [[ ! -s "$metrics" ]]; then
            log "ERROR: $id: GATK MarkDuplicates produced no metrics file"
            return 1
        fi

        # index the final duplicate-marked BAM
        log "$id: indexing duplicate-marked BAM"

        samtools index \
            "$dedup_bam" \
            2> "$LOG/${id}_index.log"

        if [[ ! -s "$bai" ]]; then
            log "ERROR: $id: samtools index produced no BAM index"
            return 1
        fi

        # alignment summary for QC
        samtools flagstat \
            "$dedup_bam" \
            > "$LOG/${id}_flagstat.txt"

        if [[ ! -s "$LOG/${id}_flagstat.txt" ]]; then
            log "ERROR: $id: samtools flagstat produced no report"
            return 1
        fi

        log "$id: post-processing complete"

    done < <(tail -n +2 "$SHEET")

    log "alignment post-processing complete"
}


# STAGE 5
stage_quantify() {
    local id cond rep lt r1 r2
    local bam_in gvcf_out

    log "running GATK HaplotypeCaller"

    while IFS=, read -r id cond rep lt r1 r2; do

        bam_in="$ALIGN/${id}.dedup.bam"
        gvcf_out="$GVCF/${id}.g.vcf.gz"

        log "$id: calling variants in GVCF mode"

        gatk HaplotypeCaller \
            -R "$REF" \
            -I "$bam_in" \
            -O "$gvcf_out" \
	    -L "$REGION" \
            -ERC GVCF \
            2> "$LOG/${id}_haplotypecaller.log"

        if [[ ! -s "$gvcf_out" ]]; then
            log "ERROR: $id: HaplotypeCaller produced no GVCF"
            return 1
        fi

        if [[ ! -s "${gvcf_out}.tbi" ]]; then
            log "ERROR: $id: HaplotypeCaller produced no GVCF index"
            return 1
        fi

        log "$id: GVCF complete"

    done < <(tail -n +2 "$SHEET")

    log "GVCF calling complete"
}


# STAGE 6
stage_merge() {
    local id cond rep lt r1 r2
    local sample_map workspace cohort_vcf

    sample_map="$COHORT/sample_map.txt"
    workspace="$COHORT/genomicsdb"
    cohort_vcf="$COHORT/cohort.vcf.gz"

    log "running joint genotyping"

    # build sample-to-GVCF map from the samplesheet
    : > "$sample_map"

    while IFS=, read -r id cond rep lt r1 r2; do
        printf '%s\t%s\n' "$id" "$GVCF/${id}.g.vcf.gz" >> "$sample_map"
    done < <(tail -n +2 "$SHEET")

    if [[ ! -s "$sample_map" ]]; then
        log "ERROR: sample map is empty"
        return 1
    fi

    # remove an old workspace before creating a new one
    rm -rf "$workspace"

    log "importing sample GVCFs into GenomicsDB"

    gatk GenomicsDBImport \
        --sample-name-map "$sample_map" \
        --genomicsdb-workspace-path "$workspace" \
        -L "$REGION" \
        2> "$LOG/genomicsdbimport.log"

    if [[ ! -d "$workspace" ]]; then
        log "ERROR: GenomicsDBImport produced no workspace"
        return 1
    fi

    log "jointly genotyping cohort"

    gatk GenotypeGVCFs \
        -R "$REF" \
        -V "gendb://$workspace" \
        -O "$cohort_vcf" \
        -L "$REGION" \
        2> "$LOG/genotypegvcfs.log"

    if [[ ! -s "$cohort_vcf" ]]; then
        log "ERROR: GenotypeGVCFs produced no cohort VCF"
        return 1
    fi

    if [[ ! -s "${cohort_vcf}.tbi" ]]; then
        log "ERROR: GenotypeGVCFs produced no cohort VCF index"
        return 1
    fi

    log "joint genotyping complete"
}


# STAGE 7
stage_analyze() {
    local cohort_vcf filtered_vcf

    cohort_vcf="$COHORT/cohort.vcf.gz"
    filtered_vcf="$COHORT/cohort.filtered.vcf.gz"

    log "running hard filtering"

    gatk VariantFiltration \
        -R "$REF" \
        -V "$cohort_vcf" \
        -O "$filtered_vcf" \
        --filter-expression "QD < 2.0" \
        --filter-name "LowQD" \
        2> "$LOG/variantfiltration.log"

    if [[ ! -s "$filtered_vcf" ]]; then
        log "ERROR: VariantFiltration produced no filtered VCF"
        return 1
    fi

    if [[ ! -s "${filtered_vcf}.tbi" ]]; then
        log "ERROR: VariantFiltration produced no filtered VCF index"
        return 1
    fi

    log "hard filtering complete"
}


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
