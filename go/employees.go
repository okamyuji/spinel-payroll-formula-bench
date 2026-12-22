package main

import (
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"
)

type employees struct {
	columns []string
	values  []int64
	count   int
}

func (e *employees) id(row int) int64 { return e.values[row*len(e.columns)] }

func parseHeader(text string) (*employees, string, error) {
	header, rows, _ := strings.Cut(text, "\n")
	e := &employees{columns: strings.Split(trimLineEnd(header), ",")}
	if e.columns[0] != "id" {
		return nil, "", errors.New("employees:1: first column must be id")
	}
	seen := map[string]bool{"month": true}
	for _, name := range e.columns {
		if !isName(name) || slices.Contains([]string{"if", "min", "max", "lookup", "table", "output"}, name) {
			return nil, "", fmt.Errorf("employees:1: invalid column name %s", name)
		}
		if seen[name] {
			return nil, "", fmt.Errorf("employees:1: duplicate name %s", name)
		}
		seen[name] = true
	}
	return e, rows, nil
}

func (e *employees) loadRows(rows string) error {
	number := 1
	for line := range strings.Lines(rows) {
		number++
		fields := strings.Split(trimLineEnd(line), ",")
		if len(fields) != len(e.columns) {
			return fmt.Errorf("employees:%d: expected %d columns", number, len(e.columns))
		}
		for i, field := range fields {
			value, ok := parseInteger(field)
			if !ok {
				return fmt.Errorf("employees:%d: invalid integer in %s", number, e.columns[i])
			}
			e.values = append(e.values, value)
		}
		e.count++
	}
	return nil
}

func parseInteger(field string) (int64, bool) {
	if !isDigits(strings.TrimPrefix(field, "-")) {
		return 0, false
	}
	value, err := strconv.ParseInt(field, 10, 64)
	return value, err == nil
}

// isDigits は1桁から18桁の数字列かどうかを返す。18桁ならint64に必ず収まる。
func isDigits(s string) bool {
	return len(s) >= 1 && len(s) <= 18 && strings.Trim(s, "0123456789") == ""
}

func isName(s string) bool {
	return s != "" && isNameStart(s[0]) && nameLength(s) == len(s)
}

func isNameStart(c byte) bool { return c == '_' || 'a' <= c && c <= 'z' }

// isSpace は計算式で区切りとして扱う文字かどうかを返す。
func isSpace(c rune) bool { return c == ' ' || c == '\t' }

func trimLineEnd(line string) string {
	return strings.TrimSuffix(strings.TrimSuffix(line, "\n"), "\r")
}

func isDigit(c byte) bool { return '0' <= c && c <= '9' }

func nameLength(s string) int {
	n := 0
	for n < len(s) && (isNameStart(s[n]) || isDigit(s[n])) {
		n++
	}
	return n
}
