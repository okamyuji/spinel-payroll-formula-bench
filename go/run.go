package main

import (
	"bufio"
	"errors"
	"fmt"
	"io"
	"os"
	"slices"
	"strconv"
	"strings"
	"time"
)

var errUsage = errors.New("usage: payroll tree|vm MONTHS RULES EMPLOYEES")

type engine interface {
	name() string
	calculate(e *employees, months int) ([]int64, error)
}

func run(args []string, stdout, stderr io.Writer) int {
	timing, err := calculatePayroll(args, stdout)
	if err != nil {
		fmt.Fprintf(stderr, "error: %v\n", err)
		return 1
	}
	fmt.Fprintln(stderr, timing)
	return 0
}

func calculatePayroll(args []string, stdout io.Writer) (string, error) {
	if len(args) != 4 || !slices.Contains([]string{"tree", "vm"}, args[0]) {
		return "", errUsage
	}
	months := slices.Index(strings.Fields("1 2 3 4 5 6 7 8 9 10 11 12"), args[1]) + 1
	if months == 0 {
		return "", errUsage
	}
	started := time.Now()
	e, p, err := load(args[2], args[3])
	if err != nil {
		return "", err
	}
	loaded := time.Now()
	var eng engine = &tree{program: p}
	if args[0] == "vm" {
		eng = newVM(p)
	}
	results, err := eng.calculate(e, months)
	if err != nil {
		return "", err
	}
	evaluated := time.Now()
	if err := write(stdout, p.outputs, e, months, results); err != nil {
		return "", fmt.Errorf("cannot write output: %w", err)
	}
	return fmt.Sprintf("engine=%s load_ms=%.1f eval_ms=%.1f write_ms=%.1f",
		eng.name(), milliseconds(loaded.Sub(started)), milliseconds(evaluated.Sub(loaded)), milliseconds(time.Since(evaluated))), nil
}

func milliseconds(d time.Duration) float64 { return d.Seconds() * 1000 }

func load(rulesPath, employeesPath string) (*employees, *program, error) {
	rules, err := os.ReadFile(rulesPath)
	if err != nil {
		return nil, nil, fmt.Errorf("cannot read %s", rulesPath)
	}
	text, err := os.ReadFile(employeesPath)
	if err != nil {
		return nil, nil, fmt.Errorf("cannot read %s", employeesPath)
	}
	e, rows, err := parseHeader(string(text))
	if err != nil {
		return nil, nil, err
	}
	p, err := parseRules(string(rules), e.columns)
	if err != nil {
		return nil, nil, err
	}
	return e, p, e.loadRows(rows)
}

func write(stdout io.Writer, outputs []string, e *employees, months int, results []int64) error {
	w := bufio.NewWriterSize(stdout, 1<<16)
	line := append([]byte("id,month,"), strings.Join(outputs, ",")...)
	line = append(line, '\n')
	w.Write(line) // bufioは最初の失敗を覚えていてFlushが返す
	for row := range e.count {
		for month := range months {
			line = strconv.AppendInt(line[:0], e.id(row), 10)
			line = append(line, ',')
			line = strconv.AppendInt(line, int64(month+1), 10)
			for _, value := range results[:len(outputs)] {
				line = append(line, ',')
				line = strconv.AppendInt(line, value, 10)
			}
			results = results[len(outputs):]
			line = append(line, '\n')
			w.Write(line)
		}
	}
	return w.Flush()
}
