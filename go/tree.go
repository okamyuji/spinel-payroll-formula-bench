package main

type tree struct{ program *program }

func (t *tree) name() string { return "tree" }

func (t *tree) calculate(e *employees, months int) ([]int64, error) {
	var results []int64
	for row := range e.count {
		for month := 1; month <= months; month++ {
			env := map[string]int64{}
			for i, name := range t.program.columns {
				env[name] = e.values[row*len(t.program.columns)+i]
			}
			env["month"] = int64(month)
			for i, name := range t.program.ruleNames {
				value, err := t.evaluate(t.program.roots[i], env)
				if err != nil {
					return nil, ruleError(e.id(row), month, err, name)
				}
				env[name] = value
			}
			for _, name := range t.program.outputs {
				results = append(results, env[name])
			}
		}
	}
	return results, nil
}

func (t *tree) evaluate(n *node, env map[string]int64) (int64, error) {
	switch n.op {
	case opConst:
		return n.value, nil
	case opVar:
		return env[n.name], nil
	}
	x, err := t.evaluate(n.a, env)
	if err != nil {
		return 0, err
	}
	switch n.op {
	case opLookup:
		return t.program.tables[n.value].lookup(x), nil
	case opIf:
		if x != 0 {
			return t.evaluate(n.b, env)
		}
		return t.evaluate(n.c, env)
	}
	y, err := t.evaluate(n.b, env)
	if err != nil {
		return 0, err
	}
	return apply(n.op, x, y)
}

func apply(code op, x, y int64) (int64, error) {
	switch code {
	case opAdd:
		return add(x, y)
	case opSub:
		return sub(x, y)
	case opMul:
		return mul(x, y)
	case opDiv:
		return floorDiv(x, y)
	case opGt:
		return greater(x, y), nil
	case opMin:
		return min(x, y), nil
	default:
		return max(x, y), nil
	}
}
