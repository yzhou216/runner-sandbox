// SPDX-FileCopyrightText: 2026 ParrotGaming <31054631+ParrotGaming@users.noreply.github.com>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! S-expressions read from text.

use anyhow::Result;
use geoai::sexp::Sexp;

fn symbol(name: &str) -> Sexp {
    Sexp::Symbol(name.to_owned())
}

#[test]
fn reads_numbers_symbols_strings_and_lists() -> Result<()> {
    let sexp: Sexp = r#"
        ; comments are skipped
        (cond [(< pga 50) 2]
              (else -0.5 1e3 1/4 "a \"quoted\"\n" + - ... inf))"#
        .parse()?;
    let clause = Sexp::List(vec![
        Sexp::List(vec![symbol("<"), symbol("pga"), Sexp::Number(50.0)]),
        Sexp::Number(2.0),
    ]);
    let alternative = Sexp::List(vec![
        symbol("else"),
        Sexp::Number(-0.5),
        Sexp::Number(1000.0),
        Sexp::Number(0.25),
        Sexp::String("a \"quoted\"\n".to_owned()),
        symbol("+"),
        symbol("-"),
        symbol("..."),
        symbol("inf"),
    ]);
    assert_eq!(sexp, Sexp::List(vec![symbol("cond"), clause, alternative]));
    Ok(())
}

#[test]
fn reads_what_display_writes() -> Result<()> {
    let sexp = Sexp::List(vec![
        symbol("if"),
        Sexp::Number(f64::INFINITY),
        Sexp::Number(f64::NEG_INFINITY),
        Sexp::String("text".to_owned()),
        Sexp::List(vec![]),
    ]);
    assert_eq!(sexp.to_string().parse::<Sexp>()?, sexp);
    let nan: Sexp = "+nan.0".parse()?;
    assert!(nan.as_number().is_some_and(f64::is_nan));
    Ok(())
}

#[test]
fn invalid_text_is_rejected() {
    [
        ("", "expected an expression"),
        ("(+ 1 2", "list opened at byte 0 is not closed"),
        ("(+ 1 2]", "expected `)`"),
        (")", "unexpected `)`"),
        ("a b", "unexpected text after the expression at byte 2"),
        ("\"open", "string opened at byte 0 is not closed"),
        ("\"\\q\"", "unknown escape"),
        ("'a", "quotes are not supported"),
        ("#t", "`#t` at byte 0 is not supported"),
    ]
    .into_iter()
    .for_each(|(text, message)| {
        let error = format!("{:#}", text.parse::<Sexp>().unwrap_err());
        assert!(error.contains(message), "{text}: {error}");
    });
}
