# frozen_string_literal: true

require_relative 'line_parser'

module Payroll
  # 「名前 = 式」の行を構文木にする
  class ExpressionParser < LineParser
    def initialize(program, table_numbers)
      super
      @tokens = ['']
      @position = 0
    end

    def parse_rule(text, line)
      @line = line
      @tokens = text.scan(/\d+|[a-z_][a-z0-9_]*|[^ \t]/)
      @position = 0
      name = rule_name
      root = expression
      syntax_error unless peek == ''
      @program.add_rule(name, root)
    end

    private

    def rule_name
      name = advance
      syntax_error unless name.match?(NAME)
      expect('=')
      fail_line("reserved name #{name}") if FUNCTIONS.include?(name)
      fail_line("duplicate name #{name}") if @program.slots.key?(name)
      name
    end

    def peek
      @position < @tokens.size ? @tokens[@position] : ''
    end

    def advance
      token = peek
      @position += 1
      token
    end

    def expect(token)
      syntax_error unless advance == token
    end

    def expression
      left = sum
      return left unless peek == '>'

      advance
      Node.new(:gt, 0).attach(left, sum)
    end

    def sum
      left = product
      while ['+', '-'].include?(peek)
        kind = advance == '+' ? :add : :sub
        left = Node.new(kind, 0).attach(left, product)
      end
      left
    end

    def product
      left = primary
      while ['*', '/'].include?(peek)
        kind = advance == '*' ? :mul : :div
        left = Node.new(kind, 0).attach(left, primary)
      end
      left
    end

    def primary
      token = advance
      return number(token) if token.match?(/\A\d/)
      return finish(expression) if token == '('

      syntax_error unless token.match?(NAME)
      return function(token) if FUNCTIONS.include?(token)

      check_variable(token)
      Node.new(:var, @program.slots[token], token)
    end

    def number(token)
      syntax_error if token.size > 18
      Node.new(:const, token.to_i)
    end

    def function(name)
      expect('(')
      return lookup if name == 'lookup'

      first = expression
      expect(',')
      second = expression
      return finish(Node.new(name == 'min' ? :min : :max, 0).attach(first, second)) unless name == 'if'

      expect(',')
      finish(Node.new(:if, 0).attach(first, second, expression))
    end

    def lookup
      name = advance
      syntax_error unless name.match?(NAME)
      fail_line("undefined table #{name}") unless @table_numbers.key?(name)
      expect(',')
      finish(Node.new(:lookup, @table_numbers[name]).attach(expression))
    end

    def finish(node)
      expect(')')
      node
    end
  end
end
