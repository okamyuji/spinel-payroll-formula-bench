package payroll

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.OutputStream
import java.io.PrintStream
import java.nio.file.Path
import kotlin.io.path.Path
import kotlin.io.path.createTempDirectory
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.readText
import kotlin.io.path.writeText
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class PayrollTest {
    private data class Outcome(val code: Int, val stdout: String, val stderr: String)

    private val directory: Path = createTempDirectory("payroll").also { it.toFile().deleteOnExit() }

    private fun file(name: String, text: String): String {
        val path = directory.resolve(name)
        path.writeText(text)
        path.toFile().deleteOnExit()
        return path.toString()
    }

    private fun execute(vararg args: String): Outcome {
        val out = ByteArrayOutputStream()
        val err = ByteArrayOutputStream()
        val code = run(args.toList(), out, PrintStream(err, true, Charsets.UTF_8))
        return Outcome(code, out.toString(Charsets.UTF_8), err.toString(Charsets.UTF_8))
    }

    @Test
    fun `gives the expected result for every shared case`() {
        val cases = Path("../testdata/cases").listDirectoryEntries("*.txt")
        assertTrue(cases.isNotEmpty())
        val failures = cases.flatMap { path ->
            val (rules, employees, expected) = path.readText().split("\n---\n")
            listOf("tree", "vm").mapNotNull { engine ->
                val actual = execute(engine, "2", file("rules", rules), file("employees", employees))
                val matches = if (expected.startsWith("error:")) {
                    actual == Outcome(1, "", expected)
                } else {
                    actual.code == 0 && actual.stdout == expected
                }
                if (matches) null else "${path.name} $engine $actual"
            }
        }
        assertEquals(emptyList(), failures)
    }

    @Test
    fun `rejects bad arguments`() {
        val usage = Outcome(1, "", "error: usage: payroll tree|vm MONTHS RULES EMPLOYEES\n")
        val invalid = listOf("", "tree 1 r", "tree 1 r e x", "jit 1 r e", "tree 0 r e", "tree 13 r e", "vm 1x r e", "vm 012 r e", "vm +1 r e")
        for (args in invalid) {
            assertEquals(usage, execute(*args.split(" ").toTypedArray()), args)
        }
    }

    @Test
    fun `reports unreadable files`() {
        val expected = Outcome(1, "", "error: cannot read /none/a\n")
        assertEquals(expected, execute("tree", "1", "/none/a", "/none/b"))
        assertEquals(expected, execute("tree", "1", file("rules", "output id\n"), "/none/a"))
    }

    @Test
    fun `calculates twelve months and reports the engine and timings`() {
        val rules = file("rules", "output id\n")
        val employees = file("employees", "id\n" + (1..3000).joinToString("") { "$it\n" })
        val expected = "id,month,id\n" + (1..3000).joinToString("") { id -> (1..12).joinToString("") { "$id,$it,$id\n" } }
        for (engine in listOf("tree", "vm")) {
            val actual = execute(engine, "12", rules, employees)
            assertEquals(0, actual.code)
            assertTrue(actual.stdout == expected)
            val timing = Regex("""engine=$engine load_ms=(\d+\.\d) eval_ms=(\d+\.\d) write_ms=(\d+\.\d)\n""").matchEntire(actual.stderr)
            assertTrue(timing != null, actual.stderr)
            assertTrue(timing.groupValues.drop(1).all { it.toDouble() < 60_000 }, actual.stderr)
        }
    }

    @Test
    fun `calculates a single month`() {
        val rules = file("rules", "output month\n")
        val employees = file("employees", "id\n7\n")
        for (engine in listOf("tree", "vm")) {
            assertEquals("id,month,month\n7,1,1\n", execute(engine, "1", rules, employees).stdout)
        }
    }

    @Test
    fun `writes the output every thousand employees`() {
        val lines = mutableListOf<Int>()
        val recorder = object : OutputStream() {
            override fun write(b: Int) = error("must write in bulk")

            override fun write(b: ByteArray) {
                lines += b.count { it == '\n'.code.toByte() }
            }
        }
        val employees = file("employees", "id\n" + (1..2500).joinToString("") { "$it\n" })
        run(listOf("vm", "1", file("rules", "output id\n"), employees), recorder, PrintStream(ByteArrayOutputStream()))
        assertEquals(listOf(1, 1000, 1000, 500), lines)
    }

    @Test
    fun `converts nanoseconds to milliseconds`() {
        assertEquals(1.5, milliseconds(1_500_000))
    }

    @Test
    fun `reports write failure`() {
        val broken = object : OutputStream() {
            override fun write(b: Int): Unit = throw IOException("disk full")
        }
        val err = ByteArrayOutputStream()
        val args = listOf("vm", "1", file("rules", "output id\n"), file("employees", "id\n1\n"))
        assertEquals(1, run(args, broken, PrintStream(err, true)))
        assertEquals("error: cannot write output: disk full\n", err.toString())
    }
}
