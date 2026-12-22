# frozen_string_literal: true

module Payroll
  # 計算式の行を読むクラスに共通する検査とエラー
  class LineParser
    def initialize(program, table_numbers)
      @program = program
      @table_numbers = table_numbers
      @line = 0
    end

    private

    def fail_line(message)
      raise Error, "rules:#{@line}: #{message}"
    end

    def syntax_error
      fail_line('syntax error')
    end

    def check_variable(name)
      fail_line("undefined variable #{name}") unless @program.slots.key?(name)
    end
  end
end
