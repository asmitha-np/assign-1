# Assignment 9 — A Database of Your Runs

This assignment organizes the variant-calling pipeline runs from previous assignments into a SQLite database. A Python loader imports run metadata, sample information, variants, and output checksums, allowing results from different runs to be queried together.

## Database Implementation

- Database schema: `db/schema.sql`
- Python loader: `db/load.py`
- Sample metadata: `db/variant-call-cohort.tsv`
- SQL queries: `db/queries/q1.sql` through `q6.sql`

The database contains six related tables: `pipelines`, `runs`, `samples`, `run_samples`, `variants`, and `outputs`.

The loader enforces foreign keys, prevents duplicate runs and sample assignments, and uses transactions to ensure that incomplete runs are rolled back.

## Build and Load the Database

Run these commands from the repository root:

```bash
sqlite3 runs.db < db/schema.sql

python3 db/load.py runs.db db/variant-call-cohort.tsv \
  smoke-run-nf cluster-run-nf cluster-run-smk
```

The generated `runs.db` is excluded from Git.

## SQL Queries

1. `q1.sql` — Run summary, platform, sample count, and duration.
2. `q2.sql` — Runs containing sample NA12878.
3. `q3.sql` — Total variants and PASS variants per run.
4. `q4.sql` — Sample metadata and number of runs per sample.
5. `q5.sql` — VCF file locations and SHA-256 checksums.
6. `q6.sql` — Sample counts by sex for each run.

## Acceptance Tests

```bash
bash ~/a9/tests/run_acceptance.sh "$(pwd)"
```

The local acceptance tests passed all 10 checks after correcting an error in the supplied test script.

**10 passed, 0 failed — 100/100 points (local tests).**

---

# Assignment 8 - Continuous Integration and Deployment (CI/CD)

This assignment automates testing and deployment of the variant-calling pipeline using GitHub Actions and AWS Batch.

## Part A — Continuous Integration (CI)

- GitHub Actions workflow: `.github/workflows/ci.yml`
- ShellCheck configuration: `.shellcheckrc`
- Smoke test dataset: `tests/smoke/`
- Manifest validation: `tools/check_manifest.py`
- Manifest schema: `tools/manifest.schema.json`

CI runs on pushes to `main` and pull requests. It checks the Bash scripts using ShellCheck, builds the Docker image, runs the pipeline on the smoke dataset, validates the output manifest, and compares variant records against `aws-run/`.

The pull request tests and the final CI run completed successfully.

## Part B - Continuous Deployment (CD)

- GitHub Actions workflow: `.github/workflows/cd.yml`
- AWS Batch job definition: `aws/job-definition.json`
- AWS Batch entry script: `aws/batch_run.sh`
- Release tag: `v1.0.0`
- Successful deployment outputs: `cd-run/`
- Variant-record checksum: `cd-run/records-sha256.txt`

The CD workflow builds and pushes the container image to Amazon ECR and executes the smoke dataset on AWS Batch.

Release `v1.0.0` completed successfully. The output manifest and variant records were validated against the expected results.

## Part C - AWS Cleanup

After the successful deployment, AWS resources were deleted.

The teardown verification is recorded in `teardown-check.txt`, which ends with `CLEAN`.

## Acceptance Tests

The provided acceptance tests completed successfully:

**10 passed, 0 failed - 100/100 points.**
