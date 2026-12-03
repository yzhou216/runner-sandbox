# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Make up three example GeoTIFFs for a fictional 1° x 1° region.

- population.tif    people per km²
- surface_temp.tif  land surface temperature, °C
- moisture.tif      soil moisture, m³/m³ (0 = bone dry, 0.5 = soaked)

There's a city in the northwest, a lake in the northeast, and a hot, dry ridge
across the south, with a suburb on that ridge. That's where fire risk should
come out highest. The moisture file also has a patch with no data, standing in
for a satellite gap, so you can see how missing pixels are handled.
"""

import numpy as np

import geoai

WIDTH, HEIGHT = 200, 200

# Where the region sits on Earth: the top-left corner is at 120.5°W, 38.5°N
# and each pixel is 0.005° wide, so 200 pixels cover one degree.
GRID = geoai.Grid(
    WIDTH,
    HEIGHT,
    origin=(-120.5, 38.5),
    pixel_size=(0.005, 0.005),
    crs=geoai.Crs.WGS84,
)

# Pixel coordinates scaled to 0..1, with row 0 at the top (north)
y, x = np.mgrid[0:HEIGHT, 0:WIDTH] / np.array([HEIGHT, WIDTH]).reshape(2, 1, 1)
rng = np.random.default_rng(seed=490)


def blob(cx, cy, radius):
    """Smooth bump that is 1 at (cx, cy) and fades to 0 over ``radius``."""
    return np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (2 * radius**2))


city = blob(0.25, 0.30, 0.10)
suburb = blob(0.65, 0.78, 0.08)
lake = blob(0.75, 0.25, 0.09)
ridge = np.clip(y - 0.45, 0, None) / 0.55  # 0 north of the middle, 1 at the south edge

population = 5000 * city + 1500 * suburb + 20 + rng.gamma(2, 15, (HEIGHT, WIDTH))
surface_temp = 24 + 16 * ridge + 6 * city - 10 * lake + rng.normal(0, 1.5, (HEIGHT, WIDTH))
moisture = np.clip(0.30 - 0.25 * ridge + 0.20 * lake + rng.normal(0, 0.02, (HEIGHT, WIDTH)), 0.02, 0.5)

# A square of moisture data is missing
NODATA = -9999
moisture[120:140, 20:45] = NODATA

for array, name, nodata in [
    (population, "population", None),
    (surface_temp, "surface_temp", None),
    (moisture, "moisture", NODATA),
]:
    raster = geoai.Raster.from_numpy(array.astype(np.float32), GRID, nodata)
    geoai.write(raster, f"{name}.tif", description=name)
    stats = raster.stats()
    print(f"{name + '.tif':18} min {stats.min:8.2f}  max {stats.max:8.2f}  mean {stats.mean:8.2f}")
