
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
