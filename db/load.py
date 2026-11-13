import csv
import json
import os
import sqlite3
import sys
from pathlib import Path


def read_tsv(path):
    with open(path, newline="") as f:
        lines = (line for line in f if line.strip() and
                 not line.lstrip().startswith("#"))
        return list(csv.DictReader(lines, delimiter="\t"))


def load_metadata(con, metadata_path):
    rows = read_tsv(metadata_path)
    for row in rows:
        columns = list(row)
        placeholders = ", ".join("?" for _ in columns)
        names = ", ".join(columns)
        con.execute(
            f"INSERT OR IGNORE INTO samples ({names}) "
            f"VALUES ({placeholders})",
            [row[c] for c in columns]
        )
    print(f"Metadata processed: {len(rows)} samples")


def load_run(con, folder):
    folder = Path(folder)
    with open(folder / "manifest.json") as f:
        manifest = json.load(f)

    pipeline = manifest["pipeline"]
    run_id = pipeline["run_id"]

    with con:
        if con.execute(
            "SELECT 1 FROM runs WHERE run_id = ?", (run_id,)
        ).fetchone():
            print(f"SKIPPED: {folder} ({run_id})")
            return

        con.execute(
            """INSERT OR IGNORE INTO pipelines
               (name, version, implementation)
               VALUES (?, ?, ?)""",
            (pipeline["name"], pipeline["version"],
             pipeline["implementation"])
        )

        pipeline_id = con.execute(
            """SELECT pipeline_id FROM pipelines
               WHERE name = ? AND version = ?
               AND implementation = ?""",
            (pipeline["name"], pipeline["version"],
             pipeline["implementation"])
        ).fetchone()[0]

        params = manifest.get("params", {})
        platform = manifest.get("platform", {})

        con.execute(
            """INSERT INTO runs
               (run_id, pipeline_id, started_at, finished_at,
                exit_status, platform, executor, samplesheet,
                ref, region, folder)
               VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
            (
                run_id, pipeline_id,
                pipeline.get("started_at"),
                pipeline.get("finished_at"),
                pipeline.get("exit_status"),
                platform.get("kind"),
                platform.get("executor"),
                params.get("samplesheet"),
                params.get("ref"),
                params.get("region"),
                os.path.abspath(folder)
            )
        )

        for sample in manifest["samples"]:
            sample_id = sample["sample_id"]

            con.execute(
                """INSERT OR IGNORE INTO samples (sample_id)
                   VALUES (?)""",
                (sample_id,)
            )

            con.execute(
                """INSERT INTO run_samples
                   (run_id, sample_id, condition, library_type)
                   VALUES (?, ?, ?, ?)""",
                (
                    run_id, sample_id,
                    sample.get("condition"),
                    sample.get("library_type")
                )
            )

        for variant in read_tsv(folder / "variants.tsv"):
            con.execute(
                """INSERT INTO variants
                   (run_id, chrom, pos, ref, alt, qual, filter)
                   VALUES (?, ?, ?, ?, ?, ?, ?)""",
                (
                    run_id,
                    variant["chrom"],
                    int(variant["pos"]),
                    variant["ref"],
                    variant["alt"],
                    float(variant["qual"])
                    if variant["qual"] not in ("", ".")
                    else None,
                    variant["filter"]
                )
            )

        for output in manifest["outputs"]:
            checksum = output["checksum"]
            if not checksum.startswith("sha256:"):
                raise ValueError("Invalid SHA-256 checksum")

            con.execute(
                """INSERT INTO outputs (run_id, path, sha256)
                   VALUES (?, ?, ?)""",
                (run_id, output["path"], checksum[7:])
            )

    print(f"LOADED: {folder} ({run_id})")


def main():
    if len(sys.argv) < 4:
        sys.exit(
            "Usage: python3 db/load.py DATABASE METADATA RUN_FOLDER..."
        )

    db_path, metadata_path, *folders = sys.argv[1:]

    with sqlite3.connect(db_path) as con:
        con.execute("PRAGMA foreign_keys = ON")
        with con:
            load_metadata(con, metadata_path)

        for folder in folders:
            load_run(con, folder)


if __name__ == "__main__":
    main()
