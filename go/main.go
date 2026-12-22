// Command payroll は計算式と従業員のCSVから給与明細を計算する。
package main

import "os"

func main() { os.Exit(run(os.Args[1:], os.Stdout, os.Stderr)) }
