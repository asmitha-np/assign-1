# Assignment 5 — Snakemake Troubleshooting

## 1. Interrupting Snakemake and restarting

For my first experiment, I wanted to understand how Snakemake handles an interrupted workflow and whether it would rerun all the jobs or reuse the ones that had already completed.

I started a fresh smoke run using the laptop profile in a separate directory called `interrupt-attempt-3/`.

Command used:

```bash
snakemake --snakefile "$PWD/Snakefile" \
  --directory "$PWD/interrupt-attempt-3" \
  --profile "$PWD/profiles/laptop" \
  --configfile "$PWD/config.yaml" \
  --config samplesheet="$HOME/smoke/samplesheet.csv" \
  ref="$HOME/smoke/smoke.fa" region=smoke_1mb \
  outdir=results platform=laptop executor=local
```

While the workflow was running, I pressed Ctrl+C. At that point, `validate` and `fastp_paired` had completed, so Snakemake had finished 2 out of 21 jobs.

The terminal reported:

```text
SIGINT: 2
Terminating processes on user request
```

The interrupted FastQC job also reported exit status 130.

I restarted the workflow using the exact same command without adding `--rerun-incomplete`. I expected Snakemake to complain about incomplete files and ask me to use that option, but that did not happen.

Instead, Snakemake recognized the previously completed jobs and scheduled 19 jobs. The workflow completed successfully in approximately 54 seconds.

From this experiment, I learned that Snakemake can recover from an interruption without restarting the entire workflow. It reused the successfully completed jobs and executed the unfinished work. I also learned that `--rerun-incomplete` is not always required after Ctrl+C, although it can be useful when Snakemake detects incomplete output files.

## 2. Removing the sample wildcard from the BWA-MEM log filename

For the second experiment, I wanted to understand why Snakemake requires consistent wildcards in output and log filenames.

In the `bwa_mem_paired` rule of my `Snakefile`, I temporarily changed the log filename from `logs/bwa/{sample}.log` to `logs/bwa_mem.log`.

I then ran a dry run using the same smoke dataset and laptop configuration, adding `-n` to the command.

Snakemake stopped while building the workflow and reported:

```text
RuleException in file "Snakefile", line 165:
Not all output, log and benchmark files of rule bwa_mem_paired
contain the same wildcards. This is crucial though, in order
to avoid that two or more jobs write to the same file.
```

This happened because the rule produces separate outputs for different samples, but I had changed the log filename to a single shared file without the `{sample}` wildcard.

I restored the original log path, `logs/bwa/{sample}.log`.

From this experiment, I learned that Snakemake requires compatible wildcards across a rule's output and log files. Without `{sample}` in the log path, multiple jobs could attempt to write to the same file. I also understood why dry runs are useful for catching workflow problems before executing computationally expensive jobs.

## 3. Removing wildcard constraints from paired-end and single-end trimming

For my third experiment, I wanted to understand how Snakemake decides which rule to execute when multiple rules have similar output patterns.

My workflow contains two trimming rules, `fastp_paired` and `fastp_single`, for paired-end and single-end sequencing data.

I temporarily removed the `wildcard_constraints` blocks from both rules and ran a dry run using the smoke dataset.

Snakemake reported:

```text
AmbiguousRuleException:
Rules fastp_single and fastp_paired are ambiguous for the file
work/trim/smoke_01_R1.trim.fastq.gz.

Wildcards:
    fastp_single: sample=smoke_01
    fastp_paired: sample=smoke_01
```

I initially expected Snakemake to distinguish the rules based on whether the input data was paired-end or single-end. However, both rules could match the same requested output filename when their wildcard patterns were unrestricted.

To fix this, I restored the original `wildcard_constraints` for both rules, using the paired-sample list for `fastp_paired` and the single-end sample list for `fastp_single`. I then checked the `Snakefile` to confirm that both constraints were present again.

From this experiment, I learned that Snakemake determines which rule can produce a requested file based on output patterns. Even when two rules are intended for different sample types, they can become ambiguous if their wildcard patterns overlap. Wildcard constraints help Snakemake select the correct rule before execution.

## 4. Disabling Apptainer on Explorer and recovering the workflow

For my fourth experiment, I wanted to understand what happens when a Snakemake workflow is submitted on Explorer without its required container environment.

I used a separate directory called `apptainer-failure-test/` so that I would not disturb the outputs from my previously completed eight-sample pipeline.

First, I temporarily removed the following line from `profiles/explorer/profile.yaml`:

```yaml
software-deployment-method: [apptainer]
```

I submitted the isolated workflow using:

```bash
sbatch slurm/apptainer-failure.sbatch
```

The first Slurm head job, `11147205`, failed with exit code `1:0`.

I checked the individual rule logs under `.snakemake/slurm_logs/` and `logs/` to understand what had happened.

For example, the `fastp_paired` rule for sample `NA12873` failed in Slurm job `11147260`. Its Slurm log indicated that Singularity containers were ignored and that the command returned exit status 127.

The corresponding rule log, `logs/fastp/NA12873.log`, reported:

```text
/usr/bin/bash: line 2: fastp: command not found
```

This confirmed that the workflow was trying to execute `fastp` directly without the container that provided the executable.

I restored `software-deployment-method: [apptainer]` in the Explorer profile and resubmitted the workflow.

However, the first recovery attempt, head job `11147687`, failed during the `validate` rule. Snakemake had scheduled 46 jobs, including validation, and reported that the software environment had changed since the previous execution.

The validation log showed:

```text
bash: /scratch/nagajothipurushota.a/assign-1-a5/bin/validate_samplesheet.sh:
No such file or directory
```

I checked the script on Explorer and confirmed that it existed on the host. After investigating further, I realized that the problem was related to my isolated test directory.

Apptainer could access the current working directory, but the parent repository containing the validation script was not visible inside the container.

I updated the isolated Slurm test script to explicitly bind the repository directory:

```bash
export APPTAINER_BINDPATH="/courses:/courses,${SLURM_SUBMIT_DIR}:${SLURM_SUBMIT_DIR}"
```

I then resubmitted the recovery workflow using `sbatch slurm/apptainer-failure.sbatch`.

This time, Slurm head job `11148025` completed successfully with exit code `0:0`, taking 34 minutes and 41 seconds.

The final Snakemake log confirmed:

```text
Finished jobid: 0 (Rule: all)
46 of 46 steps (100%) done
```

After completion, I ran another dry run to check whether Snakemake considered the workflow up to date.

The dry run proposed only two jobs: `publish` and `all`. The `publish` rule was triggered because the manifest parameters included a new run timestamp and a slightly different script path. None of the computational processing rules, including trimming, alignment, variant calling, and joint genotyping, needed to rerun.

From this experiment, I learned the importance of checking both the Slurm job logs and the individual Snakemake rule logs. The original exit status 127 indicated that an executable was missing because the container environment had been disabled. The recovery attempt revealed a separate issue with Apptainer bind mounts, where a script existed on the host but was inaccessible inside the container.

Restoring Apptainer and explicitly binding the repository allowed the entire workflow to complete successfully. I also learned that Snakemake can detect changes in software environments and use that information to determine which jobs need to rerun. The final dry run showed that changes to run metadata can trigger the `publish` rule even when the computational outputs are already complete.
