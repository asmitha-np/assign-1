#!/bin/bash
#SBATCH --job-name=variant-call-smk
#SBATCH --account=binf6610.202710
#SBATCH --partition=courses
#SBATCH --cpus-per-task=2
#SBATCH --mem=16G
#SBATCH --time=08:00:00
#SBATCH --output=slurm/variant-call-smk-%j.out
#SBATCH --export=NONE

set -euo pipefail

module load miniconda3/25.9.1
source activate "/scratch/${USER}/snakemake-a5"

export XDG_CACHE_HOME="/scratch/${USER}/.cache"
export APPTAINER_CACHEDIR="/scratch/${USER}/apptainer-cache"
export APPTAINER_BINDPATH="/courses:/courses"

mkdir -p "$APPTAINER_CACHEDIR"

cd "$SLURM_SUBMIT_DIR"

snakemake --profile profiles/explorer --rerun-incomplete \
    --configfile config.yaml profiles/explorer/platform.yaml \
    --config \
        samplesheet=/courses/BINF6610.202710/data/samplesheet-variant8.csv \
        ref=/courses/BINF6610.202710/data/refs/grch38-1000g/GRCh38_full_analysis_set_plus_decoy_hla.fa \
        region=chr20:1-10000000 \
        outdir=results
