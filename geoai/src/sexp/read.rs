// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

use std::{iter::Peekable, str::CharIndices, str::FromStr};

use anyhow::{Context, Error, Result, bail};

use super::Sexp;

/// Read the single S-expression written in `text`, in the syntax that
/// [`Display`](std::fmt::Display) writes.
///
/// Lists are written in parentheses or brackets, strings in double quotes
/// with backslash escapes, and comments run from `;` to the end of the line.
/// A number is written as Scheme writes a real number, such as `2`, `-0.5`,
/// `1e3`, `1/4`, or `+inf.0`, and any other atom is a symbol.  Quotes and
/// `#` syntax such as `#t` have no S-expression to stand for, so they are
/// errors.
impl FromStr for Sexp {
    type Err = Error;

    fn from_str(text: &str) -> Result<Self> {
        let mut reader = Reader {
            characters: text.char_indices().peekable(),
        };
        let sexp = reader.sexp()?;
        reader.skip_atmosphere();
        if let Some((position, _)) = reader.characters.peek() {
            bail!("unexpected text after the expression at byte {position}");
        }
        Ok(sexp)
    }
}

struct Reader<'a> {
    characters: Peekable<CharIndices<'a>>,
}

impl Reader<'_> {
    fn sexp(&mut self) -> Result<Sexp> {
        self.skip_atmosphere();
        let &(position, character) = self.characters.peek().context("expected an expression")?;
        match character {
            '(' | '[' => {
                self.characters.next();
                self.list(position, if character == '(' { ')' } else { ']' })
            }
            ')' | ']' => bail!("unexpected `{character}` at byte {position}"),
            '"' => {
                self.characters.next();
                self.string(position)
            }
            '\'' | '`' | ',' => {
                bail!("quotes are not supported, found `{character}` at byte {position}")
            }
            _ => {
                let atom = self.atom();
                if atom.starts_with('#') {
                    bail!("`{atom}` at byte {position} is not supported");
                }
                Ok(number(&atom).map_or(Sexp::Symbol(atom), Sexp::Number))
            }
        }
    }

    /// Items of a list opened at `start`, up to and including `close`.
    fn list(&mut self, start: usize, close: char) -> Result<Sexp> {
        let mut items = Vec::new();
        loop {
            self.skip_atmosphere();
            match self.characters.peek() {
                None => bail!("list opened at byte {start} is not closed"),
                Some(&(_, character)) if character == close => {
                    self.characters.next();
                    return Ok(Sexp::List(items));
                }
                Some(&(position, character @ (')' | ']'))) => {
                    bail!(
                        "expected `{close}` to close the list opened at byte {start}, found `{character}` at byte {position}"
                    )
                }
                Some(_) => items.push(self.sexp()?),
            }
        }
    }

    /// Rest of a string opened at `start`.
    fn string(&mut self, start: usize) -> Result<Sexp> {
        let mut string = String::new();
        loop {
            let (_, character) = self
                .characters
                .next()
                .with_context(|| format!("string opened at byte {start} is not closed"))?;
            match character {
                '"' => return Ok(Sexp::String(string)),
                '\\' => {
                    let (position, escaped) = self
                        .characters
                        .next()
                        .with_context(|| format!("string opened at byte {start} is not closed"))?;
                    string.push(match escaped {
                        'n' => '\n',
                        't' => '\t',
                        '\\' | '"' => escaped,
                        _ => bail!("unknown escape `\\{escaped}` at byte {}", position - 1),
                    });
                }
                _ => string.push(character),
            }
        }
    }

    /// Characters up to the next delimiter.
    fn atom(&mut self) -> String {
        let mut atom = String::new();
        while let Some(&(_, character)) = self.characters.peek() {
            if character.is_whitespace() || "()[]\";'`,".contains(character) {
                break;
            }
            atom.push(character);
            self.characters.next();
        }
        atom
    }

    /// Skip whitespace and comments.
    fn skip_atmosphere(&mut self) {
        while let Some(&(_, character)) = self.characters.peek() {
            if character == ';' {
                while self
                    .characters
                    .next_if(|&(_, character)| character != '\n')
                    .is_some()
                {}
            } else if character.is_whitespace() {
                self.characters.next();
            } else {
                break;
            }
        }
    }
}

/// Value of `atom` if it is written as a real number.
fn number(atom: &str) -> Option<f64> {
    match atom {
        "+inf.0" => return Some(f64::INFINITY),
        "-inf.0" => return Some(f64::NEG_INFINITY),
        "+nan.0" | "-nan.0" => return Some(f64::NAN),
        _ => {}
    }
    // Rust also reads names such as `inf` and `nan` as numbers
    let unsigned = atom.strip_prefix(['+', '-']).unwrap_or(atom);
    if !unsigned.starts_with(|character: char| character.is_ascii_digit() || character == '.') {
        return None;
    }
    match atom.split_once('/') {
        Some((numerator, denominator)) if !denominator.starts_with(['+', '-']) => {
            Some(integer(numerator)? / integer(denominator)?)
        }
        Some(_) => None,
        None => atom.parse().ok(),
    }
}

/// Value of `text` if it is written as an integer, with an optional sign.
fn integer(text: &str) -> Option<f64> {
    let digits = text.strip_prefix(['+', '-']).unwrap_or(text);
    let is_integer = !digits.is_empty() && digits.bytes().all(|byte| byte.is_ascii_digit());
    is_integer.then(|| text.parse().ok()).flatten()
}
