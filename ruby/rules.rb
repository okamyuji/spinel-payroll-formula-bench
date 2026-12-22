# frozen_string_literal: true

require_relative 'expression_parser'
require_relative 'program'

module Payroll
  # 計算式のファイルを1行ずつ読んでProgramを組み立てる
  class RuleParser < LineParser
    def initialize(columns)
      super(Program.new(columns), {})
      @expressions = ExpressionParser.new(@program, @table_numbers)
    end

    def parse(text)
      Payroll.split_lines(text).each do |line|
        @line += 1
        parse_line(line)
      end
      raise Error, 'rules: no output' if @program.outputs.empty?

      @program
    end

    private

    def parse_line(line)
      words = line.scan(/[^ \t]+/)
      return if words.empty? || words[0].start_with?('#')

      case words[0]
      when 'table' then parse_table(words)
      when 'output' then parse_output(words)
      else @expressions.parse_rule(line, @line)
      end
    end

    def parse_table(words)
      syntax_error if words.size < 3 || !words[1].match?(NAME)
      name = words[1]
      fail_line("duplicate name #{name}") if @table_numbers.key?(name)
      @table_numbers[name] = @program.tables.size
      @program.tables << parse_pairs(words.drop(2))
    end

    def parse_pairs(pairs)
      keys = []
      values = []
      pairs.each do |pair|
        syntax_error unless pair.match?(/\A\d{1,18}:\d{1,18}\z/)
        key, value = pair.split(':')
        syntax_error if !keys.empty? && keys[-1] >= key.to_i
        keys << key.to_i
        values << value.to_i
      end
      Table.new(keys, values)
    end

    def parse_output(words)
      syntax_error if words.size < 2
      words.drop(1).each do |name|
        check_variable(name)
        @program.outputs << name
      end
    end
  end
end
