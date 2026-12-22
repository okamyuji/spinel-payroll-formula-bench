# frozen_string_literal: true

module Payroll
  # 計算結果をCSVにして、一定の人数ごとに呼び出し元へ渡す
  class Writer
    ROWS_PER_CHUNK = 1000

    def initialize(outputs, employees, months, results)
      @outputs = outputs
      @employees = employees
      @months = months
      @results = results
    end

    def write
      buffer = +'id,month,'
      buffer << @outputs.join(',') << "\n"
      @employees.count.times do |row|
        append(buffer, row)
        next unless row % ROWS_PER_CHUNK == ROWS_PER_CHUNK - 1

        yield buffer
        buffer = +''
      end
      yield buffer
    end

    private

    def append(buffer, row)
      prefix = "#{@employees.id(row)},"
      width = @outputs.size
      position = row * @months * width
      (1..@months).each do |month|
        buffer << prefix << month.to_s
        width.times { |i| buffer << ',' << @results[position + i].to_s }
        buffer << "\n"
        position += width
      end
    end
  end
end
