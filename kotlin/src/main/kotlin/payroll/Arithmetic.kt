package payroll

class DivisionByZero : ArithmeticException()

fun apply(op: BinaryOp, x: Long, y: Long): Long =
    when (op) {
        BinaryOp.ADD -> Math.addExact(x, y)
        BinaryOp.SUB -> Math.subtractExact(x, y)
        BinaryOp.MUL -> Math.multiplyExact(x, y)
        BinaryOp.DIV -> floorDivide(x, y)
        BinaryOp.GT -> if (x > y) 1 else 0
        BinaryOp.MIN -> minOf(x, y)
        BinaryOp.MAX -> maxOf(x, y)
    }

fun floorDivide(x: Long, y: Long): Long {
    if (y == 0L) throw DivisionByZero()
    // Math.floorDivはLong.MIN_VALUE / -1の桁あふれを知らせない
    return if (y == -1L) Math.negateExact(x) else Math.floorDiv(x, y)
}

fun calculationFailure(id: Long, month: Int, cause: ArithmeticException, rule: String): PayrollException {
    val reason = if (cause is DivisionByZero) "division by zero" else "integer overflow"
    return PayrollException("employee $id month $month: $reason in $rule")
}
