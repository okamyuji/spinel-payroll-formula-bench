#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Failure {
    Overflow,
    DivisionByZero,
}

impl Failure {
    pub fn describe(self, id: i64, month: i64, rule: &str) -> String {
        let reason = match self {
            Failure::Overflow => "integer overflow",
            Failure::DivisionByZero => "division by zero",
        };
        format!("employee {id} month {month}: {reason} in {rule}")
    }
}

#[derive(Debug, Clone, Copy)]
pub enum BinaryOp {
    Add,
    Sub,
    Mul,
    Div,
    Gt,
    Min,
    Max,
}

#[inline]
pub fn apply(op: BinaryOp, x: i64, y: i64) -> Result<i64, Failure> {
    match op {
        BinaryOp::Add => x.checked_add(y).ok_or(Failure::Overflow),
        BinaryOp::Sub => x.checked_sub(y).ok_or(Failure::Overflow),
        BinaryOp::Mul => x.checked_mul(y).ok_or(Failure::Overflow),
        BinaryOp::Div => floor_div(x, y),
        BinaryOp::Gt => Ok(i64::from(x > y)),
        BinaryOp::Min => Ok(x.min(y)),
        BinaryOp::Max => Ok(x.max(y)),
    }
}

/// 商を負の無限大方向へ丸める。
#[inline]
fn floor_div(x: i64, y: i64) -> Result<i64, Failure> {
    if y == 0 {
        return Err(Failure::DivisionByZero);
    }
    let quotient = x.checked_div(y).ok_or(Failure::Overflow)?;
    let rounds_down = x % y != 0 && x.signum() != y.signum();
    Ok(quotient - i64::from(rounds_down))
}
