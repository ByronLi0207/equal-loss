#!/usr/bin/env python3
"""Rebuild the small Statistics Canada CMA fixture from its pinned archive."""

import argparse
import csv
import hashlib
import io
from pathlib import Path
import re
from urllib.request import Request, urlopen
from zipfile import ZipFile


SOURCE = "https://www150.statcan.gc.ca/n1/tbl/csv/14100096-eng.zip"
SOURCE_SHA256 = "a71b8c7d133acc6af682fc3574b5f046f0ee8e458a5312bc6b5c966efa61c623"
FIXTURE = Path(__file__).resolve().parents[1] / "data" / "statcan_cma_2019.csv"
RATE_NAMES = {"Employment rate": "employment_rate", "Participation rate": "participation_rate"}


def extract(archive):
    records = {}
    with ZipFile(io.BytesIO(archive)) as data, data.open("14100096.csv") as member:
        for row in csv.DictReader(io.TextIOWrapper(member, encoding="utf-8-sig")):
            code = row["DGUID"]
            rate = RATE_NAMES.get(row["Labour force characteristics"])
            if not (
                row["REF_DATE"] == "2019"
                and row["Sex"] == "Both sexes"
                and row["Age group"] == "15 years and over"
                and rate
                and re.fullmatch(r"2011S0503[0-9]{3}", code)
            ):
                continue
            if (
                row["UOM"] != "Percentage"
                or not re.fullmatch(r"[0-9]+\.[0-9]", row["VALUE"])
                or not 0 <= float(row["VALUE"]) <= 100
                or any(row[field] for field in ("STATUS", "SYMBOL", "TERMINATED"))
            ):
                raise ValueError(f"Unavailable or invalid 2019 rate for {code} ({rate})")
            record = records.setdefault(code, {"year": row["REF_DATE"], "dguid": code, "cma": row["GEO"]})
            if record["cma"] != row["GEO"] or rate in record:
                raise ValueError(f"Conflicting 2019 rates for {code} ({rate})")
            record[rate] = row["VALUE"]

    if len(records) != 33 or any(len(record) != 5 for record in records.values()):
        raise ValueError("Expected both rates for all 33 complete 2011-definition CMAs in 2019")
    return [records[code] for code in sorted(records)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Use a pre-downloaded copy of the official ZIP")
    parser.add_argument("--out", type=Path, default=FIXTURE, help="Output CSV path")
    args = parser.parse_args()

    if args.archive:
        archive = args.archive.read_bytes()
    else:
        request = Request(SOURCE, headers={"User-Agent": "Equal-Loss-Research/1.0 (public data fixture downloader)"})
        with urlopen(request, timeout=60) as response:
            archive = response.read()
    if hashlib.sha256(archive).hexdigest() != SOURCE_SHA256:
        raise ValueError("The archive SHA-256 differs from the Statistics Canada source pinned for this study")
    records = extract(archive)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("w", encoding="utf-8", newline="") as output:
        writer = csv.DictWriter(output, ["year", "dguid", "cma", *RATE_NAMES.values()], lineterminator="\n")
        writer.writeheader()
        writer.writerows(records)


if __name__ == "__main__":
    main()
