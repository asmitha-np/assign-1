# Container Image

## Base image

`mambaorg/micromamba:2.0.5-ubuntu24.04`

## Pinned software

- bwa=0.7.19
- samtools=1.24
- bcftools=1.24
- gatk4=4.6.2.0
- fastqc=0.12.1
- fastp=1.3.7
- multiqc=1.35
- git=2.47.1

## Published image

Docker Hub repository:

`npa72/variant-call:1.0`

Immutable image reference:

`npa72/variant-call@sha256:945a3fb1aefc1bcdd577b1e2798c21e56149c10cf4b4eda771c49a8dddd951be`

The image was built for the `linux/amd64` platform for compatibility with Explorer.

## Reproducibility

The container uses a versioned base image and pinned software versions rather than installing unversioned packages. The image is referenced by its immutable registry digest, so the same published image can be retrieved even if a mutable tag changes later. The Slurm jobs run the existing pipeline through Apptainer with `--cleanenv`, explicit bind mounts, and explicit environment-variable forwarding so the pipeline software environment is supplied by the container and not by the conda.
