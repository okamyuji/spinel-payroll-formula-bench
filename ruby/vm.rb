# frozen_string_literal: true

require_relative 'compiler'

module Payroll
  # 命令列をスタックで実行する実装。Spinelはwhenが整数リテラルのときにCのswitchを出す
  class VM
    def initialize(program)
      @program = program
      @tables = program.tables
      @compiler = Compiler.new(program.roots)
      @outputs = program.outputs.map { |name| program.slots[name] }
      @slots = Array.new(program.slots.size, 0)
      @stack = Array.new(@compiler.code.size, 0)
      @id = 0
      @month = 0
      @rule = 0
    end

    def calculate(employees, months)
      results = [0].clear
      employees.count.times do |row|
        (1..months).each { |month| payslip(employees, row, month, results) }
      end
      results
    rescue ZeroDivisionError
      raise Error, "employee #{@id} month #{@month}: division by zero in #{@program.rule_names[@rule]}"
    rescue RangeError
      raise Error, "employee #{@id} month #{@month}: integer overflow in #{@program.rule_names[@rule]}"
    end

    private

    def payslip(employees, row, month, results)
      width = employees.columns.size
      slots = @slots
      @id = employees.id(row)
      @month = month
      load_columns(slots, employees.values, row * width, width)
      slots[width] = month
      run_rules(slots, width + 1)
      @outputs.each { |slot| results << slots[slot] }
    end

    def load_columns(slots, values, base, width)
      width.times { |i| slots[i] = values[base + i] }
    end

    def run_rules(slots, first)
      starts = @compiler.starts
      rule = 0
      while rule < starts.size - 1
        @rule = rule
        slots[first + rule] = execute(@compiler.code, @stack, slots, starts[rule], starts[rule + 1])
        rule += 1
      end
    end

    def compare(left, right)
      left > right ? 1 : 0
    end

    # ここで[left, right].minを使うと、Spinelは毎回配列を作る
    def smaller(left, right)
      greater = left > right
      greater ? right : left
    end

    def larger(left, right)
      greater = left > right
      greater ? left : right
    end

    def execute(code, stack, slots, position, stop)
      top = -1
      while position < stop
        argument = code[position + 1]
        case code[position]
        when 0 # const
          top += 1
          stack[top] = argument
        when 1 # load
          top += 1
          stack[top] = slots[argument]
        when 2 # add
          top -= 1
          stack[top] = stack[top] + stack[top + 1]
        when 3 # sub
          top -= 1
          stack[top] = stack[top] - stack[top + 1]
        when 4 # mul
          top -= 1
          stack[top] = stack[top] * stack[top + 1]
        when 5 # div
          top -= 1
          stack[top] = stack[top] / stack[top + 1]
        when 6 # gt
          top -= 1
          stack[top] = compare(stack[top], stack[top + 1])
        when 7 # min
          top -= 1
          stack[top] = smaller(stack[top], stack[top + 1])
        when 8 # max
          top -= 1
          stack[top] = larger(stack[top], stack[top + 1])
        when 9 # jump if zero
          top -= 1
          position = argument - 2 if stack[top + 1].zero?
        when 10 # jump
          position = argument - 2
        else # lookup
          stack[top] = @tables[argument].lookup(stack[top])
        end
        position += 2
      end
      stack[0]
    end
  end
end
