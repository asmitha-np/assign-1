# TROUBLESHOOTING REPORT

## 1. Git authentication issue
Initially, when I tried to push local commits to a remote GitHub repository, it exited because of authentication error and I did not have the chance to enter my creditials. 
I resolved it by installing GitHub CLI and that allowed for authorization and I was able to push my skeleton file to my repo.

## 2. FastQC report check failed
When I tested the `qc_raw` stage on single-end smoke sample, FastQC was completed successfully, but the pipeline gave the error (`ERROR: smoke_03: FastQC produced no report for R1`). The expected files were present and non-empty in the QC directory, which showed FASTQC was completed successfully. But when I checked later, the command used to remove `.fastq.gz` was written incorrectly without space, that is `basename "r1".fastq.gz". Hence, my output filenames did not match.

I fixed it by correcting the command to `basename "$r1" .fastq.gz`. After the correction, it passed the test and completed successfully.

## 3. fastp couldn't write trimmed FASTQ files
Pipeline was running fine and it stopped immediately after printing `smoke_01: trimming paired-end reads`. And the log file also showed failed to open and the directory was not created. I thought I defined TRIM output path while creating fastp code, but I missed the `$` symbol before the `TRIM` while assigning. That was my careless mistake and fixed it when I reviewed later.

 
