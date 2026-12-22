module Payroll
  class Employees
    INVALID_COLUMNS = %w[if min max lookup table output]

    attr_reader :columns, :values, :count

    def initialize(text)
      @lines = Payroll.split_lines(text)
      @columns = @lines.empty? ? [""] : @lines[0].split(",", -1)
      @values = []
      @count = 0
      check_columns
    end

    def id(row)
      @values[row * @columns.size]
    end

    def load_rows
      width = @columns.size
      number = 1
      while number < @lines.size
        line = @lines[number]
        fields = line.empty? ? [""] : line.split(",", -1)
        number += 1
        raise Error, "employees:#{number}: expected #{width} columns" unless fields.size == width

        fields.each_with_index do |field, i|
          raise Error, "employees:#{number}: invalid integer in #{@columns[i]}" unless integer?(field)

          @values << field.to_i
        end
        @count += 1
      end
    end

    private

    # Spinelの正規表現は1項目ごとの起動が重いので、バイトを直接比べる
    def integer?(field)
      size = field.bytesize
      first = field.start_with?("-") ? 1 : 0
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
      raise Error, "employees:1: first column must be id" unless @columns[0] == "id"

      seen = { "month" => true }
      @columns.each do |name|
        raise Error, "employees:1: invalid column name #{name}" if !name.match?(NAME) || INVALID_COLUMNS.include?(name)
        raise Error, "employees:1: duplicate name #{name}" if seen.key?(name)

        seen[name] = true
      end
    end
  end
end
