//! Minimal zero-dependency JSON parser and SHA-256 format converters.
//!
//! `crates/coffee` keeps its dependency tree tiny so Nix vendoring stays fast
//! and self-contained. Only GitHub release responses and `nix store prefetch-file
//! --json` output are parsed here, so a small recursive-descent parser covers
//! everything `up` needs without pulling `serde_json` into `Cargo.lock`.

use std::fmt;

/// A parsed JSON value.
#[derive(Debug, Clone, PartialEq)]
pub enum JsonValue {
    Null,
    Bool(bool),
    Number(f64),
    String(String),
    Array(Vec<JsonValue>),
    Object(Vec<(String, JsonValue)>),
}

impl JsonValue {
    /// Look up a field on a JSON object (returns the first matching key).
    pub fn get(&self, key: &str) -> Option<&JsonValue> {
        let JsonValue::Object(entries) = self else {
            return None;
        };
        entries.iter().find_map(|(k, v)| (k == key).then_some(v))
    }

    /// Return the underlying string slice if this value is a JSON string.
    pub fn as_str(&self) -> Option<&str> {
        match self {
            JsonValue::String(s) => Some(s.as_str()),
            _ => None,
        }
    }

    /// Return the underlying slice if this value is a JSON array.
    pub fn as_array(&self) -> Option<&[JsonValue]> {
        match self {
            JsonValue::Array(items) => Some(items.as_slice()),
            _ => None,
        }
    }
}

/// Error returned when JSON input is malformed.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ParseError {
    message: String,
    offset: usize,
}

impl fmt::Display for ParseError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "JSON parse error at byte {}: {}",
            self.offset, self.message
        )
    }
}

/// Parse a JSON document into a [`JsonValue`].
pub fn parse(input: &str) -> Result<JsonValue, ParseError> {
    let mut parser = Parser {
        bytes: input.as_bytes(),
        pos: 0,
    };
    let value = parser.parse_value()?;
    parser.skip_ws();
    if parser.pos != parser.bytes.len() {
        return Err(parser.err("trailing characters after JSON value"));
    }
    Ok(value)
}

struct Parser<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl Parser<'_> {
    fn err(&self, message: impl Into<String>) -> ParseError {
        ParseError {
            message: message.into(),
            offset: self.pos,
        }
    }

    fn peek(&self) -> Option<u8> {
        self.bytes.get(self.pos).copied()
    }

    fn next(&mut self) -> Option<u8> {
        let byte = self.peek()?;
        self.pos += 1;
        Some(byte)
    }

    fn skip_ws(&mut self) {
        while matches!(self.peek(), Some(b' ' | b'\t' | b'\n' | b'\r')) {
            self.pos += 1;
        }
    }

    fn expect_bytes(&mut self, literal: &[u8]) -> Result<(), ParseError> {
        for &expected in literal {
            if self.next() != Some(expected) {
                return Err(self.err(format!("expected `{}`", String::from_utf8_lossy(literal))));
            }
        }
        Ok(())
    }

    fn parse_value(&mut self) -> Result<JsonValue, ParseError> {
        self.skip_ws();
        match self.peek() {
            Some(b'n') => {
                self.expect_bytes(b"null")?;
                Ok(JsonValue::Null)
            }
            Some(b't') => {
                self.expect_bytes(b"true")?;
                Ok(JsonValue::Bool(true))
            }
            Some(b'f') => {
                self.expect_bytes(b"false")?;
                Ok(JsonValue::Bool(false))
            }
            Some(b'"') => self.parse_string().map(JsonValue::String),
            Some(b'[') => self.parse_array(),
            Some(b'{') => self.parse_object(),
            Some(b'-' | b'0'..=b'9') => self.parse_number(),
            Some(other) => Err(self.err(format!("unexpected byte '{}'", other as char))),
            None => Err(self.err("unexpected end of JSON input")),
        }
    }

    fn parse_string(&mut self) -> Result<String, ParseError> {
        if self.next() != Some(b'"') {
            return Err(self.err("expected '\"'"));
        }

        let mut out = String::new();
        loop {
            match self.next() {
                Some(b'"') => return Ok(out),
                Some(b'\\') => match self.next() {
                    Some(b'"') => out.push('"'),
                    Some(b'\\') => out.push('\\'),
                    Some(b'/') => out.push('/'),
                    Some(b'b') => out.push('\u{0008}'),
                    Some(b'f') => out.push('\u{000c}'),
                    Some(b'n') => out.push('\n'),
                    Some(b'r') => out.push('\r'),
                    Some(b't') => out.push('\t'),
                    Some(b'u') => {
                        let code = self.parse_hex4()?;
                        if (0xD800..=0xDBFF).contains(&code) {
                            if self.next() != Some(b'\\') || self.next() != Some(b'u') {
                                return Err(self.err("unpaired high UTF-16 surrogate"));
                            }
                            let low = self.parse_hex4()?;
                            if !(0xDC00..=0xDFFF).contains(&low) {
                                return Err(self.err("invalid low UTF-16 surrogate"));
                            }
                            let combined = 0x10000
                                + (((u32::from(code) - 0xD800) << 10) | (u32::from(low) - 0xDC00));
                            let ch = char::from_u32(combined)
                                .ok_or_else(|| self.err("invalid Unicode scalar"))?;
                            out.push(ch);
                        } else {
                            let ch = char::from_u32(u32::from(code))
                                .ok_or_else(|| self.err("invalid Unicode scalar"))?;
                            out.push(ch);
                        }
                    }
                    _ => return Err(self.err("invalid JSON escape sequence")),
                },
                Some(b) if b < 0x20 => {
                    return Err(self.err("unescaped control character in string"));
                }
                Some(b) if b < 0x80 => out.push(b as char),
                Some(first) => {
                    // Decode multi-byte UTF-8 sequence starting at `first`.
                    let start = self.pos - 1;
                    let width = utf8_width(first).ok_or_else(|| self.err("invalid UTF-8 lead"))?;
                    let end = start + width;
                    if end > self.bytes.len() {
                        return Err(self.err("truncated UTF-8 sequence in string"));
                    }
                    let slice = std::str::from_utf8(&self.bytes[start..end])
                        .map_err(|_| self.err("invalid UTF-8 in string"))?;
                    out.push_str(slice);
                    self.pos = end;
                }
                None => return Err(self.err("unterminated JSON string")),
            }
        }
    }

    fn parse_hex4(&mut self) -> Result<u16, ParseError> {
        let mut value = 0u16;
        for _ in 0..4 {
            let digit = match self.next() {
                Some(b @ b'0'..=b'9') => u16::from(b - b'0'),
                Some(b @ b'a'..=b'f') => u16::from(b - b'a' + 10),
                Some(b @ b'A'..=b'F') => u16::from(b - b'A' + 10),
                _ => return Err(self.err("invalid \\uXXXX hex digit")),
            };
            value = (value << 4) | digit;
        }
        Ok(value)
    }

    fn parse_array(&mut self) -> Result<JsonValue, ParseError> {
        self.next(); // '['
        let mut items = Vec::new();
        self.skip_ws();
        if self.peek() == Some(b']') {
            self.next();
            return Ok(JsonValue::Array(items));
        }

        loop {
            items.push(self.parse_value()?);
            self.skip_ws();
            match self.next() {
                Some(b',') => {}
                Some(b']') => return Ok(JsonValue::Array(items)),
                _ => return Err(self.err("expected ',' or ']' in array")),
            }
        }
    }

    fn parse_object(&mut self) -> Result<JsonValue, ParseError> {
        self.next(); // '{'
        let mut entries = Vec::new();
        self.skip_ws();
        if self.peek() == Some(b'}') {
            self.next();
            return Ok(JsonValue::Object(entries));
        }

        loop {
            self.skip_ws();
            let key = self.parse_string()?;
            self.skip_ws();
            if self.next() != Some(b':') {
                return Err(self.err("expected ':' after object key"));
            }
            let value = self.parse_value()?;
            entries.push((key, value));
            self.skip_ws();
            match self.next() {
                Some(b',') => {}
                Some(b'}') => return Ok(JsonValue::Object(entries)),
                _ => return Err(self.err("expected ',' or '}' in object")),
            }
        }
    }

    fn parse_number(&mut self) -> Result<JsonValue, ParseError> {
        let start = self.pos;
        if self.peek() == Some(b'-') {
            self.pos += 1;
        }
        match self.peek() {
            Some(b'0') => self.pos += 1,
            Some(b'1'..=b'9') => {
                while matches!(self.peek(), Some(b'0'..=b'9')) {
                    self.pos += 1;
                }
            }
            _ => return Err(self.err("invalid JSON number")),
        }

        if self.peek() == Some(b'.') {
            self.pos += 1;
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return Err(self.err("expected digit after decimal point"));
            }
            while matches!(self.peek(), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }

        if matches!(self.peek(), Some(b'e' | b'E')) {
            self.pos += 1;
            if matches!(self.peek(), Some(b'+' | b'-')) {
                self.pos += 1;
            }
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return Err(self.err("expected exponent digit"));
            }
            while matches!(self.peek(), Some(b'0'..=b'9')) {
                self.pos += 1;
            }
        }

        let raw = std::str::from_utf8(&self.bytes[start..self.pos])
            .map_err(|_| self.err("invalid UTF-8 in number"))?;
        let parsed = raw
            .parse::<f64>()
            .map_err(|_| self.err("invalid floating-point number"))?;
        Ok(JsonValue::Number(parsed))
    }
}

fn utf8_width(first: u8) -> Option<usize> {
    match first {
        0x00..=0x7F => Some(1),
        0xC2..=0xDF => Some(2),
        0xE0..=0xEF => Some(3),
        0xF0..=0xF4 => Some(4),
        _ => None,
    }
}

const B64_ALPHABET: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

/// Convert a 64-character hex SHA-256 digest to Nix SRI format (`sha256-<base64>`).
pub fn hex_sha256_to_sri(hex: &str) -> Result<String, String> {
    let trimmed = hex.trim();
    if trimmed.len() != 64 {
        return Err(format!(
            "expected 64-character hex SHA-256 digest, got {} chars",
            trimmed.len()
        ));
    }

    let mut bytes = [0u8; 32];
    for (i, pair) in trimmed.as_bytes().as_chunks::<2>().0.iter().enumerate() {
        let hi = hex_nibble(pair[0])?;
        let lo = hex_nibble(pair[1])?;
        bytes[i] = (hi << 4) | lo;
    }

    Ok(format!("sha256-{}", base64_encode(&bytes)))
}

/// Convert a Nix SRI SHA-256 hash (`sha256-<base64>`) to 64-character lowercase hex.
pub fn sri_sha256_to_hex(sri: &str) -> Result<String, String> {
    let b64 = sri
        .trim()
        .strip_prefix("sha256-")
        .ok_or_else(|| format!("expected `sha256-...` SRI hash, got `{sri}`"))?;
    let bytes = base64_decode(b64)?;
    if bytes.len() != 32 {
        return Err(format!(
            "expected 32-byte SHA-256 digest, got {} bytes",
            bytes.len()
        ));
    }

    let mut out = String::with_capacity(64);
    for byte in bytes {
        use std::fmt::Write as _;
        let _ = write!(out, "{byte:02x}");
    }
    Ok(out)
}

fn hex_nibble(b: u8) -> Result<u8, String> {
    match b {
        b'0'..=b'9' => Ok(b - b'0'),
        b'a'..=b'f' => Ok(b - b'a' + 10),
        b'A'..=b'F' => Ok(b - b'A' + 10),
        _ => Err(format!("invalid hex digit `{}`", b as char)),
    }
}

fn base64_encode(bytes: &[u8]) -> String {
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let b0 = u32::from(chunk[0]);
        let b1 = u32::from(*chunk.get(1).unwrap_or(&0));
        let b2 = u32::from(*chunk.get(2).unwrap_or(&0));
        let triple = (b0 << 16) | (b1 << 8) | b2;

        out.push(B64_ALPHABET[((triple >> 18) & 0x3f) as usize] as char);
        out.push(B64_ALPHABET[((triple >> 12) & 0x3f) as usize] as char);
        if chunk.len() > 1 {
            out.push(B64_ALPHABET[((triple >> 6) & 0x3f) as usize] as char);
        } else {
            out.push('=');
        }
        if chunk.len() > 2 {
            out.push(B64_ALPHABET[(triple & 0x3f) as usize] as char);
        } else {
            out.push('=');
        }
    }
    out
}

fn base64_decode(input: &str) -> Result<Vec<u8>, String> {
    let bytes = input.as_bytes();
    if bytes.is_empty() || !bytes.len().is_multiple_of(4) {
        return Err("invalid base64 length".to_string());
    }

    let (chunks, _) = bytes.as_chunks::<4>();
    let mut out = Vec::with_capacity(chunks.len() * 3);
    for (idx, chunk) in chunks.iter().enumerate() {
        let is_last = idx + 1 == chunks.len();
        let a = b64_val(chunk[0])?;
        let b = b64_val(chunk[1])?;
        let c = if chunk[2] == b'=' && is_last {
            None
        } else {
            Some(b64_val(chunk[2])?)
        };
        let d = if chunk[3] == b'=' && is_last {
            None
        } else {
            Some(b64_val(chunk[3])?)
        };

        out.push((a << 2) | (b >> 4));
        if let Some(c) = c {
            out.push((b << 4) | (c >> 2));
            if let Some(d) = d {
                out.push((c << 6) | d);
            }
        } else if d.is_some() {
            return Err("invalid base64 padding".to_string());
        }
    }
    Ok(out)
}

fn b64_val(byte: u8) -> Result<u8, String> {
    match byte {
        b'A'..=b'Z' => Ok(byte - b'A'),
        b'a'..=b'z' => Ok(byte - b'a' + 26),
        b'0'..=b'9' => Ok(byte - b'0' + 52),
        b'+' => Ok(62),
        b'/' => Ok(63),
        _ => Err(format!("invalid base64 character `{}`", byte as char)),
    }
}

#[cfg(test)]
mod tests {
    use super::{JsonValue, hex_sha256_to_sri, parse, sri_sha256_to_hex};

    #[test]
    fn parses_github_release_like_object() {
        let raw = r#"{
            "tag_name": "v0.27.10",
            "prerelease": false,
            "count": 42,
            "note": "line1\nline2 \u2014 \"ok\"",
            "assets": [
                {
                    "name": "zuse-0.27.10-macos-aarch64.tar.gz",
                    "digest": "sha256:b89bd9754712e658297f69b387b2d6d5a9a012612cc371fa4e364b2fdc98e23f"
                }
            ]
        }"#;

        let val = parse(raw).expect("valid JSON");
        assert_eq!(
            val.get("tag_name").and_then(JsonValue::as_str),
            Some("v0.27.10")
        );
        assert_eq!(val.get("prerelease"), Some(&JsonValue::Bool(false)));
        assert_eq!(
            val.get("note").and_then(JsonValue::as_str),
            Some("line1\nline2 \u{2014} \"ok\"")
        );
        let assets = val
            .get("assets")
            .and_then(JsonValue::as_array)
            .expect("assets");
        assert_eq!(assets.len(), 1);
        assert_eq!(
            assets[0].get("name").and_then(JsonValue::as_str),
            Some("zuse-0.27.10-macos-aarch64.tar.gz")
        );
    }

    #[test]
    fn converts_known_sha256_hex_and_sri_roundtrip() {
        // Real digest from zuse 0.27.10 verified against `nix hash convert`.
        let hex = "b89bd9754712e658297f69b387b2d6d5a9a012612cc371fa4e364b2fdc98e23f";
        let expected_sri = "sha256-uJvZdUcS5lgpf2mzh7LW1amgEmEsw3H6TjZLL9yY4j8=";

        let sri = hex_sha256_to_sri(hex).expect("hex -> sri");
        assert_eq!(sri, expected_sri);
        assert_eq!(sri_sha256_to_hex(&sri).expect("sri -> hex"), hex);
    }

    #[test]
    fn rejects_invalid_json_and_hashes() {
        assert!(parse("{unterminated").is_err());
        assert!(parse("123 trailing").is_err());
        assert!(hex_sha256_to_sri("abcd").is_err());
        assert!(sri_sha256_to_hex("sha512-abc=").is_err());
    }
}
