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
