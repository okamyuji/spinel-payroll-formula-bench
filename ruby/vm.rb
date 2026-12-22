module Payroll
  # 命令は[命令番号, 引数]の2要素で並べる。Spinelはwhenが整数リテラルのときにCのswitchを出す
  class VM
    def initialize(program)
      @program = program
      @tables = program.tables
      @code = [0]
      @code.clear
      @starts = [0]
      program.roots.each do |root|
        emit(root)
        @starts << @code.size
      end
      @stack = Array.new(@code.size + 1, 0)
      @id = 0
      @month = 0
      @rule = 0
    end

    def calculate(employees, months)
      outputs = @program.outputs.map { |name| @program.slots[name] }
      slots = Array.new(@program.slots.size, 0)
      width = employees.columns.size
      values = employees.values
      results = [0]
      results.clear
      row = 0
      while row < employees.count
        base = row * width
        @id = values[base]
        month = 1
        while month <= months
          i = 0
          while i < width
            slots[i] = values[base + i]
            i += 1
          end
          slots[width] = month
          @month = month
          run_rules(slots, width + 1)
          i = 0
          while i < outputs.size
            results << slots[outputs[i]]
            i += 1
          end
          month += 1
        end
        row += 1
      end
      results
    rescue ZeroDivisionError
      raise Error, "employee #{@id} month #{@month}: division by zero in #{@program.rule_names[@rule]}"
    rescue RangeError
      raise Error, "employee #{@id} month #{@month}: integer overflow in #{@program.rule_names[@rule]}"
    end

    private

    def put(op, argument)
      @code << op << argument
    end

    def emit(node)
      case node.op
      when :const then put(0, node.value)
      when :var then put(1, node.value)
      when :if then emit_if(node)
      when :lookup
        emit(node.a)
        put(11, node.value)
      else
        emit(node.a)
        emit(node.b)
        put(binary_code(node.op), 0)
      end
    end

    def binary_code(op)
      case op
      when :add then 2
      when :sub then 3
      when :mul then 4
      when :div then 5
      when :gt then 6
      when :min then 7
      else 8
      end
    end

    def emit_if(node)
      emit(node.a)
      put(9, 0)
      to_else = @code.size - 1
      emit(node.b)
      put(10, 0)
      to_end = @code.size - 1
      @code[to_else] = @code.size
      emit(node.c)
      @code[to_end] = @code.size
    end

    def run_rules(slots, first)
      rule = 0
      last = @starts.size - 1
      while rule < last
        @rule = rule
        slots[first + rule] = execute(@code, @stack, slots, @starts[rule], @starts[rule + 1])
        rule += 1
      end
    end

    def smaller(x, y)
      x < y ? x : y
    end

    def larger(x, y)
      x > y ? x : y
    end

    def execute(code, stack, slots, pc, stop)
      top = -1
      while pc < stop
        argument = code[pc + 1]
        case code[pc]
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
          stack[top] = stack[top] > stack[top + 1] ? 1 : 0
        when 7 # min
          top -= 1
          stack[top] = smaller(stack[top], stack[top + 1])
        when 8 # max
          top -= 1
          stack[top] = larger(stack[top], stack[top + 1])
        when 9 # jump if zero
          top -= 1
          pc = argument - 2 if stack[top + 1] == 0
        when 10 # jump
          pc = argument - 2
        else # lookup
          stack[top] = @tables[argument].lookup(stack[top])
        end
        pc += 2
      end
      stack[0]
    end
  end
end
