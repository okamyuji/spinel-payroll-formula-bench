package payroll

class Tree(private val program: Program) : Engine {
    override val name = "tree"

    override fun calculate(employees: Employees, months: Int): LongArray {
        val results = LongArray(employees.count * months * program.outputs.size)
        var position = 0
        for (row in 0..<employees.count) {
            for (month in 1..months) {
                val env = payslip(employees, row, month)
                for (output in program.outputs) results[position++] = env.getValue(output)
            }
        }
        return results
    }

    private fun payslip(employees: Employees, row: Int, month: Int): Map<String, Long> {
        val env = HashMap<String, Long>()
        program.columns.forEachIndexed { i, column -> env[column] = employees.values[row * program.columns.size + i] }
        env["month"] = month.toLong()
        program.ruleNames.forEachIndexed { i, rule ->
            env[rule] = try {
                evaluate(program.roots[i], env)
            } catch (e: ArithmeticException) {
                throw calculationFailure(employees.id(row), month, e, rule)
            }
        }
        return env
    }

    private fun evaluate(node: Node, env: Map<String, Long>): Long =
        when (node) {
            is Node.Const -> node.value
            is Node.Var -> env.getValue(node.name)
            is Node.Binary -> apply(node.op, evaluate(node.a, env), evaluate(node.b, env))
            is Node.If -> evaluate(if (evaluate(node.condition, env) != 0L) node.a else node.b, env)
            is Node.Lookup -> program.tables[node.table].lookup(evaluate(node.a, env))
        }
}
