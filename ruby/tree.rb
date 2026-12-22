module Payroll
  class Tree
    def initialize(program)
      @program = program
      @tables = program.tables
      @id = 0
      @month = 0
      @rule = ""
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
      columns = @program.columns
      env = {}
      columns.each_with_index { |name, i| env[name] = employees.values[row * columns.size + i] }
      env["month"] = month
      @id = employees.id(row)
      @month = month
      @program.rule_names.each_with_index do |name, i|
        @rule = name
        env[name] = evaluate(@program.roots[i], env)
      end
      @program.outputs.each { |name| results << env[name] }
    end

    def evaluate(node, env)
      case node.op
      when :const then node.value
      when :var then env[node.name]
      when :add then evaluate(node.a, env) + evaluate(node.b, env)
      when :sub then evaluate(node.a, env) - evaluate(node.b, env)
      when :mul then evaluate(node.a, env) * evaluate(node.b, env)
      when :div then evaluate(node.a, env) / evaluate(node.b, env)
      when :if then evaluate(node.a, env) != 0 ? evaluate(node.b, env) : evaluate(node.c, env)
      when :lookup then @tables[node.value].lookup(evaluate(node.a, env))
      else choose(node.op, evaluate(node.a, env), evaluate(node.b, env))
      end
    end

    def choose(op, x, y)
      case op
      when :gt then x > y ? 1 : 0
      when :min then x < y ? x : y
      else x > y ? x : y
      end
    end
  end
end
