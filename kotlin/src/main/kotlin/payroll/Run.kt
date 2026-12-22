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

private const val ROWS_PER_CHUNK = 1000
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
        stdout.write("id,month,${outputs.joinToString(",")}\n".toByteArray())
        val buffer = StringBuilder()
        var position = 0
        for (first in 0..<employees.count step ROWS_PER_CHUNK) {
            buffer.setLength(0)
            for (row in first..<minOf(first + ROWS_PER_CHUNK, employees.count)) {
                for (month in 1..months) {
                    buffer.append(employees.id(row)).append(',').append(month)
                    repeat(outputs.size) { buffer.append(',').append(results[position++]) }
                    buffer.append('\n')
                }
            }
            stdout.write(buffer.toString().toByteArray())
        }
    } catch (e: IOException) {
        throw PayrollException("cannot write output: ${e.message}")
    }
}
