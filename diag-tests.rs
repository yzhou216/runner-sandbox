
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

#[cfg(test)]
mod diag2 {
    use super::*;
    use iced::advanced::{layout::Layout as Placed, text::Paragraph as _};
    use iced::font::Weight;

    fn dump(layout: Placed<'_>, depth: usize) {
        println!("DIAG2 {}{:?}", "  ".repeat(depth), layout.bounds());
        layout.children().for_each(|child| dump(child, depth + 1));
    }

    #[test]
    fn number_cells() {
        let room = 420.0_f32;
        let app = App {
            workspace: fresh(cues(220, true)),
            ..App::default()
        };
        let layout = Rc::new(Layout::of(&app.workspace, app.current()));
        let columns = fitting(&app, &layout, room);
        let counting = columns.iter().all(|&(column, _)| column != Column::Target);
        let table = table_of(&app, &layout, &columns, counting, Header::Blank, layout.rows())
            .padding_y(0);
        let rig = Rig::sized(table.into(), Size::new(room, f32::INFINITY));
        let root = rig.layout();
        let cells: Vec<_> = root.children().skip(columns.len()).collect();
        for row in [12, 17, 22] {
            println!("DIAG2 row {row} number {:?}", layout.rows()[row].number);
            dump(cells[row * columns.len()], 0);
        }
        println!("DIAG2 RADIO {}", crate::front::view::cue_table::RADIO);
        for text in ["xa\u{672c}\u{e9}e_", "xx-a\u{672c}-", "/\u{65e5}", "0123456"] {
            let unbounded = super::super::paragraph(text, f32::INFINITY, Weight::Normal);
            println!("DIAG2 {text:?} min_width {} min_bounds {:?}", unbounded.min_width(), unbounded.min_bounds());
            for width in [86.7_f32, 60.0, 40.0, 30.0, 20.0] {
                let p = super::super::paragraph(text, width, Weight::Normal);
                println!("DIAG2   in {width}: {:?}", p.min_bounds());
            }
        }
    }
}
