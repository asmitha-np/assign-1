import csv
import os
import re

# Check for unsupported configuration keys
KNOWN = {"samplesheet", "ref", "region", "outdir",
         "platform", "executor", "containers"}

unknown = sorted(set(config) - KNOWN)
if unknown:
    raise ValueError(f"unknown config key(s): {', '.join(unknown)}")

PIPELINE = {"name": "variant-call", "version": "1.0.0"}

OUT = config["outdir"]
BIN = os.path.join(workflow.basedir, "bin")

IMAGES = {
    name: f"docker://{image}"
    for name, image in config["containers"].items()
}

REF = config["ref"]
REF_FAI = REF + ".fai"
REF_BWA = [REF + ext for ext in (".amb", ".ann", ".bwt", ".pac", ".sa")]
REF_DICT = os.path.splitext(REF)[0] + ".dict"

SHEET = config["samplesheet"]

with open(SHEET) as fh:
    ROWS = list(csv.DictReader(fh))

SAMPLES = [row["sample_id"] for row in ROWS]
PAIRED = [row["sample_id"] for row in ROWS if row["library_type"] == "paired"]
SINGLE = [row["sample_id"] for row in ROWS if row["library_type"] == "single"]

def resolve(path):
    return path if os.path.isabs(path) else os.path.join(os.path.dirname(SHEET), path)

READS = {
    row["sample_id"]: [resolve(row["r1_fastq"])]
    + ([resolve(row["r2_fastq"])] if row["library_type"] == "paired" else [])
    for row in ROWS
}

def one_of(names):
    return "|".join(map(re.escape, names)) if names else "(?!)"


rule all:
    input:
        f"{OUT}/cohort.filtered.vcf.gz",
        f"{OUT}/variants.tsv",
        f"{OUT}/multiqc_report.html",
        f"{OUT}/samples.tsv",
        f"{OUT}/manifest.json",

# Stage 0: Validate the samplesheet and input files
rule validate:
    input:
        sheet=SHEET,
        reads=[read for sample in SAMPLES for read in READS[sample]],
        ref=REF,
        fai=REF_FAI,
        bwa=REF_BWA,
        dict=REF_DICT
    output:
        "work/validate/samplesheet.csv"
    log:
        "logs/validate.log"
    container:
        IMAGES["tools"]
    shell:
        """
        (bash {BIN}/validate_samplesheet.sh {input.sheet} {input.ref} &&
         cp {input.sheet} {output}) 2> {log}
        """

# Stage 1: Raw read quality control
rule fastqc:
    input:
        checked=rules.validate.output,
        reads=lambda wc: READS[wc.sample]
    output:
        zip="work/fastqc/{sample}.done"
    log:
        "logs/fastqc/{sample}.log"
    threads: 2
    container:
        IMAGES["fastqc"]
    shell:
        """
        mkdir -p work/fastqc
        fastqc --threads {threads} --outdir work/fastqc {input.reads} > {log} 2>&1
        touch {output.zip}
        """

# Stage 2a: Trim paired-end reads
rule fastp_paired:
    input:
        checked=rules.validate.output,
        r1=lambda wc: READS[wc.sample][0],
        r2=lambda wc: READS[wc.sample][1]
    output:
        r1="work/trim/{sample}_R1.trim.fastq.gz",
        r2="work/trim/{sample}_R2.trim.fastq.gz",
        json="work/trim/{sample}.fastp.json",
        html="work/trim/{sample}.fastp.html"
    log:
        "logs/fastp/{sample}.log"
    wildcard_constraints:
        sample=one_of(PAIRED)
    threads: 2
    container:
        IMAGES["fastp"]
    shell:
        """
        fastp \
            -i {input.r1} \
            -I {input.r2} \
            -o {output.r1} \
            -O {output.r2} \
            -j {output.json} \
            -h {output.html} \
            -w {threads} \
            2> {log}

        test -s {output.r1}
        test -s {output.r2}
        test "$(gzip -dc {output.r1} | wc -l)" -gt 0
        """

# Stage 2b: Trim single-end reads
rule fastp_single:
    input:
        checked=rules.validate.output,
        r1=lambda wc: READS[wc.sample][0]
    output:
        r1="work/trim/{sample}_R1.trim.fastq.gz",
        json="work/trim/{sample}.fastp.json",
        html="work/trim/{sample}.fastp.html"
    log:
        "logs/fastp/{sample}.log"
    wildcard_constraints:
        sample=one_of(SINGLE)
    threads: 2
    container:
        IMAGES["fastp"]
    shell:
        """
        fastp \
            -i {input.r1} \
            -o {output.r1} \
            -j {output.json} \
            -h {output.html} \
            -w {threads} \
            2> {log}

        test -s {output.r1}
        test "$(gzip -dc {output.r1} | wc -l)" -gt 0
        """
