# SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Define a fire-risk hazard, run it on the example data, and plot the result."""

import matplotlib.pyplot as plt
import numpy as np
from matplotlib.colors import BoundaryNorm, ListedColormap

import geoai
from geoai import if_

# Step 1: pick the thresholds. Each one is a single risk factor.
DENSE_POPULATION = 500  # people per km²
HOT_SURFACE = 35  # °C
DRY_SOIL = 0.15  # m³/m³

NODATA = 255
CLASSES = ["Low", "Moderate", "High", "Extreme"]


# Step 2: define the hazard. The function runs once, not once per pixel. It
# gets one layer per input and returns an expression that says what to
# compute at every pixel. Here the class is the number of risk factors
# present: 0 = low risk, 3 = all three factors at once.
@geoai.hazard(type="u8", nodata=NODATA, description="fire_risk_class")
def fire_risk(population, surface_temp, moisture):
    return (
        if_(population > DENSE_POPULATION, 1, 0)
        + if_(surface_temp > HOT_SURFACE, 1, 0)
        + if_(moisture < DRY_SOIL, 1, 0)
    )


# Step 3: evaluate it. Inputs can be file paths, and the output uses the
# grid of the first one. Pixels missing any input get NODATA.
risk = fire_risk.evaluate(
    population="population.tif",
    surface_temp="surface_temp.tif",
    moisture="moisture.tif",
)
geoai.write(risk, "fire_risk.tif")  # can also be opened in QGIS

# Step 4: bring the result into numpy and summarize it
classes = risk.to_numpy()
known = classes != NODATA
for value, label in enumerate(CLASSES):
    share = np.mean(classes[known] == value)
    print(f"{label:9} {share:6.1%} of pixels")
print(f"No data   {np.mean(~known):6.1%} of pixels")

# Step 5: plot the inputs and the result next to each other
b = risk.grid.bounds
extent = (b.west, b.east, b.south, b.north)  # so the axes show longitude/latitude

fig, axes = plt.subplots(2, 2, figsize=(11, 10), constrained_layout=True)
inputs = [
    ("population.tif", "Population density (people/km²)", "Purples"),
    ("surface_temp.tif", "Surface temperature (°C)", "inferno"),
    ("moisture.tif", "Soil moisture (m³/m³)", "Blues"),
]
for ax, (path, title, cmap) in zip(axes.flat, inputs):
    raster = geoai.read(path).compute(nodata=np.nan)  # missing pixels become NaN
    image = ax.imshow(raster.to_numpy(), extent=extent, cmap=cmap)
    ax.set_title(title)
    fig.colorbar(image, ax=ax, shrink=0.8)

# One color per class, with grey for no data
cmap = ListedColormap(["#fef0d9", "#fdcc8a", "#fc8d59", "#b30000"])
cmap.set_bad("#bdbdbd")
norm = BoundaryNorm([-0.5, 0.5, 1.5, 2.5, 3.5], cmap.N)
ax = axes[1, 1]
image = ax.imshow(np.ma.masked_equal(classes, NODATA), extent=extent, cmap=cmap, norm=norm)
ax.set_title("Fire risk")
bar = fig.colorbar(image, ax=ax, shrink=0.8, ticks=range(len(CLASSES)))
bar.ax.set_yticklabels(CLASSES)

for ax in axes.flat:
    ax.set_xlabel("Longitude")
    ax.set_ylabel("Latitude")

fig.savefig("fire_risk.png", dpi=120)
print("Saved fire_risk.tif and fire_risk.png")
plt.show()
