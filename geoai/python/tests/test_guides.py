# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""The guides: their examples run, and the skill and the start guide name
every guide.

The ```python blocks of each guide run in order, in one namespace, in a
folder holding the small files they use, which ``make_files`` makes.  The
blocks of a guide that needs a package not installed, such as matplotlib,
are skipped from the first block that imports it.  A ```scheme block whose
first line names a ``.scm`` file is written to that file first.
"""

import contextlib
import csv
import io
import json
import re
import textwrap
import traceback
from pathlib import Path

import numpy as np
import pytest

import geoai
from geoai import Crs, Grid, Raster

ROOT = Path(__file__).resolve().parents[2]
GUIDES = ROOT / "doc" / "guides"
NAMES = sorted(path.stem for path in GUIDES.glob("*.md"))
BLOCK = re.compile(r"^( *)```(python|scheme)\n(.*?)^\1```", re.S | re.M)
SCHEME_FILE = re.compile(r"^;+ *([\w./-]+\.scm)")


def make_files(folder):
    """Write the files that the examples of the guides read into
    ``folder``.  Their values are made up but plausible: PGA in cm/s² over
    Luzon, a land mask, flood depth in meters, and people per pixel."""
    grid = Grid(
        500, 500, origin=(120.0, 15.5), pixel_size=(0.005, 0.005), crs=Crs.WGS84
    )
    y, x = np.mgrid[0:500, 0:500] / 500
    pga = 50 + 400 * np.exp(-((x - 0.6) ** 2 + (y - 0.4) ** 2) * 8)
    sea = (x < 0.08) | ((x - 0.95) ** 2 + (y - 0.1) ** 2 < 0.03)
    pga = np.where(sea, -9999, pga).astype("float32")

    def write(name, values, nodata=-9999, raster_grid=grid):
        raster = Raster.from_numpy(values, raster_grid, nodata)
        geoai.write(raster, folder / name, description=name[:-4])

    write("pga.tif", pga)
    write("pga_475y.tif", np.where(sea, -9999, pga * 1.3).astype("float32"))
    write("pga_g.tif", np.where(sea, -9999, pga / 980.665).astype("float32"))
    write("pga_9999.tif", pga, nodata=None)
    land = np.where(sea & (x >= 0.08), 0, 1).astype("uint8")
    write("land.tif", land, nodata=0)
    depth = np.clip(3 * np.sin(x * 9) * np.cos(y * 7), 0, None).astype("float32")
    write("depth.tif", depth, nodata=None)
    population_grid = Grid(
        50, 50, origin=(120.0, 15.5), pixel_size=(0.05, 0.05), crs=Crs.WGS84
    )
    people = np.random.default_rng(0).gamma(2.0, 500.0, (50, 50)).astype("float32")
    write("population.tif", people, nodata=None, raster_grid=population_grid)
    # Landslide vulnerability classes 1 to 5 in UTM zone 51N, 0 at sea,
    # stored as the partner's national layers are
    utm_grid = Grid(
        560,
        570,
        origin=(170_000.0, 1_720_000.0),
        pixel_size=(500.0, 500.0),
        crs=Crs.projected(32651),
    )
    v, u = np.mgrid[0:570, 0:560] / 560
    slope = 1 + 4 * np.abs(np.sin(u * 7) * np.cos(v * 5))
    vulnerability = np.where(u < 0.05, 0, np.rint(slope)).astype("uint8")
    write("vulnerability_utm.tif", vulnerability, nodata=0, raster_grid=utm_grid)

    side = 2.5 / 3
    districts = [
        {
            "type": "Feature",
            "properties": {"district": f"D{i}{j}"},
            "geometry": {
                "type": "Polygon",
                "coordinates": [
                    [
                        [120 + j * side, 15.5 - i * side],
                        [120 + (j + 1) * side, 15.5 - i * side],
                        [120 + (j + 1) * side, 15.5 - (i + 1) * side],
                        [120 + j * side, 15.5 - (i + 1) * side],
                        [120 + j * side, 15.5 - i * side],
                    ]
                ],
            },
        }
        for i in range(3)
        for j in range(3)
    ]
    collection = {"type": "FeatureCollection", "features": districts}
    (folder / "districts.geojson").write_text(json.dumps(collection))
    with open(folder / "sites.csv", "w", newline="") as file:
        rows = csv.writer(file)
        rows.writerow(["site", "lon", "lat"])
        rows.writerows(
            [
                ["school", 120.98, 14.6],
                ["hospital", 121.5, 13.9],
                ["port", 122.4, 15.4],
                ["offshore", 119.0, 14.0],
            ]
        )

    with contextlib.suppress(ImportError):
        write_utm_copy(folder / "pga.tif", folder / "pga_utm.tif")


def write_utm_copy(source, target):
    """Write ``source`` reprojected to UTM zone 51N, which needs rasterio."""
    import rasterio
    from rasterio.warp import Resampling, calculate_default_transform, reproject

    with rasterio.open(source) as file:
        crs = rasterio.crs.CRS.from_epsg(32651)
        transform, width, height = calculate_default_transform(
            file.crs, crs, file.width, file.height, *file.bounds, resolution=500
        )
        values = np.full((height, width), -9999, "float32")
        reproject(
            file.read(1),
            values,
            src_transform=file.transform,
            src_crs=file.crs,
            src_nodata=-9999,
            dst_transform=transform,
            dst_crs=crs,
            dst_nodata=-9999,
            resampling=Resampling.bilinear,
        )
    with rasterio.open(
        target,
        "w",
        driver="GTiff",
        width=width,
        height=height,
        count=1,
        dtype="float32",
        crs=crs,
        transform=transform,
        nodata=-9999,
    ) as file:
        file.write(values, 1)


@pytest.fixture(scope="module")
def files(tmp_path_factory):
    folder = tmp_path_factory.mktemp("guide-files")
    make_files(folder)
    return folder


def test_every_guide_is_in_the_package():
    listed = re.findall(r"^  ([\w-]+): ", geoai.guide(), re.M)
    assert sorted(listed) == NAMES
    for name in NAMES:
        source = (GUIDES / f"{name}.md").read_text(encoding="utf-8")
        assert geoai.guide(name) == source.split("-->", 1)[1].lstrip(), (
            f"the {name} guide in the package differs from doc/guides/{name}.md"
        )


@pytest.mark.parametrize("name", NAMES)
def test_examples_run(name, files, tmp_path, monkeypatch):
    for file in files.iterdir():
        (tmp_path / file.name).write_bytes(file.read_bytes())
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("XDG_CONFIG_HOME", str(tmp_path / "config"))
    monkeypatch.setenv("MPLBACKEND", "Agg")
    namespace = {"__name__": "__guide__"}
    number = 0
    for _, language, block in BLOCK.findall(geoai.guide(name)):
        block = textwrap.dedent(block)
        if language == "scheme":
            match = SCHEME_FILE.match(block)
            if match:
                Path(match.group(1)).write_text(block)
            continue
        number += 1
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                exec(compile(block, f"{name} guide, block {number}", "exec"), namespace)
        except ModuleNotFoundError as error:
            if error.name and error.name.split(".")[0] != "geoai":
                pytest.skip(f"block {number} needs {error.name}")
            raise
        except Exception:
            pytest.fail(
                f"block {number} of doc/guides/{name}.md fails: update the guide "
                f"or the code.\n\n{block}\n{traceback.format_exc()}",
                pytrace=False,
            )


def table_names(text, heading):
    """Guide names in backquotes in the last column of the table whose
    header row starts with ``heading``."""
    table = text.split(heading, 1)[1].split("\n\n", 1)[0]
    names = set()
    for line in table.splitlines()[2:]:
        names.update(re.findall(r"`([\w-]+)`", line.rsplit("|", 2)[1]))
    return names


def test_the_skill_names_every_guide():
    skill = (ROOT / "python" / "geoai" / "skill.md").read_text(encoding="utf-8")
    assert table_names(skill, "| When | Guide |") == set(NAMES), (
        "the table of guides in python/geoai/skill.md must name every guide"
    )


def test_the_start_guide_names_every_guide():
    start = geoai.guide("start")
    others = set(NAMES) - {"start"}
    assert table_names(start, "| Task | Guide |") == others, (
        "the table of guides in doc/guides/start.md must name every other guide"
    )
