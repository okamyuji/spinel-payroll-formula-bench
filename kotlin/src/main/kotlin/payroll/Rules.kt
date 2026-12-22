package payroll

enum class BinaryOp { ADD, SUB, MUL, DIV, GT, MIN, MAX }

sealed interface Node {
    class Const(val value: Long) : Node

    class Var(val slot: Int, val name: String) : Node

    class Binary(val op: BinaryOp, val a: Node, val b: Node) : Node

    class If(val condition: Node, val a: Node, val b: Node) : Node

    class Lookup(val table: Int, val a: Node) : Node
}

class Table(private val keys: LongArray, private val values: LongArray) {
    fun lookup(x: Long): Long {
        var low = 0
        var high = keys.size
        while (low < high) {
            val middle = (low + high) / 2
            if (keys[middle] <= x) low = middle + 1 else high = middle
        }
        return if (low == 0) 0 else values[low - 1]
    }
}

/** slotsは列、month、規則の順に番号を振る。 */
class Program(val columns: List<String>) {
    val slots: MutableMap<String, Int> = (columns + "month").withIndex().associateTo(HashMap()) { it.value to it.index }
    val ruleNames = mutableListOf<String>()
    val roots = mutableListOf<Node>()
    val tables = mutableListOf<Table>()
    val outputs = mutableListOf<String>()
}

private val FUNCTIONS = setOf("if", "min", "max", "lookup")
private val SPACES = Regex("""\s+""")
private val TOKEN = Regex("""[0-9]+|[a-z_][a-z0-9_]*|\S""")

class RuleParser(columns: List<String>) {
    private val program = Program(columns)
    private val tableNumbers = HashMap<String, Int>()
    private var line = 0
    private var tokens = emptyList<String>()
    private var position = 0

    fun parse(text: String): Program {
        for (content in splitLines(text)) {
            line++
            parseLine(content)
        }
        if (program.outputs.isEmpty()) throw PayrollException("rules: no output")
        return program
    }

    private fun fail(message: String): Nothing = throw PayrollException("rules:$line: $message")

    private fun syntaxError(): Nothing = fail("syntax error")

    private fun parseLine(content: String) {
        val words = content.trim().split(SPACES)
        when {
            words[0].isEmpty() || words[0].startsWith("#") -> return
            words[0] == "table" -> parseTable(words.drop(1))
            words[0] == "output" -> parseOutput(words.drop(1))
            else -> parseRule(content)
        }
    }

    private fun parseTable(words: List<String>) {
        if (words.size < 2 || !isName(words[0])) syntaxError()
        if (words[0] in tableNumbers) fail("duplicate name ${words[0]}")
        val pairs = words.drop(1).map { pair ->
            val numbers = pair.split(':')
            if (numbers.size != 2) syntaxError()
            number(numbers[0]) to number(numbers[1])
        }
        if ((1..<pairs.size).any { pairs[it - 1].first >= pairs[it].first }) syntaxError()
        tableNumbers[words[0]] = program.tables.size
        program.tables += Table(pairs.map { it.first }.toLongArray(), pairs.map { it.second }.toLongArray())
    }

    private fun parseOutput(names: List<String>) {
        if (names.isEmpty()) syntaxError()
        names.forEach(::slot)
        program.outputs += names
    }

    private fun parseRule(content: String) {
        tokens = TOKEN.findAll(content).map { it.value }.toList()
        position = 0
        val name = advance()
        if (!isName(name)) syntaxError()
        expect("=")
        if (name in FUNCTIONS) fail("reserved name $name")
        if (name in program.slots) fail("duplicate name $name")
        val root = expression()
        expect("")
        program.slots[name] = program.slots.size
        program.ruleNames += name
        program.roots += root
    }

    private fun peek(): String = tokens.getOrElse(position) { "" }

    private fun advance(): String = peek().also { position++ }

    private fun expect(token: String) {
        if (advance() != token) syntaxError()
    }

    private fun slot(name: String): Int = program.slots[name] ?: fail("undefined variable $name")

    private fun number(text: String): Long = if (isDigits(text)) text.toLong() else syntaxError()

    private fun expression(): Node {
        val left = sum()
        if (peek() != ">") return left
        advance()
        return Node.Binary(BinaryOp.GT, left, sum())
    }

    private fun sum(): Node = binary(mapOf("+" to BinaryOp.ADD, "-" to BinaryOp.SUB), ::product)

    private fun product(): Node = binary(mapOf("*" to BinaryOp.MUL, "/" to BinaryOp.DIV), ::primary)

    private fun binary(ops: Map<String, BinaryOp>, operand: () -> Node): Node {
        var left = operand()
        while (true) {
            val op = ops[peek()] ?: return left
            advance()
            left = Node.Binary(op, left, operand())
        }
    }

    private fun primary(): Node {
        val token = advance()
        return when {
            token == "(" -> argument(")")
            token in FUNCTIONS -> function(token)
            isName(token) -> Node.Var(slot(token), token)
            else -> Node.Const(number(token))
        }
    }

    private fun function(name: String): Node {
        expect("(")
        return when (name) {
            "if" -> Node.If(argument(","), argument(","), argument(")"))
            "min" -> Node.Binary(BinaryOp.MIN, argument(","), argument(")"))
            "max" -> Node.Binary(BinaryOp.MAX, argument(","), argument(")"))
            else -> lookup()
        }
    }

    private fun lookup(): Node {
        val name = advance()
        if (!isName(name)) syntaxError()
        val table = tableNumbers[name] ?: fail("undefined table $name")
        expect(",")
        return Node.Lookup(table, argument(")"))
    }

    private fun argument(end: String): Node = expression().also { expect(end) }
}
