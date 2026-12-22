# frozen_string_literal: true

# 給与計算の入口と、各ファイルが共有する定義
module Payroll
  # 利用者に見せるエラー
  class Error < StandardError; end

  NAME = /\A[a-z_][a-z0-9_]*\z/
  FUNCTIONS = %w[if min max lookup].freeze
  USAGE = 'usage: payroll tree|vm MONTHS RULES EMPLOYEES'

  def self.run(argv, &)
    raise Error, USAGE unless argv.size == 4 && argv[0].match?(/\A(tree|vm)\z/) && argv[1].match?(/\A([1-9]|1[0-2])\z/)

    process(argv[0], argv[1].to_i, argv[2], argv[3], &)
  end

  def self.process(engine, months, rules_path, employees_path, &)
    times = [now]
    rules_text = read(rules_path)
    employees = Employees.new(read(employees_path))
    program = parse(rules_text, employees)
    times << now
    results = calculate(engine, program, employees, months)
    times << now
    Writer.new(program.outputs, employees, months, results).write(&)
    report(engine, times, now)
  end

  def self.parse(rules_text, employees)
    program = RuleParser.new(employees.columns).parse(rules_text)
    employees.load_rows
    program
  end

  def self.calculate(engine, program, employees, months)
    if engine == 'tree'
      Tree.new(program).calculate(employees, months)
    else
      VM.new(program).calculate(employees, months)
    end
  end

  def self.report(engine, times, finished)
    load = (times[1] - times[0]).round(1)
    eval = (times[2] - times[1]).round(1)
    write = (finished - times[2]).round(1)
    "engine=#{engine} load_ms=#{load} eval_ms=#{eval} write_ms=#{write}"
  end

  def self.now
    Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000.0
  end

  def self.read(path)
    File.binread(path)
  rescue SystemCallError
    raise Error, "cannot read #{path}"
  end

  # 改行のあとに残るCRは1つだけ除く
  def self.split_lines(text)
    text.each_line.map { |line| line.delete_suffix("\n").delete_suffix("\r") }
  end
end

require_relative 'rules'
require_relative 'employees'
require_relative 'tree'
require_relative 'vm'
require_relative 'writer'
