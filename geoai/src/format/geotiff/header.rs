// SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! What the header of a GeoTIFF says about how its samples are stored and
//! what they mean, read without decoding any pixels, so that a file of any
//! size can be described before it is used.

use std::{fs::File, path::Path, sync::Arc};

use anyhow::Result;
use tiff::tags::Tag;

use super::read::{self, TiffDecoder};

const GDAL_METADATA: Tag = Tag::Unknown(42112);

/// Facts of the first image of a GeoTIFF that geoai does not apply itself.
#[derive(Clone, Debug, PartialEq)]
pub struct Header {
    /// Type of each sample, such as `u16` or `f32`
    pub sample_type: String,
    pub bands: u16,
    /// GDAL nodata value as written in the file
    pub nodata: Option<String>,
    /// GDAL scale and offset: the value a sample stands for is
    /// `sample * scale + offset`, which geoai does not compute
    pub scale: Option<f64>,
    pub offset: Option<f64>,
    /// GDAL band description
    pub description: Option<String>,
    /// Compression, such as `LZW` or `ZSTD`, and its predictor if any
    pub compression: String,
    /// Width and height of each tile, or None for strips
    pub tile: Option<(u32, u32)>,
}

/// Header of the GeoTIFF at `path`.
pub fn read_header(path: impl AsRef<Path>) -> Result<Header> {
    let mut decoder = read::open(&Arc::new(File::open(path)?))?;
    let first = |decoder: &mut TiffDecoder, tag| -> Result<Option<u16>> {
        Ok(decoder
            .find_tag_unsigned_vec::<u16>(tag)?
            .and_then(|values| values.first().copied()))
    };
    let bits = first(&mut decoder, Tag::BitsPerSample)?.unwrap_or(1);
    let format = first(&mut decoder, Tag::SampleFormat)?.unwrap_or(1);
    let bands = first(&mut decoder, Tag::SamplesPerPixel)?.unwrap_or(1);
    let compression = first(&mut decoder, Tag::Compression)?.unwrap_or(1);
    let predictor = first(&mut decoder, Tag::Predictor)?.unwrap_or(1);
    let tile = match decoder.find_tag_unsigned::<u32>(Tag::TileWidth)? {
        Some(width) => decoder
            .find_tag_unsigned::<u32>(Tag::TileLength)?
            .map(|height| (width, height)),
        None => None,
    };
    let metadata = match decoder.find_tag(GDAL_METADATA)? {
        Some(value) => value.into_string()?,
        None => String::new(),
    };
    let number = |role| item(&metadata, role).and_then(|text| text.trim().parse().ok());
    Ok(Header {
        sample_type: sample_type(format, bits),
        bands,
        nodata: read::nodata(&mut decoder)?,
        scale: number("scale"),
        offset: number("offset"),
        description: item(&metadata, "description").map(str::to_owned),
        compression: compression_name(compression, predictor),
        tile,
    })
}

/// Text of the first item of GDAL's metadata XML with role `role`, such as
/// `<Item name="SCALE" sample="0" role="scale">0.0001</Item>`.
fn item<'a>(metadata: &'a str, role: &str) -> Option<&'a str> {
    let start = metadata.find(&format!("role=\"{role}\""))?;
    let rest = &metadata[start..];
    let text = &rest[rest.find('>')? + 1..];
    Some(&text[..text.find("</Item>")?])
}

fn sample_type(format: u16, bits: u16) -> String {
    let kind = match format {
        1 => "u",
        2 => "i",
        3 => "f",
        _ => return format!("{bits}-bit samples of SampleFormat {format}"),
    };
    format!("{kind}{bits}")
}

fn compression_name(code: u16, predictor: u16) -> String {
    let name = match code {
        1 => "none".to_owned(),
        5 => "LZW".to_owned(),
        7 => "JPEG".to_owned(),
        8 | 32946 => "DEFLATE".to_owned(),
        32773 => "PackBits".to_owned(),
        34887 => "LERC".to_owned(),
        34925 => "LZMA".to_owned(),
        50000 => "ZSTD".to_owned(),
        50001 => "WebP".to_owned(),
        other => format!("compression {other}"),
    };
    match predictor {
        2 => format!("{name}, horizontal predictor"),
        3 => format!("{name}, floating-point predictor"),
        _ => name,
    }
}

#[cfg(test)]
mod tests {
    use super::item;

    #[test]
    fn items_are_found_by_role() {
        let metadata = "<GDALMetadata>\n  <Item name=\"OFFSET\" sample=\"0\" role=\"offset\">0</Item>\n  \
                        <Item name=\"SCALE\" sample=\"0\" role=\"scale\">0.0001</Item>\n</GDALMetadata>";
        assert_eq!(item(metadata, "scale"), Some("0.0001"));
        assert_eq!(item(metadata, "offset"), Some("0"));
        assert_eq!(item(metadata, "description"), None);
    }
}
