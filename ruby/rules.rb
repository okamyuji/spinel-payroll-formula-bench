module Payroll
  class Error < StandardError; end

  NAME = /\A[a-z_][a-z0-9_]*\z/
  FUNCTIONS = %w[if min max lookup]

  # 改行のあとに残るCRは1つだけ除く
  def self.split_lines(text)
    text.each_line.map { |line| line.delete_suffix("\n").delete_suffix("\r") }
  end

  class Node
    attr_reader :op, :value, :name, :a, :b, :c

    def initialize(op, value, name, a, b, c)
      @op = op
      @value = value
      @name = name
      @a = a
      @b = b
      @c = c
    end
  end

  class Table
    def initialize(keys, values)
      @keys = keys
      @values = values
    end

    def lookup(x)
      low = 0
      high = @keys.size
      while low < high
        middle = (low + high) / 2
        if @keys[middle] <= x
          low = middle + 1
        else
          high = middle
        end
      end
      low == 0 ? 0 : @values[low - 1]
    end
  end

  # slotsは列、month、規則の順に番号を振る
  class Program
    attr_reader :columns, :slots, :rule_names, :roots, :tables, :outputs

    def initialize(columns)
      @columns = columns
      @slots = {}
      columns.each { |name| @slots[name] = @slots.size }
      @slots["month"] = @slots.size
      @rule_names = []
      @roots = []
      @tables = []
      @outputs = []
    end

    def add_rule(name, root)
      @slots[name] = @slots.size
      @rule_names << name
      @roots << root
    end
  end

  class RuleParser
    def initialize(columns)
      @program = Program.new(columns)
      @table_numbers = {}
      @line = 0
      @tokens = [""]
      @position = 0
    end

    def parse(text)
      Payroll.split_lines(text).each do |line|
        @line += 1
        parse_line(line)
      end
      raise Error, "rules: no output" if @program.outputs.empty?

      @program
    end

    private

    def fail_line(message)
      raise Error, "rules:#{@line}: #{message}"
    end

    def syntax_error
      fail_line("syntax error")
    end

    def parse_line(line)
      words = line.scan(/[^ \t]+/)
      return if words.empty? || words[0].start_with?("#")

      case words[0]
      when "table" then parse_table(words)
      when "output" then parse_output(words)
      else parse_rule(line)
      end
    end

    def parse_table(words)
      syntax_error if words.size < 3 || !words[1].match?(NAME)
      name = words[1]
      fail_line("duplicate name #{name}") if @table_numbers.key?(name)
      keys = []
      values = []
      words.drop(2).each do |pair|
        syntax_error unless pair.match?(/\A\d{1,18}:\d{1,18}\z/)
        key, value = pair.split(":")
        syntax_error if !keys.empty? && keys[-1] >= key.to_i
        keys << key.to_i
        values << value.to_i
      end
      @table_numbers[name] = @program.tables.size
      @program.tables << Table.new(keys, values)
    end

    def parse_output(words)
      syntax_error if words.size < 2
      words.drop(1).each do |name|
        check_variable(name)
        @program.outputs << name
      end
    end

    def parse_rule(line)
      @tokens = line.scan(/\d+|[a-z_][a-z0-9_]*|[^ \t]/)
      @position = 0
      name = advance
      syntax_error unless name.match?(NAME)
      expect("=")
      fail_line("reserved name #{name}") if FUNCTIONS.include?(name)
      fail_line("duplicate name #{name}") if @program.slots.key?(name)
      root = expression
      syntax_error unless peek == ""
      @program.add_rule(name, root)
    end

    def peek
      @position < @tokens.size ? @tokens[@position] : ""
    end

    def advance
      token = peek
      @position += 1
      token
    end

    def expect(token)
      syntax_error unless advance == token
    end

    def check_variable(name)
      fail_line("undefined variable #{name}") unless @program.slots.key?(name)
    end

    def binary(op, a, b)
      Node.new(op, 0, "", a, b, nil)
    end

    def expression
      left = sum
      return left unless peek == ">"

      advance
      binary(:gt, left, sum)
    end

    def sum
      left = product
      while peek == "+" || peek == "-"
        op = advance == "+" ? :add : :sub
        left = binary(op, left, product)
      end
      left
    end

    def product
      left = primary
      while peek == "*" || peek == "/"
        op = advance == "*" ? :mul : :div
        left = binary(op, left, primary)
      end
      left
    end

    def primary
      token = advance
      return number(token) if token.match?(/\A\d/)
      return parenthesized if token == "("

      syntax_error unless token.match?(NAME)
      return function(token) if FUNCTIONS.include?(token)

      check_variable(token)
      Node.new(:var, @program.slots[token], token, nil, nil, nil)
    end

    def number(token)
      syntax_error if token.size > 18
      Node.new(:const, token.to_i, "", nil, nil, nil)
    end

    def parenthesized
      node = expression
      expect(")")
      node
    end

    def function(name)
      expect("(")
      return lookup if name == "lookup"

      a = expression
      expect(",")
      b = expression
      return finish(Node.new(name == "min" ? :min : :max, 0, "", a, b, nil)) unless name == "if"

      expect(",")
      finish(Node.new(:if, 0, "", a, b, expression))
    end

    def lookup
      name = advance
      syntax_error unless name.match?(NAME)
      fail_line("undefined table #{name}") unless @table_numbers.key?(name)
      expect(",")
      finish(Node.new(:lookup, @table_numbers[name], "", expression, nil, nil))
    end

    def finish(node)
      expect(")")
      node
    end
  end
end
