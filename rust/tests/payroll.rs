use std::fmt::Write as _;
use std::fs;
use std::io::{self, Write};
use std::path::PathBuf;
use std::process::Command;

fn file(name: &str, text: &[u8]) -> String {
    let path: PathBuf = PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join(format!("payroll-{}-{name}", std::process::id()));
    fs::write(&path, text).unwrap();
    path.to_str().unwrap().to_string()
}

fn run(args: &[&str]) -> (i32, String, String) {
    let args: Vec<String> = args.iter().map(|a| a.to_string()).collect();
    let (mut out, mut err) = (Vec::new(), Vec::new());
    let code = payroll::run(&args, &mut out, &mut err);
    (code, String::from_utf8(out).unwrap(), String::from_utf8(err).unwrap())
}

#[test]
fn shared_cases() {
    let mut checked = 0;
    let mut failures = Vec::new();
    for entry in fs::read_dir("../testdata/cases").unwrap() {
        let path = entry.unwrap().path();
        let text = fs::read_to_string(&path).unwrap();
        let parts: Vec<&str> = text.split("\n---\n").collect();
        let rules = file("case-rules", parts[0].as_bytes());
        let employees = file("case-employees", parts[1].as_bytes());
        for engine in ["tree", "vm"] {
            let (code, out, err) = run(&[engine, "2", &rules, &employees]);
            let failed = parts[2].starts_with("error:");
            let got = if failed { out + &err } else { out };
            if got != parts[2] || code != i32::from(failed) {
                failures.push(format!("{path:?} {engine} code={code}\ngot:  {got:?}\nwant: {:?}", parts[2]));
            }
            checked += 1;
        }
    }
    assert!(checked > 0);
    assert!(failures.is_empty(), "{}", failures.join("\n"));
}

#[test]
fn rejects_bad_arguments() {
    for args in [
        "",
        "tree 1 r",
        "tree 1 r e x",
        "jit 1 r e",
        "tree 0 r e",
        "tree 13 r e",
        "vm 1x r e",
        "vm 012 r e",
        "vm +1 r e",
    ] {
        let args: Vec<&str> = args.split_whitespace().collect();
        let usage = "error: usage: payroll tree|vm MONTHS RULES EMPLOYEES\n";
        assert_eq!(run(&args), (1, String::new(), usage.to_string()), "{args:?}");
    }
}

#[test]
fn reports_unreadable_files() {
    let rules = file("unreadable-rules", b"output id\n");
    let expected = (1, String::new(), "error: cannot read /none/a\n".to_string());
    assert_eq!(run(&["tree", "1", "/none/a", "/none/b"]), expected);
    assert_eq!(run(&["tree", "1", &rules, "/none/a"]), expected);
}

#[test]
fn binary_calculates_twelve_months_and_reports_timings() {
    let (mut employees, mut want) = ("id\n".to_string(), "id,month,id\n".to_string());
    for i in 1..=3000 {
        writeln!(employees, "{i}").unwrap();
        for month in 1..=12 {
            writeln!(want, "{i},{month},{i}").unwrap();
        }
    }
    let rules = file("twelve-rules", b"output id\n");
    let employees = file("twelve-employees", employees.as_bytes());
    let output = Command::new(env!("CARGO_BIN_EXE_payroll"))
        .args(["tree", "12", &rules, &employees])
        .output()
        .unwrap();
    assert!(output.status.success());
    assert!(output.stdout == want.as_bytes());
    let timing = String::from_utf8(output.stderr).unwrap();
    let names: Vec<&str> = timing.split_whitespace().map(|part| part.split_once('=').unwrap().0).collect();
    assert_eq!(names, ["engine", "load_ms", "eval_ms", "write_ms"]);
    assert!(
        timing
            .split_whitespace()
            .skip(1)
            .all(|part| (0.0..60_000.0).contains(&part.split_once('=').unwrap().1.parse::<f64>().unwrap()))
    );
}

#[test]
fn binary_exits_with_one_on_error() {
    let output = Command::new(env!("CARGO_BIN_EXE_payroll")).output().unwrap();
    assert_eq!(output.status.code(), Some(1));
}

#[test]
fn reports_engine_that_ran() {
    let rules = file("engine-rules", b"output id\n");
    let employees = file("engine-employees", b"id\n1\n");
    for engine in ["tree", "vm"] {
        let (_, _, err) = run(&[engine, "1", &rules, &employees]);
        assert!(err.starts_with(&format!("engine={engine} ")), "{err}");
    }
}

struct Broken;

impl Write for Broken {
    fn write(&mut self, _: &[u8]) -> io::Result<usize> {
        Err(io::Error::other("disk full"))
    }
    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

#[test]
fn reports_write_failure() {
    let args = [
        "vm".to_string(),
        "1".to_string(),
        file("broken-rules", b"output id\n"),
        file("broken-employees", b"id\n1\n"),
    ];
    let mut err = Vec::new();
    assert_eq!(payroll::run(&args, &mut Broken, &mut err), 1);
    assert_eq!(String::from_utf8(err).unwrap(), "error: cannot write output: disk full\n");
}
