// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: 0BSD OR CC0-1.0

use zune_jpeg::JpegDecoder;

fn main() {
    let data = std::fs::read(std::env::args().nth(1).unwrap()).unwrap();
    let mut d = JpegDecoder::new(std::io::Cursor::new(data));
    match d.decode() {
        Ok(p) => println!("decoded {} bytes", p.len()),
        Err(e) => println!("error: {e:?}"),
    }
}
