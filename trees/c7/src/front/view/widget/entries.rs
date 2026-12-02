// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: GPL-3.0-or-later

//! Column of entries as tall as each other, of which only those near the
//! window are built
//!
//! The column is as tall as all its entries, and each lies where it would in
//! a column of them all, but the widget builds only the entries that lie in
//! view and a window of the same height above and below, under a spacer as
//! tall as the entries left out above them.  The entries are as tall as the
//! first, which the widget measures at every layout, and it builds them all
//! if one is not.  Where the entries lie is a matter of the scroll offset,
//! which a widget sees only as the part of itself that is in view when it
//! handles an event, so the widget keeps the range that it wants in its state
//! and asks for the layout again as soon as an entry in view lies outside
//! the range built, which iced does before it draws the next frame.

use std::ops::Range;

use iced::{
    Element, Event, Length, Rectangle, Renderer, Size, Theme, Vector,
    advanced::{
        Clipboard, Shell,
        layout::{self, Layout},
        mouse, overlay, renderer,
        widget::{
            Operation, Widget,
            tree::{self, Tree},
        },
    },
    widget::{column, space},
};

use crate::front::Message;

#[cfg(test)]
mod tests;

/// Entries that the first layout builds, before the widget has seen how many
/// are in view
const FIRST: usize = 24;

/// Makes the entries in a range
type Build<'a> = Box<dyn Fn(Range<usize>) -> Vec<Element<'a, Message>> + 'a>;

/// Returns the `count` entries that `build` makes for a range of them, with
/// `spacing` between them
pub fn entries<'a>(
    count: usize,
    spacing: f32,
    build: impl Fn(Range<usize>) -> Vec<Element<'a, Message>> + 'a,
) -> Element<'a, Message> {
    Element::new(Entries {
        count,
        spacing,
        build: Box::new(build),
        content: space().into(),
        tops: Vec::new(),
        built: 0..0,
    })
}

struct Entries<'a> {
    count: usize,
    spacing: f32,
    build: Build<'a>,
    /// Column of the entries that the widget has built
    content: Element<'a, Message>,
    /// Distance from the top of the column to the top of each entry, summed
    /// as a column sums them, to the last bit
    tops: Vec<f32>,
    built: Range<usize>,
}

/// What the widget keeps between views
#[derive(Default)]
struct State {
    /// Entries that the next layout builds, once an event has shown which
    /// entries are in view
    want: Option<Range<usize>>,
    /// Whether an entry was taller than the first, so that all are built
    whole: bool,
}

/// Returns the top of each of `count` entries `height` tall
fn stacked(count: usize, height: f32, spacing: f32) -> Vec<f32> {
    std::iter::successors(Some(0.0_f32), |&top| Some((top + height) + spacing))
        .take(count)
        .collect()
}

/// Returns the height of a spacer that puts the entry after it, and the
/// spacing between them, at `top` to the last bit
fn spacer(top: f32, spacing: f32) -> f32 {
    let guess = top - spacing;
    let near = |steps: i32| f32::from_bits(guess.to_bits().wrapping_add_signed(steps));
    (0..=4)
        .flat_map(|step| [near(step), near(-step)])
        .find(|&height| height + spacing == top)
        .unwrap_or(guess)
}

impl<'a> Entries<'a> {
    /// Returns the height of the first entry, as the text engine sets it
    fn measure(&self, renderer: &Renderer, limits: &layout::Limits) -> f32 {
        let mut first: Element<'a, Message> = column((self.build)(0..1)).into();
        let mut tree = Tree::empty();
        tree.diff_children(std::slice::from_ref(&first));
        first
            .as_widget_mut()
            .layout(&mut tree.children[0], renderer, limits)
            .size()
            .height
    }

    /// Builds the entries in `range` under a spacer and lays them out,
    /// telling whether each is as tall as `height`
    fn arrange(
        &mut self,
        tree: &mut Tree,
        renderer: &Renderer,
        limits: &layout::Limits,
        range: Range<usize>,
        height: f32,
    ) -> (layout::Node, bool) {
        let above = (range.start > 0).then(|| spacer(self.tops[range.start], self.spacing));
        let spaced: Vec<Element<'a, Message>> = above
            .map(|above| space().height(above).into())
            .into_iter()
            .chain((self.build)(range.clone()))
            .collect();
        self.built = range;
        self.content = column(spaced).spacing(self.spacing).into();
        tree.diff_children(std::slice::from_ref(&self.content));
        let node = self
            .content
            .as_widget_mut()
            .layout(&mut tree.children[0], renderer, limits);
        let uniform = node
            .children()
            .iter()
            .skip(usize::from(above.is_some()))
            .all(|entry| entry.size().height.to_bits() == height.to_bits());
        (node, uniform)
    }

    /// Returns the entries that lie in part between `from` and `to`, counted
    /// in pixels from the top of the column
    fn within(&self, from: f32, to: f32) -> Range<usize> {
        let first = self
            .tops
            .partition_point(|&top| top <= from)
            .saturating_sub(1);
        let end = self.tops.partition_point(|&top| top < to);
        first.min(end)..end
    }

    /// Returns where the column of the built entries lies
    fn column(layout: Layout<'_>) -> Layout<'_> {
        layout
            .children()
            .next()
            .expect("the layout holds the column of the built entries")
    }
}

impl Widget<Message, Theme, Renderer> for Entries<'_> {
    fn tag(&self) -> tree::Tag {
        tree::Tag::of::<State>()
    }

    fn state(&self) -> tree::State {
        tree::State::new(State::default())
    }

    fn diff(&self, _tree: &mut Tree) {
        // The column is built and diffed in the layout, where the entries are known
    }

    fn size(&self) -> Size<Length> {
        Size::new(Length::Shrink, Length::Shrink)
    }

    fn layout(
        &mut self,
        tree: &mut Tree,
        renderer: &Renderer,
        limits: &layout::Limits,
    ) -> layout::Node {
        let height = self.measure(renderer, limits);
        self.tops = stacked(self.count, height, self.spacing);
        let state = tree.state.downcast_ref::<State>();
        let whole = state.whole;
        let want = state.want.clone().unwrap_or(0..FIRST);
        let range = if whole {
            0..self.count
        } else {
            want.start.min(self.count)..want.end.min(self.count)
        };
        let (node, uniform) = self.arrange(tree, renderer, limits, range, height);
        let (node, whole) = if uniform || whole {
            (node, whole)
        } else {
            tree.state.downcast_mut::<State>().whole = true;
            (
                self.arrange(tree, renderer, limits, 0..self.count, height)
                    .0,
                true,
            )
        };
        // Every entry in a column of them all, as tall as it lays them out
        let total = if whole {
            node.size().height
        } else {
            self.tops.last().map_or(0.0, |top| top + height)
        };
        layout::Node::with_children(Size::new(node.size().width, total), vec![node])
    }

    fn draw(
        &self,
        tree: &Tree,
        renderer: &mut Renderer,
        theme: &Theme,
        style: &renderer::Style,
        layout: Layout<'_>,
        cursor: mouse::Cursor,
        viewport: &Rectangle,
    ) {
        self.content.as_widget().draw(
            &tree.children[0],
            renderer,
            theme,
            style,
            Self::column(layout),
            cursor,
            viewport,
        );
    }

    fn operate(
        &mut self,
        tree: &mut Tree,
        layout: Layout<'_>,
        renderer: &Renderer,
        operation: &mut dyn Operation,
    ) {
        self.content.as_widget_mut().operate(
            &mut tree.children[0],
            Self::column(layout),
            renderer,
            operation,
        );
    }

    fn update(
        &mut self,
        tree: &mut Tree,
        event: &Event,
        layout: Layout<'_>,
        cursor: mouse::Cursor,
        renderer: &Renderer,
        clipboard: &mut dyn Clipboard,
        shell: &mut Shell<'_, Message>,
        viewport: &Rectangle,
    ) {
        self.content.as_widget_mut().update(
            &mut tree.children[0],
            event,
            Self::column(layout),
            cursor,
            renderer,
            clipboard,
            shell,
            viewport,
        );
        // The viewport is the part of the column in view, in the layout of the window
        let top = viewport.y - layout.bounds().y;
        let seen = self.within(top, top + viewport.height);
        if seen.start < self.built.start || seen.end > self.built.end {
            tree.state.downcast_mut::<State>().want =
                Some(self.within(top - viewport.height, top + 2.0 * viewport.height));
            shell.invalidate_layout();
            shell.request_redraw();
        }
    }

    fn mouse_interaction(
        &self,
        tree: &Tree,
        layout: Layout<'_>,
        cursor: mouse::Cursor,
        viewport: &Rectangle,
        renderer: &Renderer,
    ) -> mouse::Interaction {
        self.content.as_widget().mouse_interaction(
            &tree.children[0],
            Self::column(layout),
            cursor,
            viewport,
            renderer,
        )
    }

    fn overlay<'b>(
        &'b mut self,
        tree: &'b mut Tree,
        layout: Layout<'b>,
        renderer: &Renderer,
        viewport: &Rectangle,
        translation: Vector,
    ) -> Option<overlay::Element<'b, Message, Theme, Renderer>> {
        self.content.as_widget_mut().overlay(
            &mut tree.children[0],
            Self::column(layout),
            renderer,
            viewport,
            translation,
        )
    }
}
