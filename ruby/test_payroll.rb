require "minitest/autorun"
require "tmpdir"
require_relative "payroll"

class PayrollTest < Minitest::Test
  CASES = Dir[File.join(__dir__, "../testdata/cases/*.txt")].sort

  def run_payroll(argv)
    out = +""
    Payroll.run(argv) { |chunk| out << chunk }
    out
  rescue Payroll::Error => e
    "error: #{e.message}\n"
  end

  def test_shared_cases_exist
    refute_empty CASES
  end

  CASES.each do |path|
    name = File.basename(path, ".txt")
    # CRubyの整数は桁あふれしない
    next if name.start_with?("overflow_")

    %w[tree vm].each do |engine|
      define_method("test_#{name}_#{engine}") do
        rules, employees, expected = File.binread(path).force_encoding("UTF-8").split("\n---\n", -1)
        Dir.mktmpdir do |dir|
          File.binwrite("#{dir}/r", rules)
          File.binwrite("#{dir}/e", employees)
          assert_equal expected, run_payroll([engine, "2", "#{dir}/r", "#{dir}/e"])
        end
      end
    end
  end

  def test_rejects_bad_arguments
    usage = "error: usage: payroll tree|vm MONTHS RULES EMPLOYEES\n"
    [[], %w[tree 1 r], %w[tree 1 r e x], %w[jit 1 r e], %w[tree 0 r e], %w[tree 13 r e], %w[vm 1x r e], %w[vm 012 r e]].each do |argv|
      assert_equal usage, run_payroll(argv)
    end
  end

  def test_reports_unreadable_files
    Dir.mktmpdir do |dir|
      File.write("#{dir}/r", "output id\n")
      assert_equal "error: cannot read #{dir}/none\n", run_payroll(["tree", "1", "#{dir}/none", "#{dir}/none2"])
      assert_equal "error: cannot read #{dir}/none\n", run_payroll(["tree", "1", "#{dir}/r", "#{dir}/none"])
    end
  end

  def test_accepts_one_and_twelve_months_and_splits_large_output
    Dir.mktmpdir do |dir|
      File.write("#{dir}/r", "output id\n")
      File.write("#{dir}/e", "id\n" + (1..3000).map { |i| "#{i}\n" }.join)
      assert_equal 3001, run_payroll(["vm", "1", "#{dir}/r", "#{dir}/e"]).lines.size
      expected = "id,month,id\n" + (1..3000).flat_map { |i| (1..12).map { |m| "#{i},#{m},#{i}\n" } }.join
      assert_equal expected, run_payroll(["tree", "12", "#{dir}/r", "#{dir}/e"])
    end
  end

  def test_yields_output_every_thousand_employees
    Dir.mktmpdir do |dir|
      File.write("#{dir}/r", "output id\n")
      File.write("#{dir}/e", "id\n" + (1..2500).map { |i| "#{i}\n" }.join)
      sizes = []
      Payroll.run(["vm", "1", "#{dir}/r", "#{dir}/e"]) { |chunk| sizes << chunk.lines.size }
      assert_equal [1001, 1000, 500], sizes
    end
  end

  def test_now_is_in_milliseconds
    assert_in_delta Process.clock_gettime(Process::CLOCK_MONOTONIC, :float_millisecond), Payroll.now, 100
  end

  def test_returns_timings
    Dir.mktmpdir do |dir|
      File.write("#{dir}/r", "output id\n")
      File.write("#{dir}/e", "id\n1\n")
      %w[tree vm].each do |engine|
        timing = Payroll.run([engine, "1", "#{dir}/r", "#{dir}/e"]) { |_| nil }
        assert_match(/\Aengine=#{engine} load_ms=\d+\.\d eval_ms=\d+\.\d write_ms=\d+\.\d\z/, timing)
        assert_operator timing.scan(/_ms=([\d.]+)/).sum { |ms,| ms.to_f }, :<, 10_000
      end
    end
  end
end
