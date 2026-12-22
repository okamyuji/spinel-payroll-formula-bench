package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"
)

func writeFile(t *testing.T, name, text string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), name)
	if err := os.WriteFile(path, []byte(text), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestSharedCases(t *testing.T) {
	paths, err := filepath.Glob("../testdata/cases/*.txt")
	if err != nil || len(paths) == 0 {
		t.Fatalf("no cases: %v", err)
	}
	for _, path := range paths {
		text, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		parts := strings.Split(string(text), "\n---\n")
		rules, employees, expected := writeFile(t, "r", parts[0]), writeFile(t, "e", parts[1]), parts[2]
		for _, engine := range []string{"tree", "vm"} {
			t.Run(filepath.Base(path)+"/"+engine, func(t *testing.T) {
				var stdout, stderr bytes.Buffer
				code := run([]string{engine, "2", rules, employees}, &stdout, &stderr)
				got, wantCode := stdout.String(), 0
				if strings.HasPrefix(expected, "error:") {
					got, wantCode = stdout.String()+stderr.String(), 1
				}
				if got != expected || code != wantCode {
					t.Errorf("code=%d\ngot:  %q\nwant: %q", code, got, expected)
				}
			})
		}
	}
}

func TestRejectsBadArguments(t *testing.T) {
	for _, args := range []string{"", "tree 1 r", "tree 1 r e x", "jit 1 r e", "tree 0 r e", "tree 13 r e", "tree 20 r e", "vm 1x r e", "vm 012 r e", "vm +1 r e"} {
		var stdout, stderr bytes.Buffer
		code := run(strings.Fields(args), &stdout, &stderr)
		if code != 1 || stderr.String() != "error: usage: payroll tree|vm MONTHS RULES EMPLOYEES\n" {
			t.Errorf("%q: code=%d stderr=%q", args, code, stderr.String())
		}
	}
}

func TestReportsUnreadableFiles(t *testing.T) {
	rules := writeFile(t, "r", "output id\n")
	for _, args := range [][]string{{"tree", "1", "/none/a", "/none/b"}, {"tree", "1", rules, "/none/a"}} {
		var stdout, stderr bytes.Buffer
		code := run(args, &stdout, &stderr)
		if code != 1 || stderr.String() != "error: cannot read /none/a\n" {
			t.Errorf("%q: code=%d stderr=%q", args, code, stderr.String())
		}
	}
}

func TestTwelveMonthsAndTimings(t *testing.T) {
	var employees, want strings.Builder
	employees.WriteString("id\n")
	want.WriteString("id,month,id\n")
	for i := 1; i <= 3000; i++ {
		fmt.Fprintf(&employees, "%d\n", i)
		for m := 1; m <= 12; m++ {
			fmt.Fprintf(&want, "%d,%d,%d\n", i, m, i)
		}
	}
	var stdout, stderr bytes.Buffer
	code := run([]string{"tree", "12", writeFile(t, "r", "output id\n"), writeFile(t, "e", employees.String())}, &stdout, &stderr)
	if code != 0 || stdout.String() != want.String() {
		t.Errorf("code=%d, output differs", code)
	}
	if !regexp.MustCompile(`^engine=tree load_ms=\d+\.\d eval_ms=\d+\.\d write_ms=\d+\.\d\n$`).MatchString(stderr.String()) {
		t.Errorf("timing line: %q", stderr.String())
	}
}

func TestReportsEngineThatRan(t *testing.T) {
	rules, employees := writeFile(t, "r", "output id\n"), writeFile(t, "e", "id\n1\n")
	for _, name := range []string{"tree", "vm"} {
		var stdout, stderr bytes.Buffer
		run([]string{name, "1", rules, employees}, &stdout, &stderr)
		if !strings.HasPrefix(stderr.String(), "engine="+name+" ") {
			t.Errorf("%s: %q", name, stderr.String())
		}
	}
}

func TestMilliseconds(t *testing.T) {
	if got := milliseconds(1500 * time.Microsecond); got != 1.5 {
		t.Errorf("got %v", got)
	}
}

type brokenWriter struct{}

func (brokenWriter) Write([]byte) (int, error) { return 0, errors.New("disk full") }

func TestReportsWriteFailure(t *testing.T) {
	var stderr bytes.Buffer
	code := run([]string{"vm", "1", writeFile(t, "r", "output id\n"), writeFile(t, "e", "id\n1\n")}, brokenWriter{}, &stderr)
	if code != 1 || stderr.String() != "error: cannot write output: disk full\n" {
		t.Errorf("code=%d stderr=%q", code, stderr.String())
	}
}
