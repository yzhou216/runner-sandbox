//! Throwaway fuzzing of still pictures, sandbox only

use std::io::Cursor;

use image::{DynamicImage, GrayImage, ImageBuffer, ImageFormat, Rgb, RgbImage, Rgba, RgbaImage};

use super::{decoded, probe};
use crate::fuzz;

fn encoded(image: &DynamicImage, format: ImageFormat) -> Vec<u8> {
    let mut bytes = Cursor::new(Vec::new());
    image.write_to(&mut bytes, format).expect("the picture encodes");
    bytes.into_inner()
}

fn seeds() -> Vec<Vec<u8>> {
    let rgb = |width, height| {
        DynamicImage::ImageRgb8(RgbImage::from_fn(width, height, |x, y| {
            Rgb([(x * 7) as u8, (y * 11) as u8, ((x ^ y) * 5) as u8])
        }))
    };
    let rgba = DynamicImage::ImageRgba8(RgbaImage::from_fn(16, 8, |x, y| {
        Rgba([(x * 15) as u8, (y * 30) as u8, 90, (x * 16) as u8])
    }));
    let gray = DynamicImage::ImageLuma8(GrayImage::from_fn(13, 9, |x, y| image::Luma([(x * y) as u8])));
    let wide = DynamicImage::ImageRgba16(ImageBuffer::from_fn(8, 8, |x, y| {
        Rgba([(x * 8000) as u16, (y * 8000) as u16, 40000, 65535])
    }));
    vec![
        encoded(&rgb(16, 8), ImageFormat::Png),
        encoded(&rgb(48, 40), ImageFormat::Png),
        encoded(&rgba, ImageFormat::Png),
        encoded(&gray, ImageFormat::Png),
        encoded(&wide, ImageFormat::Png),
        encoded(&rgb(16, 8), ImageFormat::Jpeg),
        encoded(&rgb(64, 48), ImageFormat::Jpeg),
        encoded(&gray, ImageFormat::Jpeg),
    ]
}

#[test]
#[ignore]
fn fuzz_still() {
    fuzz::run("still", seeds(), false, |bytes| {
        let path = fuzz::saved(bytes, "png");
        let _ = probe(&path);
        let _ = decoded(&path);
    });
}
