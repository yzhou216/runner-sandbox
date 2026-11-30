//! Throwaway fuzzing of the channel header readers, sandbox only

use crate::{back::audio::channels, fuzz};

fn chunk(id: &[u8; 4], body: &[u8]) -> Vec<u8> {
    let pad = vec![0; body.len() % 2];
    [
        id.as_slice(),
        &(body.len() as u32).to_le_bytes(),
        body,
        &pad,
    ]
    .concat()
}

fn fmt(tag: u16, channels: u16, extra: &[u8]) -> Vec<u8> {
    let body = [
        tag.to_le_bytes().as_slice(),
        &channels.to_le_bytes(),
        &48000_u32.to_le_bytes(),
        &(48000 * 2 * u32::from(channels)).to_le_bytes(),
        &(2 * channels).to_le_bytes(),
        &16_u16.to_le_bytes(),
        extra,
    ]
    .concat();
    chunk(b"fmt ", &body)
}

fn riff(chunks: &[Vec<u8>]) -> Vec<u8> {
    let body = [b"WAVE".to_vec(), chunks.concat()].concat();
    [
        b"RIFF".as_slice(),
        &(body.len() as u32).to_le_bytes(),
        &body,
    ]
    .concat()
}

fn flac(channels: u8) -> Vec<u8> {
    let info = [vec![0; 12], vec![(channels - 1) << 1], vec![0; 21]].concat();
    [b"fLaC".as_slice(), &[0x80, 0, 0, 34], &info].concat()
}

fn page(kind: u8, packet: &[u8]) -> Vec<u8> {
    [
        b"OggS".as_slice(),
        &[0, kind],
        &[0; 20],
        &[1, u8::try_from(packet.len()).expect("the packet fits a segment")],
        packet,
    ]
    .concat()
}

fn vorbis(channels: u8) -> Vec<u8> {
    [b"\x01vorbis".as_slice(), &[0; 4], &[channels], &[0; 18]].concat()
}

fn ogg_flac(channels: u8) -> Vec<u8> {
    let info = [vec![0; 12], vec![(channels - 1) << 1], vec![0; 21]].concat();
    [
        b"\x7fFLAC\x01\x00\x00\x01fLaC".as_slice(),
        &[0x80, 0, 0, 34],
        &info,
    ]
    .concat()
}

fn boxed(kind: &[u8; 4], content: &[u8]) -> Vec<u8> {
    let size = u32::try_from(content.len() + 8).expect("the box fits");
    [size.to_be_bytes().as_slice(), kind, content].concat()
}

fn sound(version: u16, channels: u16) -> Vec<u8> {
    let content = match version {
        2 => [
            vec![0; 8],
            2_u16.to_be_bytes().to_vec(),
            vec![0; 30],
            u32::from(channels).to_be_bytes().to_vec(),
            vec![0; 8],
        ],
        _ => [
            vec![0; 8],
            version.to_be_bytes().to_vec(),
            vec![0; 6],
            channels.to_be_bytes().to_vec(),
            vec![0; 10],
        ],
    }
    .concat();
    boxed(b"sowt", &content)
}

fn track(handler: &[u8; 4], entry: &[u8]) -> Vec<u8> {
    let hdlr = boxed(b"hdlr", &[&[0_u8; 8][..], handler, &[0; 12]].concat());
    let stsd = boxed(
        b"stsd",
        &[&[0_u8; 4][..], &1_u32.to_be_bytes(), entry].concat(),
    );
    let minf = boxed(b"minf", &boxed(b"stbl", &stsd));
    boxed(b"trak", &boxed(b"mdia", &[hdlr, minf].concat()))
}

fn movie(sound: usize, tracks: &[Vec<u8>]) -> Vec<u8> {
    [
        boxed(b"ftyp", b"qt  \0\0\0\0"),
        boxed(b"mdat", &vec![0; sound]),
        boxed(b"moov", &tracks.concat()),
    ]
    .concat()
}

fn seeds() -> Vec<Vec<u8>> {
    let video = track(b"vide", &boxed(b"avc1", &[0; 40]));
    let id3 = |size: [u8; 4], pad: usize| {
        [
            b"ID3\x04\x00\x00".as_slice(),
            &size,
            &vec![0; pad],
            &flac(6),
        ]
        .concat()
    };
    vec![
        riff(&[fmt(1, 2, &[]), chunk(b"data", &[0; 64])]),
        riff(&[chunk(b"LIST", b"INFOabc"), fmt(1, 6, &[]), chunk(b"data", &[0; 8])]),
        riff(&[fmt(0xfffe, 8, &[0; 24]), chunk(b"data", &[0; 64])]),
        flac(2),
        flac(8),
        id3([0, 0, 0, 20], 20),
        id3([0, 4, 0x22, 0x70], 70_000),
        page(2, &vorbis(2)),
        page(2, &ogg_flac(6)),
        [page(2, b"\x80theora\x03\x02\x01"), page(2, &vorbis(6)), page(0, &[0; 30])].concat(),
        movie(100, &[track(b"soun", &sound(0, 6))]),
        movie(70_000, &[video.clone(), track(b"soun", &sound(1, 2))]),
        movie(0, &[video, track(b"soun", &sound(2, 8))]),
        [boxed(b"ftyp", b"qt  "), vec![0, 0, 0, 1], b"moov".to_vec(), vec![0, 0, 0, 0, 0, 0, 0, 16]].concat(),
    ]
}

#[test]
#[ignore]
fn fuzz_channels() {
    fuzz::run("channels", seeds(), false, |bytes| {
        let path = fuzz::saved(bytes, "bin");
        let _ = channels::of(&path);
    });
}

#[test]
#[ignore]
fn fuzz_probe() {
    let mut seeds = seeds();
    seeds.push(riff(&[fmt(1, 2, &[]), chunk(b"data", &[0x10; 4096])]));
    seeds.push(riff(&[fmt(1, 1, &[]), chunk(b"data", &[0x80; 1024])]));
    fuzz::run("probe", seeds, false, |bytes| {
        let path = fuzz::saved(bytes, "wav");
        let _ = crate::back::audio::probe(&path);
    });
}
