//! The Rust port of `check_shaders.py`.
//!
//! Replace each `unimplemented!` with the port of the source function. Return `Err` where
//! the source throws or raises: the caller gets an error there too. After changing a
//! signature, run `rust-anything refresh` to regenerate the bindings. `rust-anything diff` checks
//! behavior against what the source recorded.

#![forbid(unsafe_code)]

/// Python's `\w`, for the word boundaries: alphanumeric or underscore.
fn is_word(c: char) -> bool {
    c.is_alphanumeric() || c == '_'
}

/// `\b` before a match that starts with a word character.
fn left_ok(text: &str, at: usize) -> bool {
    text[..at].chars().next_back().is_none_or(|c| !is_word(c))
}

/// `\b` after a match.
fn right_ok(text: &str, at: usize) -> bool {
    text[at..].chars().next().is_none_or(|c| !is_word(c))
}

/// `COMMENTS.sub("", text)`: `//[^\n]*` or `/\*.*?\*/`, leftmost match first, the block's shortest close.
fn strip_comments(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut out = String::with_capacity(text.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'/' && bytes.get(i + 1) == Some(&b'/') {
            // The line comment ends before the newline, which stays.
            i = text[i..].find('\n').map_or(bytes.len(), |n| i + n);
        } else if bytes[i] == b'/' && bytes.get(i + 1) == Some(&b'*') {
            match text[i + 2..].find("*/") {
                Some(n) => i += 2 + n + 2,
                // No close: the alternative fails here, and the scan moves on one character.
                None => {
                    out.push('/');
                    i += 1;
                }
            }
        } else {
            let c = text[i..].chars().next().unwrap_or(' ');
            out.push(c);
            i += c.len_utf8();
        }
    }
    out
}

/// One of `UINT32`'s alternatives at `i`, ending just past its match, before the right `\b`.
fn uint32_at(text: &str, i: usize) -> Option<usize> {
    let rest = &text[i..];
    let mut end = None;
    if let Some(hex) = rest.strip_prefix("0x") {
        let n: usize = hex
            .chars()
            .take_while(char::is_ascii_hexdigit)
            .map(char::len_utf8)
            .sum();
        if n > 0 && hex[n..].starts_with('u') {
            end = Some(i + 2 + n + 1);
        }
    }
    if end.is_none() {
        let mut n = 0;
        let mut count = 0;
        for c in rest.chars() {
            if !c.is_numeric() {
                break;
            }
            n += c.len_utf8();
            count += 1;
        }
        if count >= 6 && rest[n..].starts_with('u') {
            end = Some(i + n + 1);
        }
    }
    if end.is_none() {
        for lit in ["floatBitsToUint", "uintBitsToFloat"] {
            if rest.starts_with(lit) {
                end = Some(i + lit.len());
                break;
            }
        }
    }
    end.filter(|&e| right_ok(text, e))
}

/// `UINT32.search(code)`: the start of its leftmost match.
fn find_uint32(code: &str) -> Option<usize> {
    (0..code.len())
        .filter(|&i| code.is_char_boundary(i))
        .find(|&i| left_ok(code, i) && uint32_at(code, i).is_some())
}

/// Whitespace at least `min` long, skipped: Python's `\s{min,}`.
fn skip_ws(text: &str, min: usize) -> Option<&str> {
    let n: usize = text
        .chars()
        .take_while(|c| c.is_whitespace())
        .map(char::len_utf8)
        .sum();
    (n >= min).then(|| &text[n..])
}

/// `HIGHP_INT.search(text)`: `precision\s+highp\s+int\s*;` anywhere.
fn has_highp_int(text: &str) -> bool {
    let mut rest = text;
    while let Some(at) = rest.find("precision") {
        let found = skip_ws(&rest[at + "precision".len()..], 1)
            .and_then(|s| s.strip_prefix("highp"))
            .and_then(|s| skip_ws(s, 1))
            .and_then(|s| s.strip_prefix("int"))
            .is_some_and(|s| s.trim_start().starts_with(';'));
        if found {
            return true;
        }
        rest = &rest[at + 1..];
    }
    false
}

/// The Python type name of a bridged value, for the TypeError text.
fn py_type(v: &serde_json::Value) -> &'static str {
    match v {
        serde_json::Value::Null => "NoneType",
        serde_json::Value::Bool(_) => "bool",
        serde_json::Value::Number(n) if n.is_f64() => "float",
        serde_json::Value::Number(_) => "int",
        serde_json::Value::String(_) => "str",
        serde_json::Value::Array(_) => "list",
        serde_json::Value::Object(_) => "dict",
    }
}

/// Port of `int_precision_late` (`check_shaders.py:136`).
pub fn int_precision_late(text: serde_json::Value) -> Result<serde_json::Value, String> {
    let text = match &text {
        serde_json::Value::String(s) => s,
        other => {
            return Err(format!(
                "TypeError: expected string or bytes-like object, got '{}'",
                py_type(other)
            ));
        }
    };
    let code = strip_comments(text);
    Ok(serde_json::Value::Bool(match find_uint32(&code) {
        Some(at) => !has_highp_int(&code[..at]),
        None => false,
    }))
}
