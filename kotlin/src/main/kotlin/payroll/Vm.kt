package payroll

private const val CONST = 0
private const val LOAD = 1
private const val ADD = 2
private const val SUB = 3
private const val MUL = 4
private const val DIV = 5
private const val GT = 6
private const val MIN = 7
private const val MAX = 8
private const val JUMP_ZERO = 9
private const val JUMP = 10
private const val LOOKUP = 11

/** 命令は[命令番号, 引数]の2要素で並べる。 */
class Vm(private val program: Program) : Engine {
    override val name = "vm"

    private val code: LongArray
    private val starts: IntArray
    private val tables = program.tables.toTypedArray()

    init {
        val emitted = mutableListOf<Long>()
        val positions = mutableListOf(0)
        for (root in program.roots) {
            emit(root, emitted)
            positions += emitted.size
        }
        code = emitted.toLongArray()
        starts = positions.toIntArray()
    }

    private fun put(out: MutableList<Long>, operation: Int, argument: Long) {
        out += operation.toLong()
        out += argument
    }

    private fun emit(node: Node, out: MutableList<Long>) {
        when (node) {
            is Node.Const -> put(out, CONST, node.value)
            is Node.Var -> put(out, LOAD, node.slot.toLong())
            is Node.Binary -> {
                emit(node.a, out)
                emit(node.b, out)
                put(out, binaryCode(node.op), 0)
            }
            is Node.If -> emitIf(node, out)
            is Node.Lookup -> {
                emit(node.a, out)
                put(out, LOOKUP, node.table.toLong())
            }
        }
    }

    private fun emitIf(node: Node.If, out: MutableList<Long>) {
        emit(node.condition, out)
        put(out, JUMP_ZERO, 0)
        val toElse = out.lastIndex
        emit(node.a, out)
        put(out, JUMP, 0)
        val toEnd = out.lastIndex
        out[toElse] = out.size.toLong()
        emit(node.b, out)
        out[toEnd] = out.size.toLong()
    }

    private fun binaryCode(op: BinaryOp): Int =
        when (op) {
            BinaryOp.ADD -> ADD
            BinaryOp.SUB -> SUB
            BinaryOp.MUL -> MUL
            BinaryOp.DIV -> DIV
            BinaryOp.GT -> GT
            BinaryOp.MIN -> MIN
            BinaryOp.MAX -> MAX
        }

    override fun calculate(employees: Employees, months: Int): LongArray {
        val width = employees.columns.size
        val outputs = program.outputs.map { program.slots.getValue(it) }.toIntArray()
        val slots = LongArray(program.slots.size)
        val stack = LongArray(code.size + 1)
        val results = LongArray(employees.count * months * outputs.size)
        var position = 0
        for (row in 0..<employees.count) {
            for (month in 1..months) {
                employees.values.copyInto(slots, 0, row * width, (row + 1) * width)
                slots[width] = month.toLong()
                runRules(slots, stack, width + 1, employees.id(row), month)
                for (slot in outputs) results[position++] = slots[slot]
            }
        }
        return results
    }

    private fun runRules(slots: LongArray, stack: LongArray, first: Int, id: Long, month: Int) {
        var rule = 0
        try {
            while (rule < starts.size - 1) {
                slots[first + rule] = execute(slots, stack, starts[rule], starts[rule + 1])
                rule++
            }
        } catch (e: ArithmeticException) {
            throw calculationFailure(id, month, e, program.ruleNames[rule])
        }
    }

    private fun execute(slots: LongArray, stack: LongArray, start: Int, stop: Int): Long {
        val code = code
        var pc = start
        var top = -1
        while (pc < stop) {
            val argument = code[pc + 1]
            pc += 2
            when (code[pc - 2].toInt()) {
                CONST -> stack[++top] = argument
                LOAD -> stack[++top] = slots[argument.toInt()]
                ADD -> { top--; stack[top] = Math.addExact(stack[top], stack[top + 1]) }
                SUB -> { top--; stack[top] = Math.subtractExact(stack[top], stack[top + 1]) }
                MUL -> { top--; stack[top] = Math.multiplyExact(stack[top], stack[top + 1]) }
                DIV -> { top--; stack[top] = floorDivide(stack[top], stack[top + 1]) }
                GT -> { top--; stack[top] = if (stack[top] > stack[top + 1]) 1 else 0 }
                MIN -> { top--; stack[top] = minOf(stack[top], stack[top + 1]) }
                MAX -> { top--; stack[top] = maxOf(stack[top], stack[top + 1]) }
                JUMP_ZERO -> if (stack[top--] == 0L) pc = argument.toInt()
                JUMP -> pc = argument.toInt()
                else -> stack[top] = tables[argument.toInt()].lookup(stack[top])
            }
        }
        return stack[0]
    }
}
