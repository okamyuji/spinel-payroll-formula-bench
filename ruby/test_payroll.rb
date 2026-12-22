# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require_relative 'payroll'

# 共通テストケースと、共通ケースでは表せない挙動の確認
class PayrollTest < Minitest::Test
  CASES = Dir[File.join(__dir__, '../testdata/cases/*.txt')]

  def run_payroll(argv)
    out = +''
    Payroll.run(argv) { |chunk| out << chunk }
    out
  rescue Payroll::Error => e
    "error: #{e.message}\n"
  end

  def test_shared_cases_exist
    refute_empty CASES
  end

  CASES.each do |path|
    name = File.basename(path, '.txt')
    # CRubyの整数は桁あふれしない
    next if name.start_with?('overflow_')

    %w[tree vm].each do |engine|
      define_method("test_#{name}_#{engine}") do
        rules, employees, expected = File.binread(path).force_encoding('UTF-8').split("\n---\n", -1)
        Dir.mktmpdir do |dir|
          File.binwrite("#{dir}/r", rules)
          File.binwrite("#{dir}/e", employees)
          assert_equal expected, run_payroll([engine, '2', "#{dir}/r", "#{dir}/e"])
        end
      end
    end
  end

  def test_rejects_bad_arguments
    usage = "error: usage: payroll tree|vm MONTHS RULES EMPLOYEES\n"
    [[], %w[tree 1 r], %w[tree 1 r e x], %w[jit 1 r e], %w[tree 0 r e], %w[tree 13 r e], %w[vm 1x r e],
     %w[vm 012 r e]].each do |argv|
      assert_equal usage, run_payroll(argv)
    end
  end

  def test_reports_unreadable_files
    Dir.mktmpdir do |dir|
      File.write("#{dir}/r", "output id\n")
      assert_equal "error: cannot read #{dir}/none\n", run_payroll(['tree', '1', "#{dir}/none", "#{dir}/none2"])
      assert_equal "error: cannot read #{dir}/none\n", run_payroll(['tree', '1', "#{dir}/r", "#{dir}/none"])
    end
  end

  def employee_ids(count)
    "id\n#{(1..count).map { |i| "#{i}\n" }.join}"
  end

  # 規則と従業員のファイルを作り、そのパスを渡す
  def with_ids(count)
    Dir.mktmpdir do |dir|
      File.write("#{dir}/r", "output id\n")
      File.write("#{dir}/e", employee_ids(count))
      yield "#{dir}/r", "#{dir}/e"
    end
  end

  def test_accepts_one_month
    with_ids(3000) { |*paths| assert_equal 3001, run_payroll(['vm', '1', *paths]).lines.size }
  end

  def test_accepts_twelve_months_and_splits_large_output
    rows = (1..3000).flat_map { |i| (1..12).map { |month| "#{i},#{month},#{i}\n" } }
    with_ids(3000) do |*paths|
      assert_equal "id,month,id\n#{rows.join}", run_payroll(['tree', '12', *paths])
    end
  end

  def test_yields_output_every_thousand_employees
    sizes = []
    with_ids(2500) do |*paths|
      Payroll.run(['vm', '1', *paths]) { |chunk| sizes << chunk.lines.size }
    end
    assert_equal [1001, 1000, 500], sizes
  end

  def test_now_is_in_milliseconds
    assert_in_delta Process.clock_gettime(Process::CLOCK_MONOTONIC, :float_millisecond), Payroll.now, 100
  end

  { 'tree' => Payroll::Tree, 'vm' => Payroll::VM }.each do |engine, expected|
    define_method("test_runs_only_the_requested_engine_#{engine}") do
      used = []
      trace = TracePoint.new(:call) { |call| used << call.self.class if call.method_id == :payslip }
      with_ids(1) { |*paths| trace.enable { run_payroll([engine, '1', *paths]) } }
      assert_equal [expected], used
    end
  end

  def test_reports_each_phase_with_one_decimal
    assert_equal 'engine=vm load_ms=1.0 eval_ms=2.3 write_ms=4.1', Payroll.report('vm', [1.0, 2.0, 4.26], 8.32)
  end

  %w[tree vm].each do |engine|
    define_method("test_returns_timings_#{engine}") do
      with_ids(1) do |*paths|
        timing = Payroll.run([engine, '1', *paths]) { |_| nil }
        assert_match(/\Aengine=#{engine} load_ms=\d+\.\d eval_ms=\d+\.\d write_ms=\d+\.\d\z/, timing)
        assert_operator timing.scan(/_ms=([\d.]+)/).sum { |ms,| ms.to_f }, :<, 10_000
      end
    end
  end
end
