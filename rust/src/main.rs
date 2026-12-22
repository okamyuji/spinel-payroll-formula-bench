use std::io;
use std::process::exit;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    exit(payroll::run(&args, &mut io::stdout().lock(), &mut io::stderr().lock()));
}
