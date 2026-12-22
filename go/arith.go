package main

import (
	"errors"
	"fmt"
	"math"
	"math/bits"
)

var (
	errOverflow = errors.New("integer overflow")
	errDivZero  = errors.New("division by zero")
)

func ruleError(id int64, month int, err error, rule string) error {
	return fmt.Errorf("employee %d month %d: %w in %s", id, month, err, rule)
}

func add(x, y int64) (int64, error) {
	z := x + y
	if (x^z)&(y^z) < 0 {
		return 0, errOverflow
	}
	return z, nil
}

func sub(x, y int64) (int64, error) {
	z := x - y
	if (x^y)&(x^z) < 0 {
		return 0, errOverflow
	}
	return z, nil
}

func mul(x, y int64) (int64, error) {
	hi, lo := bits.Mul64(uint64(x), uint64(y))
	hi -= uint64(x>>63&y) + uint64(y>>63&x) // 符号なしの積の上位を符号付きに直す
	if int64(hi) != int64(lo)>>63 {
		return 0, errOverflow
	}
	return int64(lo), nil
}

// floorDiv は商を負の無限大方向へ丸める。
func floorDiv(x, y int64) (int64, error) {
	if y == 0 {
		return 0, errDivZero
	}
	if x == math.MinInt64 && y == -1 {
		return 0, errOverflow
	}
	q := x / y
	if x%y != 0 {
		q += (x ^ y) >> 63 // 符号が違えば-1、同じなら0
	}
	return q, nil
}

func greater(x, y int64) int64 {
	if x > y {
		return 1
	}
	return 0
}
