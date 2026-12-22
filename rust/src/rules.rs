use std::collections::HashMap;

use crate::arith::BinaryOp;
use crate::employees::{is_digits, is_name, is_name_char, is_name_start, split_lines};

pub enum Node {
    Const(i64),
    Var(usize, String),
    Binary(BinaryOp, Box<Node>, Box<Node>),
    If(Box<Node>, Box<Node>, Box<Node>),
    Lookup(usize, Box<Node>),
}

pub struct Table {
    keys: Vec<i64>,
    values: Vec<i64>,
}

impl Table {
    pub fn lookup(&self, x: i64) -> i64 {
        match self.keys.partition_point(|&key| key <= x) {
            0 => 0,
            position => self.values[position - 1],
        }
    }
}

/// slotsは列、month、規則の順に番号を振る。
pub struct Program {
    pub columns: Vec<String>,
    pub slots: HashMap<String, usize>,
    pub rule_names: Vec<String>,
    pub roots: Vec<Node>,
    pub tables: Vec<Table>,
    pub outputs: Vec<String>,
}

const SPACES: [char; 2] = [' ', '\t'];
const FUNCTIONS: [&str; 4] = ["if", "min", "max", "lookup"];

type Parsed<T> = Result<T, String>;

fn syntax_error<T>() -> Parsed<T> {
    Err("syntax error".to_string())
}

pub fn parse(text: &str, columns: &[String]) -> Parsed<Program> {
    let names = columns.iter().map(String::as_str).chain(["month"]);
    let program = Program {
        columns: columns.to_vec(),
        slots: names.enumerate().map(|(slot, name)| (name.to_string(), slot)).collect(),
        rule_names: Vec::new(),
        roots: Vec::new(),
        tables: Vec::new(),
        outputs: Vec::new(),
    };
    let mut parser = Parser {
        program,
        table_numbers: HashMap::new(),
    };
    for (index, line) in split_lines(text).enumerate() {
        parser
            .parse_line(line)
            .map_err(|message| format!("rules:{}: {message}", index + 1))?;
    }
    if parser.program.outputs.is_empty() {
        return Err("rules: no output".to_string());
    }
    Ok(parser.program)
}

struct Parser {
    program: Program,
    table_numbers: HashMap<String, usize>,
}

impl Parser {
    fn parse_line(&mut self, line: &str) -> Parsed<()> {
        let words: Vec<&str> = line.split(SPACES).filter(|word| !word.is_empty()).collect();
        match words.first() {
            None => Ok(()),
            Some(word) if word.starts_with('#') => Ok(()),
            Some(&"table") => self.parse_table(&words[1..]),
            Some(&"output") => self.parse_output(&words[1..]),
            Some(_) => self.parse_rule(line),
        }
    }

    fn parse_table(&mut self, words: &[&str]) -> Parsed<()> {
        let [name, pairs @ ..] = words else { return syntax_error() };
        if pairs.is_empty() || !is_name(name) {
            return syntax_error();
        }
        if self.table_numbers.contains_key(*name) {
            return Err(format!("duplicate name {name}"));
        }
        let mut table = Table {
            keys: Vec::new(),
            values: Vec::new(),
        };
        for pair in pairs {
            let Some((key, value)) = pair.split_once(':') else {
                return syntax_error();
            };
            let (key, value) = (number(key)?, number(value)?);
            if table.keys.last().is_some_and(|&last| last >= key) {
                return syntax_error();
            }
            table.keys.push(key);
            table.values.push(value);
        }
        self.table_numbers.insert(name.to_string(), self.program.tables.len());
        self.program.tables.push(table);
        Ok(())
    }

    fn parse_output(&mut self, names: &[&str]) -> Parsed<()> {
        if names.is_empty() {
            return syntax_error();
        }
        for name in names {
            self.variable(name)?;
            self.program.outputs.push(name.to_string());
        }
        Ok(())
    }

    fn parse_rule(&mut self, line: &str) -> Parsed<()> {
        let mut tokens = Tokens { rest: line };
        let name = tokens.advance();
        if !is_name(name) {
            return syntax_error();
        }
        tokens.expect("=")?;
        if FUNCTIONS.contains(&name) {
            return Err(format!("reserved name {name}"));
        }
        if self.program.slots.contains_key(name) {
            return Err(format!("duplicate name {name}"));
        }
        let root = self.expression(&mut tokens)?;
        tokens.expect("")?;
        self.program.slots.insert(name.to_string(), self.program.slots.len());
        self.program.rule_names.push(name.to_string());
        self.program.roots.push(root);
        Ok(())
    }

    fn variable(&self, name: &str) -> Parsed<usize> {
        self.program
            .slots
            .get(name)
            .copied()
            .ok_or_else(|| format!("undefined variable {name}"))
    }

    fn expression(&self, tokens: &mut Tokens) -> Parsed<Node> {
        let left = self.sum(tokens)?;
        if tokens.peek() != ">" {
            return Ok(left);
        }
        tokens.advance();
        Ok(Node::Binary(BinaryOp::Gt, Box::new(left), Box::new(self.sum(tokens)?)))
    }

    fn sum(&self, tokens: &mut Tokens) -> Parsed<Node> {
        let mut left = self.product(tokens)?;
        loop {
            let op = match tokens.peek() {
                "+" => BinaryOp::Add,
                "-" => BinaryOp::Sub,
                _ => return Ok(left),
            };
            tokens.advance();
            left = Node::Binary(op, Box::new(left), Box::new(self.product(tokens)?));
        }
    }

    fn product(&self, tokens: &mut Tokens) -> Parsed<Node> {
        let mut left = self.primary(tokens)?;
        loop {
            let op = match tokens.peek() {
                "*" => BinaryOp::Mul,
                "/" => BinaryOp::Div,
                _ => return Ok(left),
            };
            tokens.advance();
            left = Node::Binary(op, Box::new(left), Box::new(self.primary(tokens)?));
        }
    }

    fn primary(&self, tokens: &mut Tokens) -> Parsed<Node> {
        let token = tokens.advance();
        if token == "(" {
            return self.argument(tokens, ")").map(|node| *node);
        }
        if FUNCTIONS.contains(&token) {
            return self.function(token, tokens);
        }
        if is_name(token) {
            return Ok(Node::Var(self.variable(token)?, token.to_string()));
        }
        number(token).map(Node::Const)
    }

    fn function(&self, name: &str, tokens: &mut Tokens) -> Parsed<Node> {
        tokens.expect("(")?;
        if name == "lookup" {
            let table = tokens.advance();
            if !is_name(table) {
                return syntax_error();
            }
            let number = *self.table_numbers.get(table).ok_or_else(|| format!("undefined table {table}"))?;
            tokens.expect(",")?;
            return Ok(Node::Lookup(number, self.argument(tokens, ")")?));
        }
        let first = self.argument(tokens, ",")?;
        if name == "if" {
            return Ok(Node::If(first, self.argument(tokens, ",")?, self.argument(tokens, ")")?));
        }
        let op = if name == "min" { BinaryOp::Min } else { BinaryOp::Max };
        Ok(Node::Binary(op, first, self.argument(tokens, ")")?))
    }

    fn argument(&self, tokens: &mut Tokens, end: &str) -> Parsed<Box<Node>> {
        let node = self.expression(tokens)?;
        tokens.expect(end)?;
        Ok(Box::new(node))
    }
}

fn number(text: &str) -> Parsed<i64> {
    if !is_digits(text) {
        return syntax_error();
    }
    text.parse().map_err(|_| "syntax error".to_string())
}

struct Tokens<'a> {
    rest: &'a str,
}

impl<'a> Tokens<'a> {
    /// 行の終わりでは空文字列を返す。
    fn peek(&self) -> &'a str {
        let text = self.rest.trim_start_matches(SPACES);
        let Some(first) = text.chars().next() else { return "" };
        let end = if is_name_start(first) {
            text.find(|c| !is_name_char(c))
        } else if first.is_ascii_digit() {
            text.find(|c: char| !c.is_ascii_digit())
        } else {
            Some(first.len_utf8())
        };
        &text[..end.unwrap_or(text.len())]
    }

    fn advance(&mut self) -> &'a str {
        let token = self.peek();
        self.rest = &self.rest.trim_start_matches(SPACES)[token.len()..];
        token
    }

    fn expect(&mut self, token: &str) -> Parsed<()> {
        if self.advance() == token { Ok(()) } else { syntax_error() }
    }
}
