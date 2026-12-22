package main

import (
	"errors"
	"fmt"
	"slices"
	"sort"
	"strconv"
	"strings"
)

type op int

const (
	opConst op = iota
	opVar
	opAdd
	opSub
	opMul
	opDiv
	opGt
	opMin
	opMax
	opIf
	opLookup
)

type node struct {
	op      op
	value   int64 // 定数、変数の番号、等級表の番号
	name    string
	a, b, c *node
}

type table struct{ keys, values []int64 }

func (t *table) lookup(x int64) int64 {
	i := sort.Search(len(t.keys), func(i int) bool { return t.keys[i] > x })
	if i == 0 {
		return 0
	}
	return t.values[i-1]
}

// program のslotsは列、month、規則の順に番号を振る。
type program struct {
	columns   []string
	slots     map[string]int
	ruleNames []string
	roots     []*node
	tables    []table
	outputs   []string
}

type ruleParser struct {
	program      *program
	tableNumbers map[string]int
	tokens       []string
}

var errSyntax = errors.New("syntax error")

var functions = []string{"if", "min", "max", "lookup"}

func parseRules(text string, columns []string) (*program, error) {
	p := &program{columns: columns, slots: map[string]int{}}
	for i, name := range columns {
		p.slots[name] = i
	}
	p.slots["month"] = len(columns)
	parser := &ruleParser{program: p, tableNumbers: map[string]int{}}
	number := 0
	for line := range strings.Lines(text) {
		number++
		if err := parser.parseLine(trimLineEnd(line)); err != nil {
			return nil, fmt.Errorf("rules:%d: %w", number, err)
		}
	}
	if len(p.outputs) == 0 {
		return nil, errors.New("rules: no output")
	}
	return p, nil
}

func (r *ruleParser) parseLine(line string) error {
	words := strings.FieldsFunc(line, isSpace)
	switch {
	case len(words) == 0 || words[0][0] == '#':
		return nil
	case words[0] == "table":
		return r.parseTable(words[1:])
	case words[0] == "output":
		return r.parseOutput(words[1:])
	default:
		return r.parseRule(line)
	}
}

func (r *ruleParser) parseTable(words []string) error {
	if len(words) < 2 || !isName(words[0]) {
		return errSyntax
	}
	if _, found := r.tableNumbers[words[0]]; found {
		return fmt.Errorf("duplicate name %s", words[0])
	}
	var t table
	for _, pair := range words[1:] {
		left, right, _ := strings.Cut(pair, ":")
		if !isDigits(left) || !isDigits(right) {
			return errSyntax
		}
		key, _ := parseInteger(left)
		value, _ := parseInteger(right)
		if len(t.keys) > 0 && t.keys[len(t.keys)-1] >= key {
			return errSyntax
		}
		t.keys, t.values = append(t.keys, key), append(t.values, value)
	}
	r.tableNumbers[words[0]] = len(r.program.tables)
	r.program.tables = append(r.program.tables, t)
	return nil
}

func (r *ruleParser) parseOutput(names []string) error {
	if len(names) == 0 {
		return errSyntax
	}
	for _, name := range names {
		if _, err := r.variable(name); err != nil {
			return err
		}
	}
	r.program.outputs = append(r.program.outputs, names...)
	return nil
}

func (r *ruleParser) parseRule(line string) error {
	r.tokens = tokenize(line)
	name := r.advance()
	if !isName(name) || r.advance() != "=" {
		return errSyntax
	}
	if slices.Contains(functions, name) {
		return fmt.Errorf("reserved name %s", name)
	}
	if _, found := r.program.slots[name]; found {
		return fmt.Errorf("duplicate name %s", name)
	}
	root, err := r.expression()
	if err != nil {
		return err
	}
	if len(r.tokens) > 0 {
		return errSyntax
	}
	r.program.slots[name] = len(r.program.slots)
	r.program.ruleNames = append(r.program.ruleNames, name)
	r.program.roots = append(r.program.roots, root)
	return nil
}

func tokenize(line string) []string {
	var tokens []string
	for line = strings.TrimLeftFunc(line, isSpace); line != ""; line = strings.TrimLeftFunc(line, isSpace) {
		length := 1
		if isNameStart(line[0]) {
			length = nameLength(line)
		} else if isDigit(line[0]) {
			length = len(line) - len(strings.TrimLeft(line, "0123456789"))
		}
		tokens = append(tokens, line[:length])
		line = line[length:]
	}
	return tokens
}

func (r *ruleParser) peek() string {
	if len(r.tokens) == 0 {
		return ""
	}
	return r.tokens[0]
}

func (r *ruleParser) advance() string {
	token := r.peek()
	r.tokens = r.tokens[min(1, len(r.tokens)):]
	return token
}

func (r *ruleParser) variable(name string) (int, error) {
	slot, found := r.program.slots[name]
	if !found {
		return 0, fmt.Errorf("undefined variable %s", name)
	}
	return slot, nil
}

func (r *ruleParser) expression() (*node, error) {
	left, err := r.sum()
	if err != nil || r.peek() != ">" {
		return left, err
	}
	r.advance()
	right, err := r.sum()
	return &node{op: opGt, a: left, b: right}, err
}

func (r *ruleParser) sum() (*node, error) {
	return r.binary(map[string]op{"+": opAdd, "-": opSub}, r.product)
}

func (r *ruleParser) product() (*node, error) {
	return r.binary(map[string]op{"*": opMul, "/": opDiv}, r.primary)
}

func (r *ruleParser) binary(ops map[string]op, operand func() (*node, error)) (*node, error) {
	left, err := operand()
	for err == nil {
		code, found := ops[r.peek()]
		if !found {
			break
		}
		r.advance()
		var right *node
		right, err = operand()
		left = &node{op: code, a: left, b: right}
	}
	return left, err
}

func (r *ruleParser) primary() (*node, error) {
	token := r.advance()
	switch {
	case isDigits(token):
		value, err := strconv.ParseInt(token, 10, 64)
		return &node{op: opConst, value: value}, err
	case token == "(":
		n, err := r.expression()
		return n, r.expect(")", err)
	case !isName(token):
		return nil, errSyntax
	case slices.Contains(functions, token):
		return r.function(token)
	default:
		slot, err := r.variable(token)
		return &node{op: opVar, value: int64(slot), name: token}, err
	}
}

func (r *ruleParser) expect(token string, err error) error {
	if err == nil && r.advance() != token {
		return errSyntax
	}
	return err
}

func (r *ruleParser) function(name string) (*node, error) {
	if err := r.expect("(", nil); err != nil {
		return nil, err
	}
	switch name {
	case "lookup":
		return r.lookup()
	case "if":
		args, err := r.arguments(3)
		return &node{op: opIf, a: args[0], b: args[1], c: args[2]}, err
	case "min":
		args, err := r.arguments(2)
		return &node{op: opMin, a: args[0], b: args[1]}, err
	default:
		args, err := r.arguments(2)
		return &node{op: opMax, a: args[0], b: args[1]}, err
	}
}

func (r *ruleParser) arguments(count int) ([3]*node, error) {
	var args [3]*node
	for i := range count {
		n, err := r.expression()
		end := ","
		if i == count-1 {
			end = ")"
		}
		if err := r.expect(end, err); err != nil {
			return args, err
		}
		args[i] = n
	}
	return args, nil
}

func (r *ruleParser) lookup() (*node, error) {
	name := r.advance()
	if !isName(name) {
		return nil, errSyntax
	}
	number, found := r.tableNumbers[name]
	if !found {
		return nil, fmt.Errorf("undefined table %s", name)
	}
	if err := r.expect(",", nil); err != nil {
		return nil, err
	}
	args, err := r.arguments(1)
	return &node{op: opLookup, value: int64(number), a: args[0]}, err
}
