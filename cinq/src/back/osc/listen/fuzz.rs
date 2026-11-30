//! Throwaway fuzzing of incoming OSC packets, sandbox only

use std::net::{IpAddr, Ipv4Addr};

use super::{commands, incoming};
use crate::{
    back::osc::{self, tests::bundle},
    fuzz,
};

fn seeds() -> Vec<Vec<u8>> {
    let texts = [
        "/go",
        "/panic",
        "/pause",
        "/resume",
        "/cue/1/start",
        "/cue/2.5/stop 1",
        "/cue/3/pause 0",
        "/workspace/abc/cue/1/resume",
        "/playhead/4",
        r#"/cue/1/start 7 2.5 "Act 1""#,
        "/unknown/thing 1 2 3",
    ];
    let messages: Vec<Vec<u8>> = texts
        .iter()
        .map(|text| osc::packet(text).expect("the message encodes"))
        .collect();
    let tags = [
        &b"/x\0\0,iTFNIhdtbsScrm[]f\0\0\0"[..],
        &[0, 0, 0, 5],
        &[0; 8],
        &[0; 8],
        &[0; 8],
        &[0; 8],
        &[0, 0, 0, 3],
        b"abc\0",
        b"hi\0\0",
        b"hi\0\0",
        &[0; 4],
        &[0; 4],
        &[0; 4],
        &[0; 4],
        &[0; 4],
    ]
    .concat();
    let refs: Vec<&[u8]> = messages.iter().map(Vec::as_slice).collect();
    let inner = bundle(&refs[..3]);
    let nested = bundle(&[&refs[0], &inner, &tags]);
    messages
        .iter()
        .cloned()
        .chain([tags.clone(), bundle(&refs), nested, bundle(&[]), inner])
        .collect()
}

#[test]
#[ignore]
fn fuzz_osc() {
    fuzz::run("osc", seeds(), false, |bytes| {
        let bytes = &bytes[..bytes.len().min(65535)];
        if let Some(messages) = incoming::packet(bytes) {
            messages.iter().for_each(|message| {
                let _ = message.reading();
            });
        }
        let _ = commands(bytes, IpAddr::V4(Ipv4Addr::LOCALHOST));
    });
}
