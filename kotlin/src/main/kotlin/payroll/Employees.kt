package payroll

private val INVALID_COLUMNS = setOf("if", "min", "max", "lookup", "table", "output")

class Employees(text: String) {
    private val lines = splitLines(text)
    val columns: List<String> = lines[0].split(',')
    val count: Int = lines.size - 1
    val values = LongArray(count * columns.size)

    init {
        if (columns[0] != "id") fail(1, "first column must be id")
        val seen = mutableSetOf("month")
        for (name in columns) {
            if (!isName(name) || name in INVALID_COLUMNS) fail(1, "invalid column name $name")
            if (!seen.add(name)) fail(1, "duplicate name $name")
        }
    }

    fun id(row: Int): Long = values[row * columns.size]

    fun loadRows() {
        for (row in 0..<count) {
            val fields = lines[row + 1].split(',')
            if (fields.size != columns.size) fail(row + 2, "expected ${columns.size} columns")
            fields.forEachIndexed { i, field ->
                if (!isDigits(field.removePrefix("-"))) fail(row + 2, "invalid integer in ${columns[i]}")
                values[row * columns.size + i] = field.toLong()
            }
        }
    }

    private fun fail(line: Int, message: String): Nothing = throw PayrollException("employees:$line: $message")
}

/** 末尾の改行のあとは行に数えない。 */
fun splitLines(text: String): List<String> = text.removeSuffix("\n").split('\n').map { it.removeSuffix("\r") }

/** 1桁から18桁の数字列かどうかを返す。18桁ならLongに必ず収まる。 */
fun isDigits(text: String): Boolean = text.length in 1..18 && text.all(::isDigit)

fun isDigit(c: Char): Boolean = c in '0'..'9'

fun isNameStart(c: Char): Boolean = c == '_' || c in 'a'..'z'

fun isNameChar(c: Char): Boolean = isNameStart(c) || isDigit(c)

fun isName(text: String): Boolean = text.isNotEmpty() && isNameStart(text[0]) && text.all(::isNameChar)
