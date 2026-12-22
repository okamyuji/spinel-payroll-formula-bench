package payroll

import java.io.IOException
import java.io.OutputStream
import java.io.PrintStream
import java.nio.file.Files
import java.nio.file.Path

class PayrollException(message: String) : Exception(message)

interface Engine {
    val name: String

    fun calculate(employees: Employees, months: Int): LongArray
}

private const val USAGE = "usage: payroll tree|vm MONTHS RULES EMPLOYEES"

fun run(args: List<String>, stdout: OutputStream, stderr: PrintStream): Int =
    try {
        stderr.print("${calculatePayroll(args, stdout)}\n")
        0
    } catch (e: PayrollException) {
        stderr.print("error: ${e.message}\n")
        1
    }

private fun calculatePayroll(args: List<String>, stdout: OutputStream): String {
    val months = (1..12).find { args.size == 4 && args[1] == it.toString() }
    if (months == null || args[0] !in listOf("tree", "vm")) throw PayrollException(USAGE)
    val started = System.nanoTime()
    val rulesText = read(args[2])
    val employees = Employees(read(args[3]))
    val program = RuleParser(employees.columns).parse(rulesText)
    employees.loadRows()
    val loaded = System.nanoTime()
    val engine = if (args[0] == "tree") Tree(program) else Vm(program)
    val results = engine.calculate(employees, months)
    val evaluated = System.nanoTime()
    write(stdout, program.outputs, employees, months, results)
    val written = System.nanoTime()
    return "engine=%s load_ms=%.1f eval_ms=%.1f write_ms=%.1f".format(
        engine.name, milliseconds(loaded - started), milliseconds(evaluated - loaded), milliseconds(written - evaluated),
    )
}

fun milliseconds(nanoseconds: Long): Double = nanoseconds / 1e6

private fun read(path: String): String =
    try {
        String(Files.readAllBytes(Path.of(path)))
    } catch (_: IOException) {
        throw PayrollException("cannot read $path")
    }

private fun write(stdout: OutputStream, outputs: List<String>, employees: Employees, months: Int, results: LongArray) {
    try {
        stdout.bufferedWriter().use { out ->
            out.write("id,month,${outputs.joinToString(",")}\n")
            var position = 0
            for (row in 0..<employees.count) {
                val id = employees.id(row).toString()
                for (month in 1..months) {
                    out.write(id)
                    out.write(",")
                    out.write(month.toString())
                    repeat(outputs.size) {
                        out.write(",")
                        out.write(results[position++].toString())
                    }
                    out.write("\n")
                }
            }
        }
    } catch (e: IOException) {
        throw PayrollException("cannot write output: ${e.message}")
    }
}
