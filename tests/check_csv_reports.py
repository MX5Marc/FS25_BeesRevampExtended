"""Validate the CSV outputs for the standalone fixtures used in CI."""

import csv
from pathlib import Path


# Data rows and columns for the default CI invocations.
EXPECTED_SHAPES = {
    "simulation.csv": (13, 5),
    "month-length-comparison.csv": (52, 11),
    "winter-reserves.csv": (9, 19),
    "winter-reserves-monthly.csv": (36, 19),
    "winter-feed-topups.csv": (36, 8),
    "colony-lifecycle.csv": (72, 11),
    "pollination-density.csv": (32, 7),
    "annual-reserve-projection.csv": (36, 15),
    "november-harvest-capacity.csv": (4, 7),
}


def check_report(path, expected_rows, expected_columns):
    with path.open(encoding="utf-8", newline="") as report:
        reader = csv.reader(report, strict=True)
        header = next(reader, [])
        if len(header) != expected_columns or len(set(header)) != len(header) or not all(header):
            raise ValueError(f"expected {expected_columns} distinct, nonempty header columns")
        count = 0
        for count, row in enumerate(reader, start=1):
            if len(row) != expected_columns or not row[0]:
                raise ValueError(f"data row {count}: expected {expected_columns} columns and a row label")
        if count != expected_rows:
            raise ValueError(f"expected {expected_rows} data rows, got {count}")
    print(f"{path}: {count} data rows, {expected_columns} columns")


if __name__ == "__main__":
    for filename, shape in EXPECTED_SHAPES.items():
        try:
            check_report(Path(filename), *shape)
        except (OSError, ValueError, csv.Error) as exc:
            raise SystemExit(f"{filename}: {exc}") from None
