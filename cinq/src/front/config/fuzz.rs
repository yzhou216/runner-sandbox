//! Throwaway fuzzing of config.toml, sandbox only

use super::{Config, parse};
use crate::fuzz;

fn seeds() -> Vec<Vec<u8>> {
    let page = include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/man/cinq.5.scd"));
    page.split("```")
        .skip(1)
        .step_by(2)
        .map(|block| block.as_bytes().to_vec())
        .chain([
            b"audio_device = \"Speakers\"\nkeymap = \"vi\"\nready_ahead = 3.5\nosc_listen = \"0.0.0.0:53000\"\n\n[keys]\nj = \"down\"\n".to_vec(),
            b"# Settings of cinq\n".to_vec(),
            b"[keymaps.mine]\nbase = \"vi\"\n\n[keymaps.mine.keys]\n\"<C-x>\" = \"go\"\n".to_vec(),
        ])
        .collect()
}

#[test]
#[ignore]
fn fuzz_config() {
    fuzz::run("config", seeds(), true, |bytes| {
        let text = String::from_utf8_lossy(bytes).into_owned();
        let (keymap, sound, osc_listen, problems) = parse(&text);
        let config = Config {
            keymap,
            sound,
            osc_listen,
            text: Some(text),
            problems,
            ..Config::default()
        };
        config.warnings().for_each(drop);
        config.reports().for_each(|report| {
            let _ = format!("{report:?}");
        });
    });
}
