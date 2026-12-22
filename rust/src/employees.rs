use std::collections::HashSet;

pub struct Employees {
    pub columns: Vec<String>,
    values: Vec<i64>,
}

const INVALID_COLUMNS: [&str; 6] = ["if", "min", "max", "lookup", "table", "output"];

impl Employees {
    pub fn parse_header(text: &str) -> Result<Self, String> {
        let columns: Vec<String> = split_lines(text).next().unwrap_or("").split(',').map(String::from).collect();
        if columns[0] != "id" {
            return Err("employees:1: first column must be id".to_string());
        }
        let mut seen = HashSet::from(["month"]);
        for name in &columns {
            if !is_name(name) || INVALID_COLUMNS.contains(&name.as_str()) {
                return Err(format!("employees:1: invalid column name {name}"));
            }
            if !seen.insert(name) {
                return Err(format!("employees:1: duplicate name {name}"));
            }
        }
        Ok(Self {
            columns,
            values: Vec::new(),
        })
    }

    pub fn load_rows(&mut self, text: &str) -> Result<(), String> {
        let width = self.columns.len();
        for (index, line) in split_lines(text).enumerate().skip(1) {
            let number = index + 1;
            if line.split(',').count() != width {
                return Err(format!("employees:{number}: expected {width} columns"));
            }
            for (field, column) in line.split(',').zip(&self.columns) {
                let value = parse_integer(field).ok_or_else(|| format!("employees:{number}: invalid integer in {column}"))?;
                self.values.push(value);
            }
        }
        Ok(())
    }

    pub fn rows(&self) -> impl Iterator<Item = &[i64]> {
        self.values.chunks_exact(self.columns.len())
    }
}

/// 改行のあとに残るCRは1つだけ除く。
pub fn split_lines(text: &str) -> impl Iterator<Item = &str> {
    text.split_terminator('\n').map(|line| line.strip_suffix('\r').unwrap_or(line))
}

fn parse_integer(field: &str) -> Option<i64> {
    let digits = field.strip_prefix('-').unwrap_or(field);
    if is_digits(digits) { field.parse().ok() } else { None }
}

/// 1桁から18桁の数字列かどうかを返す。18桁ならi64に必ず収まる。
pub fn is_digits(text: &str) -> bool {
    (1..=18).contains(&text.len()) && text.bytes().all(|c| c.is_ascii_digit())
}

pub fn is_name(text: &str) -> bool {
    text.starts_with(is_name_start) && text.chars().all(is_name_char)
}

pub fn is_name_start(c: char) -> bool {
    c == '_' || c.is_ascii_lowercase()
}

pub fn is_name_char(c: char) -> bool {
    is_name_start(c) || c.is_ascii_digit()
}
