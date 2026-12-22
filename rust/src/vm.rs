use crate::arith::{BinaryOp, Failure, apply};
use crate::employees::Employees;
use crate::rules::{Node, Program};

const CONST: i64 = 0;
const LOAD: i64 = 1;
const ADD: i64 = 2;
const SUB: i64 = 3;
const MUL: i64 = 4;
const DIV: i64 = 5;
const GT: i64 = 6;
const MIN: i64 = 7;
const MAX: i64 = 8;
const JUMP_ZERO: i64 = 9;
const JUMP: i64 = 10;
const LOOKUP: i64 = 11;

/// 命令は[命令番号, 引数]の2要素で並べる。
pub struct Vm<'a> {
    program: &'a Program,
    code: Vec<i64>,
    starts: Vec<usize>,
}

impl<'a> Vm<'a> {
    pub fn new(program: &'a Program) -> Self {
        let mut vm = Self {
            program,
            code: Vec::new(),
            starts: vec![0],
        };
        for root in &program.roots {
            vm.emit(root);
            vm.starts.push(vm.code.len());
        }
        vm
    }

    fn put(&mut self, code: i64, argument: i64) {
        self.code.extend([code, argument]);
    }

    fn emit(&mut self, node: &Node) {
        match node {
            Node::Const(value) => self.put(CONST, *value),
            Node::Var(slot, _) => self.put(LOAD, *slot as i64),
            Node::Binary(op, a, b) => {
                self.emit(a);
                self.emit(b);
                self.put(binary_code(*op), 0);
            }
            Node::If(condition, a, b) => {
                self.emit(condition);
                self.put(JUMP_ZERO, 0);
                let to_else = self.code.len() - 1;
                self.emit(a);
                self.put(JUMP, 0);
                let to_end = self.code.len() - 1;
                self.code[to_else] = self.code.len() as i64;
                self.emit(b);
                self.code[to_end] = self.code.len() as i64;
            }
            Node::Lookup(table, a) => {
                self.emit(a);
                self.put(LOOKUP, *table as i64);
            }
        }
    }

    pub fn calculate(&self, employees: &Employees, months: i64) -> Result<Vec<i64>, String> {
        let width = employees.columns.len();
        let outputs: Vec<usize> = self.program.outputs.iter().map(|name| self.program.slots[name]).collect();
        let mut slots = vec![0; self.program.slots.len()];
        let mut stack = vec![0; self.code.len() + 1];
        let mut results = Vec::new();
        for row in employees.rows() {
            for month in 1..=months {
                slots[..width].copy_from_slice(row);
                slots[width] = month;
                for (rule, name) in self.program.rule_names.iter().enumerate() {
                    let code = &self.code[..self.starts[rule + 1]];
                    let value = self.execute(code, self.starts[rule], &slots, &mut stack);
                    slots[width + 1 + rule] = value.map_err(|failure| failure.describe(row[0], month, name))?;
                }
                results.extend(outputs.iter().map(|&slot| slots[slot]));
            }
        }
        Ok(results)
    }

    fn execute(&self, code: &[i64], mut pc: usize, slots: &[i64], stack: &mut [i64]) -> Result<i64, Failure> {
        // topは次に積む位置
        let mut top = 0;
        while pc < code.len() {
            let argument = code[pc + 1];
            match code[pc] {
                CONST => {
                    stack[top] = argument;
                    top += 1;
                }
                LOAD => {
                    stack[top] = slots[argument as usize];
                    top += 1;
                }
                JUMP_ZERO => {
                    top -= 1;
                    if stack[top] == 0 {
                        pc = argument as usize;
                        continue;
                    }
                }
                JUMP => {
                    pc = argument as usize;
                    continue;
                }
                LOOKUP => stack[top - 1] = self.program.tables[argument as usize].lookup(stack[top - 1]),
                binary => {
                    top -= 1;
                    stack[top - 1] = apply(binary_op(binary), stack[top - 1], stack[top])?;
                }
            }
            pc += 2;
        }
        Ok(stack[0])
    }
}

fn binary_code(op: BinaryOp) -> i64 {
    match op {
        BinaryOp::Add => ADD,
        BinaryOp::Sub => SUB,
        BinaryOp::Mul => MUL,
        BinaryOp::Div => DIV,
        BinaryOp::Gt => GT,
        BinaryOp::Min => MIN,
        BinaryOp::Max => MAX,
    }
}

#[inline]
fn binary_op(code: i64) -> BinaryOp {
    match code {
        ADD => BinaryOp::Add,
        SUB => BinaryOp::Sub,
        MUL => BinaryOp::Mul,
        DIV => BinaryOp::Div,
        GT => BinaryOp::Gt,
        MIN => BinaryOp::Min,
        _ => BinaryOp::Max,
    }
}
