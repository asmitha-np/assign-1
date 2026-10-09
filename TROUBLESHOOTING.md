# TROUBLESHOOTING REPORT

# ASSIGNMENT -1

## 1. Git authentication issue
Initially, when I tried to push local commits to a remote GitHub repository, it exited because of authentication error and I did not have the chance to enter my creditials. 
I resolved it by installing GitHub CLI and that allowed for authorization and I was able to push my skeleton file to my repo.

## 2. FastQC report check failed
When I tested the `qc_raw` stage on single-end smoke sample, FastQC was completed successfully, but the pipeline gave the error (`ERROR: smoke_03: FastQC produced no report for R1`). The expected files were present and non-empty in the QC directory, which showed FASTQC was completed successfully. But when I checked later, the command used to remove `.fastq.gz` was written incorrectly without space, that is `basename "r1".fastq.gz". Hence, my output filenames did not match.

I fixed it by correcting the command to `basename "$r1" .fastq.gz`. After the correction, it passed the test and completed successfully.

## 3. fastp couldn't write trimmed FASTQ files
Pipeline was running fine and it stopped immediately after printing `smoke_01: trimming paired-end reads`. And the log file also showed failed to open and the directory was not created. I thought I defined TRIM output path while creating fastp code, but I missed the `$` symbol before the `TRIM` while assigning. That was my careless mistake and fixed it when I reviewed later.

## 4. BWA-MEM alignment validation
In the demo, the professor checked whether HISAT2's overall alignment rate was >50%. I did not apply that same threshold to this pipeline as both are different. Instead I validated it by first checking that SAM file was non-empty and then used `samtools view -c` to confirm that it had alignment records. By updating my code, I am now able to detect the empty/unsuccessful alignment without hard alignment-rate cutoff.

## 5. Order of post-process steps
According to the steps given in the canvas, the postprocess included sort, index and mark duplicates -- I interpreted it in the same order. But indexing at that point will create an index for the intermediate sorted BAM and GATK MarkDuplicates produces a new BAM that will be used in the next stage, making the original index not corresponding to the final BAM. 

So, I changed the order to sort -> mark duplicates -> index. I also included `samtools flagstat` as an additional QC check

## 6. Pipeline script not executable
When I tried to run `run_pipeline.sh` directly, Bash returned `Permission denied` before any pipeline stage started. I checked the script permissions and found that the executable permission was not set. I fixed this using `chmod +x run_pipeline.sh`, after which the script could be launched directly.

## 7. Ran smoke-test with incorrect samplesheet
Might be the silliest error from my end. After successfully completing the first five stages, Stage 0 suddenly failed when I was testing Stage 6. The error messages pointed to FASTQ locations on the HPC instead of my local smoke-test files. This happened because I launched the pipeline from the repository root, which also contained a samplesheet.csv, so the pipeline used that samplesheet instead of the smoke-test one. I fixed it by changing to the smoke-test directory and confirming that samplesheet.csv referred to the correct smoke samples before rerunning the pipeline. Stage 0 then passed, and Stage 6 ran successfully.

## 8. Hard-filtering made all variants pass
After running GATK VariantFiltration with QD < 2.0, I noticed that all 2965 variants in the filtered VCF were marked as PASS. I thought this meant that the filtering step was not working. I checked the QD values in the cohort VCF using bcftools and found that the minimum QD was 2.92, so none of the variants actually met the QD < 2.0 failure condition. I also compared the Stage 7 VCF against the planted smoke-test SNVs and recovered 100% for smoke_01, 99% for smoke_02, and 92% for smoke_03. Therefore, I kept the filtering threshold unchanged rather than adjusting it simply to force variants to fail.

## 9. Purpose of manifest.json
When I first reached Stage 9, I did not fully understand why the pipeline needed a `manifest.json` file or why the assignment emphasized committing the repository before running the pipeline. I initially thought the manifest was simply another output/report file. After reviewing the assignment instructions and the provided `write_manifest.sh`, I understood that the manifest is a record of how the results were produced. It records information such as the reference, region, software versions, and the Git SHA of the pipeline code. I also learned that running the pipeline after modifying tracked files but before committing them results in a `-dirty` Git SHA, because the recorded commit no longer exactly represents the code that produced the results.

For the final smoke run, I therefore made sure the completed pipeline code was committed before running all ten stages, so the manifest could point to the code used to generate the submitted VCF.

## 10. Manifest helper failed
After completing the full smoke run, the acceptance test reported that `lib/write_manifest.sh` did not satisfy the required `set -euo pipefail` strict mode. The supplied helper used `set -uo pipefail`, so the `-e` option was missing. I changed this line to `set -euo pipefail` so that failures inside the manifest script cause the script to exit instead of continuing. Since this changed a tracked pipeline file, I committed the fix before generating the final smoke-run manifest so that the manifest would record a clean Git commit rather than a `-dirty` state. 

# ASSIGNMENT - 2

## 1. Validation of stage 0 failed

After I created `stages/00_validate.sh`, I tested the pipeline with a tmp data and it failed. The error showed that the extra samplesheet columns were being included in `r2`. I used `grep` to inspect both the `run_pipeline.sh` and I realized it had the old stage_validate() function using `tail -n +2 "$SHEET"`, and the new header-based rows were not being used. I replaced it with `rows "$SHEET"`, which selects columns by header name and it passes the test.

## 2. EOF error
While moving Stage 2 into a separate script, `bash -n run_pipeline.sh` gave an unexpected EOF error. I found that I had missed the closing quotation mark in the line sourcing 02_trim.sh. After adding the missing quote, the syntax check passed and the pipeline validation test ran successfully.

## 3. Used `$THREADS` to match with slurm
While updating stages 3 and 4 i used `$THREADS` because this ensures the number of threads used by these tools matches the CPUs allocated to the SLURM job instead of using default settings. 

## 4. Fix for single sample for slurm
When testing `run_sample.sh`, I noticed that my stage scripts from 0-5 used `rows "$SHEET"`. This will cause slurm to process every sample. So, I changed stages 0-5 to use `rows "SHEET" "${SAMPLE:-}"`. This will make run_sample.sh to process only the selected samples.

## 5. Failed pre-requisites and depency
I tested the `afterok` dependency using a job and it exited with status 1  and the second job configured to depend on its completion. Since the pre-requisite failed, slurm reported the dependent job was cancelled and it was never executed. Using `afterok` together with `--kill-on-invalid-dep=yes` prevents cohort-level processing from running when its prerequisite job is unsuccessful. No additional code change was required because the dependency handling was working as intended. I kept `--dependency=afterok:${ARRAY_ID}` together with `--kill-on-invalid-dep=yes` in `submit.sh`. This ensured cohort-level joint genotyping will not run when the required per-sample work fails.

## 6.Cancelling a job during an output write and resubmitting
I submitted an isolated NA12878 run and deliberately cancelled job 10752196 while BWA-MEM was performing the alignment. Slurm recorded the job as cancelled after approximately 1 minute. After cancellation, the alignment directory contained NA12878.sam. Cancellation can leave a large non-empty file even though the stage did not finish. I then resubmitted the same sample without manually deleting the interrupted SAM file and the pipeline finished successfully. For a cancelled run, I would therefore check the job state and downstream outputs before treating existing files as valid.

## 7. Job time out
I tested the per-sample job with a 2-minute and 5-minute time limit. And Job ID 10751768_1 timed out before the pipeline completed and Slurm reportes the job as TIMEOUT. Completed outputs from earlier stages remained in scratch, but no GVCF was produced. The job-specific temporary directory `/tmp/10751768` was removed after termination. To fix this, I increased the per-sample wall-time request to 20 minutes.

## 8. Checking array index outside the samplesheet
The cohort samplesheet contains eight samples, so I deliberately submitted array task 9. The job log reported `task 9: no row 9 in /courses/BINF6610.202710/data/samplesheet-variant8.csv`, and Slurm recorded job 10751962_9 as FAILED with exit code 64. I confirmed that the bounds check correctly prevents an invalid array index from starting the pipeline. No changes are required because it worked as intended. For the actual cohort run, the array range remains 1-8.

## 9. Cohort job failed while running on slurm
The per-sample array completed all the tasks successfully, but the cohort job failed within the first 40 seconds (Shortly after starting) and it reported `stages/01_qc_raw.sh: line 14: QC: unbound variable`. This was because the directory variables like QC, TRIM, etc. were not initialized when the pipeline was being used by cohort job. I added `setup_dirs` and called them immediately after `lib/common.sh`. I also test this before commiting and it got resolved.

## 10. Repetitive stages 0-5 in cohort job
After fixing the `setup_dirs` issue, I noticed that cohort job was repeating FastQC, trimming, alignment, postprocessing and variant calling even though the GVCFs of all the 8 samples have been generated. I think calling the `run_pipeline.sh` with publish always started at stage 0 and executed every single stage instead of joint-genotyping. I fixed it by adding optional FIRST stage argument while keeping default as the original. I changed `02_cohort.sbatch` to call `run_pipeline.sh <samplesheet> <outdir> publish merge` which makes the cohort job execute only merge, analyze, qc_report and publish. The corrected cohort job completed successfully in 8 minutes and 1 second using 2 CPUs, and produced a filtered cohort VCF containing all eight samples and 36,853 variants. But earlier, it took more than 40 minutes and yet failed.

## 11. Found unused tools in manifest.json
During the final check, I noticed that manifest.json included HISAT2 and featureCounts even though this assignment is related to variant-calling and neither of the tools was used by the pipeline. I assume this was because of the predefined list of executables available in the shared course environment. I also checked the pipeline stages and confirmed that variant-calling workflow uses only FastQC, fastp, BWA, SAMtools, GATK, bcftools, and MultiQC and not HISAT2 or featureCounts. I left manifest.json unchanged because the additional tools did not affect the pipeline results, as the assignment 2 passed all 10 acceptance  tests.

# ASSIGNMENT - 3

## 1. MultiQC version mismatch
While checking the container version, the Docker image showed that MultiQC 1.35 was installed but `multiqc --version` reported v1.30. Then when I ran the acceptance test, it detected the same mismatch and gave partial score. I checked the installed package and the executable separately and found out that `which multiqc` pointed to `/opt/conda/bin/multiqc`. Image itself had the correct pinned version but host home directory (which is mounted by apptainer) used my user-level python packages inside the container, even cleaning the environment using `--cleanenv` did not help. I check with user site package disabled and it worked - it reported the the version 1.35. Then I regenerated `cluster-run-container/versions-image.txt` on a compute node with `PYTHONNOUSERSITE=1` and all seven pipeline tool versions matched the required image versions.

## 2. Scratch was not visible in an interactive Apptainer command without an explicit bind
I tried to access files under `/scratch/${USER}` without explicitly binding the scratch directory into the container and tried to do a manual container check. It did not work, as the expected scratch path was not available from that container invocation. I repeated the same with explicit bind and it worked. The final Slurm script retains explicit bind mounts for the course data and scratch locations instead of relying on host paths. 

## 3. Deliberate failure experiments - running out of time: Experriment 1
The four deliberate failure experiments required for Assignment 3 will be documented below when they are performed. The unpinned-image rebuild experiment was started on October 2 at approximately 6:00 AM. Its second `--pull --no-cache` build will be performed later the same day because the assignment deadline does not allow a full 24-hour interval.

## 4. Experiment 2: tried removing --bind
Connecting to `##2`, I made a temporary copy of the per-sample Slurm script and removed the --bind line. I submitted only one sample as job 10759083. The job failed after 7 seconds with exit code 1. The log repeatedly showed:

mkdir: cannot create directory '/scratch': Read-only file system

Without explicitly binding the host scratch directory, the pipeline could not create its output directories under /scratch. This showed why the final containerized jobs need the explicit bind for the course and scratch paths.

## 5. Experiment 3: tried removing `$THREADS`
I made another temporary copy of the per-sample script and removed --env THREADS="${THREADS}", and requested 4 CPUs from Slurm. The job log reported that the task had 4 cores, but the BWA log showed:

[main] CMD: bwa mem -t 1 ...

Although Slurm allocated 4 CPUs, BWA used only one thread when THREADS was not explicitly forwarded into the container. The test job later reached HaplotypeCaller and was cancelled at the 20-minute Slurm time limit. This showed that requesting CPUs from Slurm alone does not make the pipeline use them inside the container.

## 6. Experiment 4: tried pulling ARM64 image on an AMD64 host
I ran:
apptainer pull --arch arm64 arm.sif docker://ubuntu:24.04

The ARM64 image pulled successfully and a SIF file was created. I then tried:

apptainer exec /tmp/arm.sif uname -m

The error I got:
The command failed with:
FATAL: While checking container encryption: could not open image /tmp/arm.sif: the image's architecture (arm64) could not run on the host's (amd64)

Apptainer did not to execute it and reported that the image architecture (arm64) could not run on the host architecture (amd64). This makes it clear why a separate pipeline is needed for Docker image explicitly for linux/amd64.

## 7. Experiment 1: unpinned rebuild after 11 hours
I created a temporary Dockerfile using an unpinned base image (`FROM ubuntu`) and installed curl without specifying a version (`apt-get install -y curl`). I built it first at approximately 5:45 AM and repeated the experiment at approximately 4:40 PM, about 11 hours later, using:
docker build --pull --no-cache --platform linux/amd64 -t a3-unpinned:second .

The second build succeeded. The `ubuntu:latest` base still resolved to the same digest, `sha256:3595d7fc4286a33fad0fd853a4063e654287a9c3787437d7937c94ca3f7a804e`. I generated package lists from both images using `dpkg-query -W` and compared them with `diff`. The diff produced no output, meaning the installed package versions did not change during this test window.

Even though no version got changed during these  ~11 hours, using `ubuntu:latest` and installing packages without version pins does not guarantee that a future rebuild will resolve to the same base image and package versions. For the actual pipeline image, I used a fixed micromamba base. I pinned the required bioinformatics tool versions and recorded the pushed image digest in IMAGE.md so the exact image can be retrieved again.

# ASSIGNMENT - 4

## 1. Understanding queue versus value channel
While testing stage 3, I changed the reference input in main.nf from ref to channel.fromPath(params.ref), because I wanted to understand how nextflow handles queue channel when compare with value channel.

So, the smoke dataset had 3 samples. Before the change it completed all 3/3 tasks. After changing it to a queue channel, it reported 1 of 1, cached:1, even though fastp completed all 3/3 tasks. There was no error here, but the only one sample made it to stage 3.

I restored the original value channel `BWA_MEM(FASTP.out.reads, ref, ref_index)` and reran the workflow using -resume and BWA-MEM returned 3 of 3, cached:3.

By doing this, I learnt that queue channel containing one reference file supplies that file to only one task, whereas a value channel is resuable and allows all three sample tasks to access the same reference. I also learned that a nextflow run can finsh successfully even only 1 sample is processed. Instead of relying on the successfull completion, check counts is also important to ensure whether all the sample were processed.

## 2. Missing bash $ escape in nextflow
I tested stage 3 again and removed the backslach before the $ in `records=\$(samtools view -c ${meta.id}.sam) to understand how nextflow handles bash commands inside a script block.

After runnign the smoke dataset, BWA-MEM failed with exit status 2. I checked the failed task's work directory and found that `/command.sh` contained `records=smoke_03samtools view -c smoke_03.sam)` instead of the bash command. The `.command.err` file reported syntax error near the unexpected `)`. I also checked `.command.run` and confirmed that Nextflow launched the task through Docker and executed `.command.sh` using `/bin/bash -euo pipefail.

I restored the backslash before $ and reran the pipeline. All 3 BWA-MEM tasks were completed successfully from the cache nad MARKDUPLICATES and HAPLOTYPECALLER stages were also completed.

From this I better understood that $ need to be escaped inside the nextflow script blocks when they are meant for bash and not nextflow. I also understood how `.command.sh`, `.command.err` and `.command.run` help identify whether a failure came from generated command or task execution.

## 3. Interrupting nextflow and resuming
I started a fresh smoke run usign a different output directory without -resume. While VALIDATE was running, I pressed Ctrl+C to interrupt the pipeline. Nextflow showed `VALIDATE | 0 of 1 and reported WARN: Killing running tasks (1)`

I then restarted the pipeline with the same inputs and output directory using -resume desparate_pare. This time, Nextflow reported VALIDATE as cached 1 of 1, while the remaing 19 tasks executed successfully. The pipeline completed in 1m 47s and generated all six expected output files.

I expected the interrupted VALIDATE task to run again, but Nextflow reused the cached result instead. This taught me that Nextflow can recover from an interrupted run by reusing matching complete tasks rather than restarting the entire workflow. Also changing the output directory does not necessarily prevent Nextflow from finding previously cached tasks.

## 4. Testing 2 minute time limit for HAPLOTYPECALLER on Explorer
For the 4th experiment I decided to chance the time limit for HAPLOTYPECALLER to 2m in the `nextflow.config` in the explorer and submitted the pipeline.

The pipeline reached the HAPLOTYPECALLER, but the process for sample NA07357 failed with exit status 140. I checked the Slurm job using sacct:
`sacct -j 10928866 --format=JobID,JobName,State,Elapsed,Timelimit,ExitCode`

Slurm reported job 10928866 as FAILED, with an elapsed time of 00:01:12, a time limit of 00:02:00, and exit code 12:0.

I expected that the job would run exactly for 2m and then report TIMEOUT, but it failed earlier. So, this helped me understand that Nextflow can stop a task before the full Slurm time limit is reached. I later restored the original time limit and resubmitted the pipeline using -resume and it ran successfully.

## 5. GenomicsDBImport on Explorer
When I ran my eight-sample Nextflow pipeline on Explorer, the `JOINT_GENOTYPE` process kept getting stuck at importing batch 1 at 8 samples. I tried increasing the time limit but the process did not start. I checked whether all eight GVCF files and their indexes were valid using bcftools. I also tried creating a separate Slurm script to test independently (without nextflow). The first test timed out after 30 minutes, even though Slurm reported only 22 seconds of CPU time.

I then checked the available GATK options and tested `--genomicsdb-shared-posixfs-optimizations true`, which is intended for shared filesystems.

With this option, the standalone test completed in 4 minutes 23 seconds. I added the same option to modules/joint_genotype.nf and resumed the pipeline using -resume. The full Explorer run completed successfully in 22 minutes 35 seconds.

From this, I learned that when a nextflow process fails, it is better to check the underlying command/script separately rather than blindly increasing the runtime and running the whole pipeline.
