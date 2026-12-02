// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

// Relocating the workspace on the interface thread when a save ends, which
// only this tree does
fn extra(workspace: &Workspace, directory: &Path) {
    let relocated = times(20, || {
        std::hint::black_box(workspace.clone().relocated(directory));
    });
    println!("relocate_ms {}", ms(&relocated));
}
