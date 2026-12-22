# frozen_string_literal: true

module Payroll
  # 従業員のCSV。値は行をつなげた1本の整数配列に置く
  class Employees
    INVALID_COLUMNS = %w[if min max lookup table output].freeze

    attr_reader :columns, :values, :count

    def initialize(text)
      @lines = Payroll.split_lines(text)
      @columns = @lines.empty? ? [''] : @lines[0].split(',', -1)
      @values = []
      @count = 0
      check_columns
    end

    def id(row)
      @values[row * @columns.size]
    end

    def load_rows
      (1...@lines.size).each { |index| load_row(@lines[index], index + 1) }
      @count = @lines.size - 1
    end

    private

    def load_row(line, number)
      fields = line.empty? ? [''] : line.split(',', -1)
      raise Error, "employees:#{number}: expected #{@columns.size} columns" unless fields.size == @columns.size

      fields.each_with_index do |field, i|
        raise Error, "employees:#{number}: invalid integer in #{@columns[i]}" unless integer?(field)

        @values << field.to_i
      end
    end

    # Spinelの正規表現は1項目ごとの起動が重いので、バイトを直接比べる
    def integer?(field)
      size = field.bytesize
      first = field.start_with?('-') ? 1 : 0
      return false if size == first || size - first > 18

      i = first
      while i < size
        byte = field.getbyte(i)
        return false if byte < 48 || byte > 57

        i += 1
      end
      true
    end

    def check_columns
      raise Error, 'employees:1: first column must be id' unless @columns[0] == 'id'

      seen = { 'month' => true }
      @columns.each do |name|
        raise Error, "employees:1: invalid column name #{name}" if !name.match?(NAME) || INVALID_COLUMNS.include?(name)
        raise Error, "employees:1: duplicate name #{name}" if seen.key?(name)

        seen[name] = true
      end
    end
  end
end
