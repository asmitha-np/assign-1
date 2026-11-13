SELECT
    r.run_id,
    r.folder || '/cohort.filtered.vcf.gz' AS file,
    o.sha256
FROM runs r
JOIN outputs o ON r.run_id = o.run_id
WHERE o.path = 'cohort.filtered.vcf.gz';
