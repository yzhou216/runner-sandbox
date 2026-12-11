// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Conversion between longitude and latitude on WGS 84 and the coordinates
//! of its UTM zones, by the Krüger series of the transverse Mercator
//! projection to the third order of the flattening, which is accurate to
//! about a millimeter within a zone.

const SEMI_MAJOR_AXIS: f64 = 6_378_137.0;
const FLATTENING: f64 = 1.0 / 298.257_223_563;
const SCALE: f64 = 0.9996;
const FALSE_EASTING: f64 = 500_000.0;
const FALSE_NORTHING_SOUTH: f64 = 10_000_000.0;

/// UTM zone of WGS 84: its number, 1 to 60, and its hemisphere.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Zone {
    pub number: u8,
    pub north: bool,
}

impl Zone {
    /// Zone of the EPSG code `code`, 32601 to 32660 north and 32701 to 32760
    /// south, if it is one.
    pub fn of_epsg(code: u16) -> Option<Self> {
        let (number, north) = match code {
            32601..=32660 => (code - 32600, true),
            32701..=32760 => (code - 32700, false),
            _ => return None,
        };
        Some(Self {
            number: number as u8,
            north,
        })
    }

    /// Easting and northing of the point at `longitude` and `latitude`, in
    /// degrees.
    pub fn forward(self, longitude: f64, latitude: f64) -> (f64, f64) {
        let s = Series::get();
        let phi = latitude.to_radians();
        let lambda = (longitude - self.central_meridian()).to_radians();
        let k = 2.0 * s.n.sqrt() / (1.0 + s.n);
        let t = (phi.sin().atanh() - k * (k * phi.sin()).atanh()).sinh();
        let xi = t.atan2(lambda.cos());
        let eta = (lambda.sin() / (1.0 + t * t).sqrt()).atanh();
        let (mut x, mut y) = (eta, xi);
        for (j, alpha) in (1..).zip(s.alpha) {
            let j = f64::from(j);
            x += alpha * (2.0 * j * xi).cos() * (2.0 * j * eta).sinh();
            y += alpha * (2.0 * j * xi).sin() * (2.0 * j * eta).cosh();
        }
        (
            FALSE_EASTING + SCALE * s.a * x,
            self.false_northing() + SCALE * s.a * y,
        )
    }

    /// Longitude and latitude, in degrees, of the point at `easting` and
    /// `northing`.
    pub fn inverse(self, easting: f64, northing: f64) -> (f64, f64) {
        let s = Series::get();
        let xi = (northing - self.false_northing()) / (SCALE * s.a);
        let eta = (easting - FALSE_EASTING) / (SCALE * s.a);
        let (mut xi_p, mut eta_p) = (xi, eta);
        for (j, beta) in (1..).zip(s.beta) {
            let j = f64::from(j);
            xi_p -= beta * (2.0 * j * xi).sin() * (2.0 * j * eta).cosh();
            eta_p -= beta * (2.0 * j * xi).cos() * (2.0 * j * eta).sinh();
        }
        let chi = (xi_p.sin() / eta_p.cosh()).asin();
        let mut phi = chi;
        for (j, delta) in (1..).zip(s.delta) {
            phi += delta * (2.0 * f64::from(j) * chi).sin();
        }
        let lambda = eta_p.sinh().atan2(xi_p.cos());
        (
            self.central_meridian() + lambda.to_degrees(),
            phi.to_degrees(),
        )
    }

    fn central_meridian(self) -> f64 {
        f64::from(self.number) * 6.0 - 183.0
    }

    fn false_northing(self) -> f64 {
        if self.north {
            0.0
        } else {
            FALSE_NORTHING_SOUTH
        }
    }
}

/// Coefficients of the series, which depend only on the ellipsoid.
struct Series {
    n: f64,
    /// Rectifying radius
    a: f64,
    alpha: [f64; 3],
    beta: [f64; 3],
    delta: [f64; 3],
}

impl Series {
    fn get() -> Self {
        let n = FLATTENING / (2.0 - FLATTENING);
        let (n2, n3) = (n * n, n * n * n);
        Self {
            n,
            a: SEMI_MAJOR_AXIS / (1.0 + n) * (1.0 + n2 / 4.0 + n2 * n2 / 64.0),
            alpha: [
                n / 2.0 - 2.0 * n2 / 3.0 + 5.0 * n3 / 16.0,
                13.0 * n2 / 48.0 - 3.0 * n3 / 5.0,
                61.0 * n3 / 240.0,
            ],
            beta: [
                n / 2.0 - 2.0 * n2 / 3.0 + 37.0 * n3 / 96.0,
                n2 / 48.0 + n3 / 15.0,
                17.0 * n3 / 480.0,
            ],
            delta: [
                2.0 * n - 2.0 * n2 / 3.0 - 2.0 * n3,
                7.0 * n2 / 3.0 - 8.0 * n3 / 5.0,
                56.0 * n3 / 15.0,
            ],
        }
    }
}

#[cfg(test)]
mod tests {
    use super::Zone;

    fn zone(code: u16) -> Zone {
        Zone::of_epsg(code).unwrap()
    }

    #[test]
    fn the_central_meridian_on_the_equator_is_the_false_origin() {
        let (x, y) = zone(32647).forward(99.0, 0.0);
        assert!((x - 500_000.0).abs() < 1e-6 && y.abs() < 1e-6, "{x} {y}");
        let (x, y) = zone(32747).forward(99.0, 0.0);
        assert!((x - 500_000.0).abs() < 1e-6 && (y - 10_000_000.0).abs() < 1e-6);
    }

    #[test]
    fn points_match_published_coordinates() {
        // From PROJ 9.8.1, through pyproj
        for (code, lon, lat, x, y) in [
            (32647, 99.8325, 19.9105, 587_135.335, 2_201_792.878),
            (32651, 123.8854, 10.3157, 596_944.370, 1_140_451.870),
            (32733, 18.4241, -33.9249, 816_557.796, 6_240_887.996),
        ] {
            let (ex, ey) = zone(code).forward(lon, lat);
            assert!(
                (ex - x).abs() < 0.01 && (ey - y).abs() < 0.01,
                "{code}: {ex} {ey}"
            );
        }
    }

    #[test]
    fn conversions_round_trip() {
        for (code, lon, lat) in [
            (32647, 97.3, 5.6),
            (32647, 105.6, 20.4),
            (32760, 179.9, -60.0),
        ] {
            let z = zone(code);
            let (x, y) = z.forward(lon, lat);
            let (back_lon, back_lat) = z.inverse(x, y);
            // 1e-8 degrees is about a millimeter, the accuracy of the series
            assert!(
                (back_lon - lon).abs() < 1e-8 && (back_lat - lat).abs() < 1e-8,
                "{code}: {} {}",
                back_lon - lon,
                back_lat - lat
            );
        }
    }

    #[test]
    fn other_codes_are_not_utm_zones() {
        assert_eq!(Zone::of_epsg(4326), None);
        assert_eq!(Zone::of_epsg(32661), None);
        assert_eq!(Zone::of_epsg(3857), None);
    }
}
