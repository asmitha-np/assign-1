SELECT
    r.run_id,
    COUNT(v.variant_id) AS n_variants,
    COALESCE(SUM(v.filter = 'PASS'), 0) AS n_pass
FROM runs r
LEFT JOIN variants v ON r.run_id = v.run_id
GROUP BY r.run_id;
