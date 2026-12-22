mod arith;
mod employees;
#[cfg(feature = "fnv")]
mod fnv;
mod rules;
mod tree;
mod vm;

use std::fmt::NumBuffer;
use std::fs;
use std::io::{self, BufWriter, Write};
use std::time::{Duration, Instant};

use employees::Employees;
use tree::Tree;
use vm::Vm;

const USAGE: &str = "usage: payroll tree|vm MONTHS RULES EMPLOYEES";

pub fn run(args: &[String], stdout: &mut dyn Write, stderr: &mut dyn Write) -> i32 {
    let (message, code) = match calculate_payroll(args, stdout) {
        Ok(timing) => (timing, 0),
        Err(error) => (format!("error: {error}"), 1),
    };
    // 標準エラーに書けないときは、知らせる先がないので終了コードだけを返す
    let _ = writeln!(stderr, "{message}");
    code
}

fn calculate_payroll(args: &[String], stdout: &mut dyn Write) -> Result<String, String> {
    let [engine, months, rules_path, employees_path] = args else {
        return Err(USAGE.to_string());
    };
    let months = (1..=12).find(|m: &i64| m.to_string() == *months).ok_or(USAGE)?;
    if engine != "tree" && engine != "vm" {
        return Err(USAGE.to_string());
    }
    let started = Instant::now();
    let rules_text = read(rules_path)?;
    let employees_text = read(employees_path)?;
    let mut employees = Employees::parse_header(&employees_text)?;
    let program = rules::parse(&rules_text, &employees.columns)?;
    employees.load_rows(&employees_text)?;
    let loaded = Instant::now();
    let (name, results) = if engine == "tree" {
        ("tree", Tree::new(&program).calculate(&employees, months)?)
    } else {
        ("vm", Vm::new(&program).calculate(&employees, months)?)
    };
    let evaluated = Instant::now();
    write(stdout, &program.outputs, &employees, months, &results).map_err(|e| format!("cannot write output: {e}"))?;
    Ok(format!(
        "engine={name} load_ms={:.1} eval_ms={:.1} write_ms={:.1}",
        milliseconds(loaded - started),
        milliseconds(evaluated - loaded),
        milliseconds(evaluated.elapsed())
    ))
}

fn milliseconds(duration: Duration) -> f64 {
    duration.as_secs_f64() * 1000.0
}

fn read(path: &str) -> Result<String, String> {
    let bytes = fs::read(path).map_err(|_| format!("cannot read {path}"))?;
    Ok(String::from_utf8_lossy(&bytes).into_owned())
}

fn write(stdout: &mut dyn Write, outputs: &[String], employees: &Employees, months: i64, results: &[i64]) -> io::Result<()> {
    let mut out = BufWriter::with_capacity(1 << 16, stdout);
    writeln!(out, "id,month,{}", outputs.join(","))?;
    let mut digits = NumBuffer::new();
    let mut payslips = results.chunks_exact(outputs.len());
    for row in employees.rows() {
        for (month, payslip) in (1..=months).zip(&mut payslips) {
            out.write_all(row[0].format_into(&mut digits).as_bytes())?;
            for value in [&month].into_iter().chain(payslip) {
                out.write_all(b",")?;
                out.write_all(value.format_into(&mut digits).as_bytes())?;
            }
            out.write_all(b"\n")?;
        }
    }
    out.flush()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn converts_to_milliseconds() {
        assert_eq!(milliseconds(Duration::from_micros(1500)), 1.5);
    }
}
