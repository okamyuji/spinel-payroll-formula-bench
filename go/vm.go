package main

const (
	codeConst int64 = iota
	codeLoad
	codeAdd
	codeSub
	codeMul
	codeDiv
	codeGt
	codeMin
	codeMax
	codeJumpZero
	codeJump
	codeLookup
)

// vm の命令は[命令番号, 引数]の2要素で並べる。
type vm struct {
	program *program
	code    []int64
	starts  []int
	stack   []int64
}

func newVM(p *program) *vm {
	m := &vm{program: p, starts: []int{0}}
	for _, root := range p.roots {
		m.emit(root)
		m.starts = append(m.starts, len(m.code))
	}
	m.stack = make([]int64, len(m.code)+1)
	return m
}

func (m *vm) put(code, argument int64) { m.code = append(m.code, code, argument) }

func (m *vm) emit(n *node) {
	switch n.op {
	case opConst:
		m.put(codeConst, n.value)
	case opVar:
		m.put(codeLoad, n.value)
	case opIf:
		m.emitIf(n)
	case opLookup:
		m.emit(n.a)
		m.put(codeLookup, n.value)
	default:
		m.emit(n.a)
		m.emit(n.b)
		m.put(int64(n.op-opAdd)+codeAdd, 0)
	}
}

func (m *vm) emitIf(n *node) {
	m.emit(n.a)
	m.put(codeJumpZero, 0)
	toElse := len(m.code) - 1
	m.emit(n.b)
	m.put(codeJump, 0)
	toEnd := len(m.code) - 1
	m.code[toElse] = int64(len(m.code))
	m.emit(n.c)
	m.code[toEnd] = int64(len(m.code))
}

func (m *vm) name() string { return "vm" }

func (m *vm) calculate(e *employees, months int) ([]int64, error) {
	width := len(e.columns)
	slots := make([]int64, len(m.program.slots))
	outputs := make([]int, len(m.program.outputs))
	for i, name := range m.program.outputs {
		outputs[i] = m.program.slots[name]
	}
	var results []int64
	for row := range e.count {
		for month := 1; month <= months; month++ {
			copy(slots, e.values[row*width:(row+1)*width])
			slots[width] = int64(month)
			for rule, name := range m.program.ruleNames {
				value, err := m.execute(slots, m.starts[rule], m.starts[rule+1])
				if err != nil {
					return nil, ruleError(e.id(row), month, err, name)
				}
				slots[width+1+rule] = value
			}
			for _, slot := range outputs {
				results = append(results, slots[slot])
			}
		}
	}
	return results, nil
}

func (m *vm) execute(slots []int64, pc, stop int) (int64, error) {
	code, stack, top := m.code, m.stack, -1
	var err error
	for pc < stop {
		argument := code[pc+1]
		switch code[pc] {
		case codeConst:
			top++
			stack[top] = argument
		case codeLoad:
			top++
			stack[top] = slots[argument]
		case codeAdd:
			top--
			stack[top], err = add(stack[top], stack[top+1])
		case codeSub:
			top--
			stack[top], err = sub(stack[top], stack[top+1])
		case codeMul:
			top--
			stack[top], err = mul(stack[top], stack[top+1])
		case codeDiv:
			top--
			stack[top], err = floorDiv(stack[top], stack[top+1])
		case codeGt:
			top--
			stack[top] = greater(stack[top], stack[top+1])
		case codeMin:
			top--
			stack[top] = min(stack[top], stack[top+1])
		case codeMax:
			top--
			stack[top] = max(stack[top], stack[top+1])
		case codeJumpZero:
			top--
			if stack[top+1] == 0 {
				pc = int(argument) - 2
			}
		case codeJump:
			pc = int(argument) - 2
		default:
			stack[top] = m.program.tables[argument].lookup(stack[top])
		}
		if err != nil {
			return 0, err
		}
		pc += 2
	}
	return stack[0], nil
}
