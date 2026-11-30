
#[cfg(test)]
mod diag {
    use super::*;
    use crate::front::view::cue_table::cells::{name_text, state_lines};

    #[test]
    fn where_the_rows_differ() {
        let room = 420.0_f32;
        let app = App {
            workspace: fresh(cues(220, true)),
            ..App::default()
        };
        let layout = Rc::new(Layout::of(&app.workspace, app.current()));
        let columns = fitting(&app, &layout, room);
        let counting = columns.iter().all(|&(column, _)| column != Column::Target);
        println!("DIAG columns {:?} counting {counting}", columns.iter().map(|c| c.1).collect::<Vec<_>>());
        let worked = heights(&app, &layout, &columns, room, counting).expect("prediction");
        let table = table_of(&app, &layout, &columns, counting, Header::Blank, layout.rows())
            .padding_y(0);
        let rig = Rig::sized(table.into(), Size::new(room, f32::INFINITY));
        let root = rig.layout();
        let cells: Vec<_> = root.children().skip(columns.len()).collect();
        let failing = crate::front::faults::failing(&app);
        let rows = layout.rows();
        let mut shown = 0;
        for (row, chunk) in cells.chunks(columns.len()).enumerate() {
            let laid = chunk.iter().map(|c| c.bounds().height).fold(0.0, f32::max);
            let (_, height) = worked.span(row).unwrap();
            if laid != height && shown < 4 {
                shown += 1;
                let cue = rows[row];
                println!("DIAG row {row} worked {height} laid {laid}");
                println!("DIAG cue {cue:?}");
                println!("DIAG name {:?}", name_text(&app, &layout, cue, counting));
                println!(
                    "DIAG target {:?}",
                    Column::Target.text(&app.workspace, &layout.groups, layout.patched(), cue)
                );
                println!("DIAG state {:?}", state_lines(&app, &layout, cue, &failing).iter().map(|s| s.0.clone()).collect::<Vec<_>>());
                chunk.iter().for_each(|c| println!("DIAG cell {:?}", c.bounds()));
            }
        }
    }
}
