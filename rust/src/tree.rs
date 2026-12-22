use std::collections::HashMap;

use crate::arith::{Failure, apply};
use crate::employees::Employees;
use crate::rules::{Node, Program};

#[cfg(feature = "fnv")]
type State = crate::fnv::FnvState;
#[cfg(not(feature = "fnv"))]
type State = std::hash::RandomState;

type Env<'a> = HashMap<&'a str, i64, State>;

pub struct Tree<'a> {
    program: &'a Program,
}

impl<'a> Tree<'a> {
    pub fn new(program: &'a Program) -> Self {
        Self { program }
    }

    pub fn calculate(&self, employees: &Employees, months: i64) -> Result<Vec<i64>, String> {
        let mut results = Vec::new();
        for row in employees.rows() {
            for month in 1..=months {
                let mut env = Env::default();
                for (name, &value) in self.program.columns.iter().zip(row) {
                    env.insert(name, value);
                }
                env.insert("month", month);
                for (name, root) in self.program.rule_names.iter().zip(&self.program.roots) {
                    let value = self.evaluate(root, &env).map_err(|failure| failure.describe(row[0], month, name))?;
                    env.insert(name, value);
                }
                results.extend(self.program.outputs.iter().map(|name| env[name.as_str()]));
            }
        }
        Ok(results)
    }

    fn evaluate(&self, node: &Node, env: &Env) -> Result<i64, Failure> {
        match node {
            Node::Const(value) => Ok(*value),
            Node::Var(_, name) => Ok(env[name.as_str()]),
            Node::Binary(op, a, b) => apply(*op, self.evaluate(a, env)?, self.evaluate(b, env)?),
            Node::If(condition, a, b) => {
                let chosen = if self.evaluate(condition, env)? != 0 { a } else { b };
                self.evaluate(chosen, env)
            }
            Node::Lookup(table, a) => Ok(self.program.tables[*table].lookup(self.evaluate(a, env)?)),
        }
    }
}
