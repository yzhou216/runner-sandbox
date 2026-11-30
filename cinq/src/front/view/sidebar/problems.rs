// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Warnings of the sidebar: a header that counts them and the first few,
//! each of which selects what it is about when pressed

use iced::{
    Element, Fill, Theme,
    widget::{column, text, text::Wrapping},
};

use super::super::{
    SPACING, button,
    devices::named,
    faults::{self, Warning},
    format, warnings,
};
use crate::{
    back::one_line,
    front::{App, Message},
};

/// Most warnings that the sidebar lists, so that the Default device list
/// below them stays in view, the rest being counted in a line of their own
const WARNINGS: usize = 3;

/// A line of the list, which becomes an element only when it is shown, so
/// that the lines that are counted and left out cost no widget
pub(super) enum Line {
    /// Text in the color of a warning or a fault
    Plain(String, fn(&Theme) -> text::Style),
    /// Text that answers its message when pressed
    Press(String, Message),
}

impl Line {
    fn element(self) -> Element<'static, Message> {
        match self {
            Self::Plain(told, style) => text(told).style(style).into(),
            Self::Press(told, message) => pressing(told, message),
        }
    }
}

pub(super) fn header(app: &App) -> Element<'_, Message> {
    let count = warnings(app);
    text(format!("Warnings ({count})"))
        .style(if count > 0 {
            text::warning
        } else {
            text::default
        })
        .into()
}

pub(super) fn list(app: &App) -> Option<Element<'_, Message>> {
    let (shown, left) = limited(lines(app));
    let more: Option<Element<'static, Message>> =
        (left > 0).then(|| text(format!("and {left} more")).style(text::warning).into());
    (!shown.is_empty()).then(|| {
        column(shown.into_iter().map(Line::element).chain(more))
            .spacing(SPACING)
            .into()
    })
}

/// Returns every line of the list in its order, lazily, so that `limited`
/// keeps the first few and counts the rest without a widget for any of them
pub(super) fn lines(app: &App) -> impl Iterator<Item = Line> + '_ {
    outputs_failing(app)
        .chain(network(app))
        .chain(stage(app))
        .chain(files(app))
        .chain(ignored(app))
        .chain(settings(app))
        .chain(cues(app))
}

fn outputs_failing(app: &App) -> impl Iterator<Item = Line> + '_ {
    faults::warnings(app).into_iter().map(|warning| {
        let told = match &warning {
            Warning::Device {
                device,
                fault,
                outputs: affected,
            } => {
                let state = fault.state().to_lowercase();
                let reason = fault
                    .reason()
                    .map(|reason| format!(": {reason}"))
                    .unwrap_or_default();
                let count = format::count(affected.len(), "output");
                format!("{}: {state} ({count}){reason}", named(app, device))
            }
            Warning::Channels { output, fault } => {
                format!(
                    "{}: {}",
                    one_line(&output.name),
                    fault.state().to_lowercase()
                )
            }
        };
        Line::Press(told, Message::InspectOutput(warning.output()))
    })
}

fn network(app: &App) -> impl Iterator<Item = Line> + '_ {
    app.problems
        .network
        .iter()
        .filter_map(|(id, problem)| {
            app.workspace
                .cue(*id)
                .map(|cue| Line::Press(format!("{cue}: {problem}"), Message::Select(cue.id)))
        })
        .chain(
            app.problems
                .light
                .iter()
                .map(|problem| Line::Plain(format!("Light output: {problem}"), text::danger)),
        )
        .chain(
            app.problems
                .osc
                .iter()
                .map(|problem| Line::Plain(problem.to_owned(), text::danger)),
        )
        .chain(app.problems.crashed.iter().map(|worker| {
            Line::Plain(
                format!("{}: internal error", capitalized(worker)),
                text::danger,
            )
        }))
}

fn stage(app: &App) -> impl Iterator<Item = Line> + '_ {
    app.stage
        .missing(&app.workspace)
        .then(|| Line::Plain("Stage window closed".to_owned(), text::warning))
        .into_iter()
}

fn files(app: &App) -> impl Iterator<Item = Line> + '_ {
    [&app.problems.file, &app.problems.keep, &app.problems.device]
        .into_iter()
        .flatten()
        .map(|problem| Line::Plain(problem.to_owned(), text::warning))
}

/// Returns the latest ignored OSC command alone, whatever the flood
fn ignored(app: &App) -> impl Iterator<Item = Line> + '_ {
    app.problems
        .osc_ignored
        .iter()
        .map(|line| Line::Plain(line.to_owned(), text::warning))
}

fn settings(app: &App) -> impl Iterator<Item = Line> + '_ {
    app.config
        .warnings()
        .map(|warning| Line::Plain(warning, text::warning))
}

fn cues(app: &App) -> impl Iterator<Item = Line> + '_ {
    let workspace = &app.workspace;
    let problems = workspace
        .problems()
        .map(|(cue, problem)| Line::Press(format!("{cue}: {problem}"), Message::Select(cue.id)));
    let stranded = workspace.stranded().map(|cue| {
        Line::Press(
            format!("{cue}: sends to no output"),
            Message::Select(cue.id),
        )
    });
    let unlit = workspace
        .unlit_cues()
        .map(|(cue, unlit)| Line::Press(format!("{cue}: {unlit}"), Message::Select(cue.id)));
    problems.chain(stranded).chain(unlit)
}

/// Returns a warning that `message` answers when it is pressed.  A word that
/// no space breaks, as the ID of a device is, breaks within itself rather than
/// being cut.
fn pressing(told: String, message: Message) -> Element<'static, Message> {
    button(text(told).wrapping(Wrapping::WordOrGlyph))
        .on_press(message)
        .width(Fill)
        .into()
}

/// Splits `warnings` into the first that the sidebar lists and how many it
/// leaves out, which is never exactly one, since the line that counts it
/// takes as much room as the warning does.  Only the first few are kept, and
/// the rest are counted in the same pass.
pub(super) fn limited<T>(warnings: impl IntoIterator<Item = T>) -> (Vec<T>, usize) {
    let mut warnings = warnings.into_iter();
    let head: Vec<T> = warnings.by_ref().take(WARNINGS + 1).collect();
    let total = head.len() + warnings.count();
    let shown = if total == WARNINGS + 1 {
        total
    } else {
        WARNINGS
    };
    (
        head.into_iter().take(shown).collect(),
        total.saturating_sub(shown),
    )
}

/// Returns `name` with its first letter in upper case
fn capitalized(name: &str) -> String {
    let mut letters = name.chars();
    letters
        .next()
        .map(|first| first.to_uppercase().chain(letters).collect())
        .unwrap_or_default()
}
