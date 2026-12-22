require_relative "rules"
require_relative "employees"
require_relative "tree"
require_relative "vm"

module Payroll
  USAGE = "usage: payroll tree|vm MONTHS RULES EMPLOYEES"
  ROWS_PER_CHUNK = 1000

  def self.run(argv, &block)
    raise Error, USAGE unless argv.size == 4 && argv[0].match?(/\A(tree|vm)\z/) && argv[1].match?(/\A([1-9]|1[0-2])\z/)

    months = argv[1].to_i
    started = now
    rules_text = read(argv[2])
    employees = Employees.new(read(argv[3]))
    program = RuleParser.new(employees.columns).parse(rules_text)
    employees.load_rows
    loaded = now
    if argv[0] == "tree"
      name = "tree"
      results = Tree.new(program).calculate(employees, months)
    else
      name = "vm"
      results = VM.new(program).calculate(employees, months)
    end
    evaluated = now
    write(program.outputs, employees, months, results, &block)
    format("engine=%s load_ms=%.1f eval_ms=%.1f write_ms=%.1f", name, loaded - started, evaluated - loaded, now - evaluated)
  end

  def self.now
    Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000.0
  end

  def self.read(path)
    File.binread(path)
  rescue SystemCallError
    raise Error, "cannot read #{path}"
  end

  def self.write(outputs, employees, months, results)
    width = outputs.size
    buffer = +"id,month,"
    buffer << outputs.join(",") << "\n"
    position = 0
    employees.count.times do |row|
      id = employees.id(row).to_s
      month = 1
      while month <= months
        buffer << id << "," << month.to_s
        width.times { |i| buffer << "," << results[position + i].to_s }
        buffer << "\n"
        position += width
        month += 1
      end
      if row % ROWS_PER_CHUNK == ROWS_PER_CHUNK - 1
        yield buffer
        buffer = +""
      end
    end
    yield buffer
  end
end
