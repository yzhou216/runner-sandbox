// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::fmt;

use anyhow::{Result, bail};

use super::utm::Zone;

/// Coordinate reference system identified by its EPSG code.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Crs {
    Geographic(u16),
    Projected(u16),
}

impl Crs {
    pub const WGS84: Self = Self::Geographic(4326);

    pub fn epsg(self) -> u16 {
        match self {
            Self::Geographic(code) | Self::Projected(code) => code,
        }
    }

    /// Coordinates in this CRS of the point at `longitude` and `latitude`
    /// on WGS 84, in degrees.  Only WGS 84 and its UTM zones are supported.
    pub fn from_lonlat(self, longitude: f64, latitude: f64) -> Result<(f64, f64)> {
        match self.utm()? {
            None => Ok((longitude, latitude)),
            Some(zone) => Ok(zone.forward(longitude, latitude)),
        }
    }

    /// Longitude and latitude on WGS 84, in degrees, of the point at `(x, y)`
    /// in this CRS.  Only WGS 84 and its UTM zones are supported.
    pub fn to_lonlat(self, x: f64, y: f64) -> Result<(f64, f64)> {
        match self.utm()? {
            None => Ok((x, y)),
            Some(zone) => Ok(zone.inverse(x, y)),
        }
    }

    /// UTM zone of this CRS, or None for WGS 84 itself.
    fn utm(self) -> Result<Option<Zone>> {
        match self {
            Self::WGS84 => Ok(None),
            Self::Projected(code) if Zone::of_epsg(code).is_some() => Ok(Zone::of_epsg(code)),
            _ => bail!(
                "geoai converts longitude and latitude only to and from EPSG:4326 and the \
                 WGS 84 UTM zones (EPSG:32601 to 32660 north, 32701 to 32760 south), not \
                 {self}; use pyproj for other CRSs"
            ),
        }
    }
}

impl fmt::Display for Crs {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(formatter, "EPSG:{}", self.epsg())
    }
}
