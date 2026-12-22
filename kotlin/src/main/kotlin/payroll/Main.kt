package payroll

import java.io.FileDescriptor
import java.io.FileOutputStream
import kotlin.system.exitProcess

// System.outは書き込みの失敗を隠すので、標準出力を直接開く
fun main(args: Array<String>) {
    exitProcess(run(args.toList(), FileOutputStream(FileDescriptor.out), System.err))
}
