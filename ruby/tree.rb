# frozen_string_literal: true

module Payroll
  # 構文木をたどり、変数を名前で引く実装
  class Tree
    def initialize(program)
      @program = program
      @tables = program.tables
      @id = 0
      @month = 0
      @rule = ''
    end

    def calculate(employees, months)
      results = []
      employees.count.times do |row|
        (1..months).each { |month| payslip(employees, row, month, results) }
      end
      results
    rescue ZeroDivisionError
      raise Error, "employee #{@id} month #{@month}: division by zero in #{@rule}"
    rescue RangeError
      raise Error, "employee #{@id} month #{@month}: integer overflow in #{@rule}"
    end

    private

    def payslip(employees, row, month, results)
      @id = employees.id(row)
      @month = month
      # 空の{}を別のメソッドに渡すと、Spinelは値の型を決められない
      env = { 'month' => month }
      load_columns(employees, row, env)
      run_rules(env)
      @program.outputs.each { |name| results << env[name] }
    end

    def load_columns(employees, row, env)
      columns = @program.columns
      base = row * columns.size
      columns.each_with_index { |name, i| env[name] = employees.values[base + i] }
    end

    def run_rules(env)
      @program.rule_names.each_with_index do |name, i|
        @rule = name
        env[name] = evaluate(@program.roots[i], env)
      end
    end

    def evaluate(node, env)
      case node.kind
      when :const then node.value
      when :var then env[node.name]
      when :if then evaluate(evaluate(node.first, env).zero? ? node.third : node.second, env)
      when :lookup then @tables[node.value].lookup(evaluate(node.first, env))
      else binary(node, env)
      end
    end

    def binary(node, env)
      left = evaluate(node.first, env)
      right = evaluate(node.second, env)
      case node.kind
      when :add then left + right
      when :sub then left - right
      when :mul then left * right
      when :div then left / right
      else choose(node.kind, left, right)
      end
    end

    def choose(kind, left, right)
      # ここで[left, right].minを使うと、Spinelは毎回配列を作る
      greater = left > right
      case kind
      when :gt then greater ? 1 : 0
      when :min then greater ? right : left
      else greater ? left : right
      end
    end
  end
end
