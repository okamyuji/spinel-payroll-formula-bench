# 使い方 ruby check_cases.rb [--bigint] COMMAND...
# 共通テストケースの出力、エラー、終了コードをコマンドごとに確かめる
require "open3"
require "tmpdir"

bigint = ARGV.delete("--bigint")
failures = 0
checked = 0
Dir.mktmpdir do |dir|
  Dir[File.join(__dir__, "testdata/cases/*.txt")].sort.each do |path|
    name = File.basename(path, ".txt")
    next if bigint && name.start_with?("overflow_")

    rules, employees, expected = File.binread(path).split("\n---\n", -1)
    File.binwrite("#{dir}/r", rules)
    File.binwrite("#{dir}/e", employees)
    %w[tree vm].each do |engine|
      out, err, status = Open3.capture3(*ARGV, engine, "2", "#{dir}/r", "#{dir}/e", binmode: true)
      failed = expected.start_with?("error:")
      ok = failed ? [out, err, status.exitstatus] == ["", expected, 1] : [out, status.exitstatus] == [expected, 0]
      checked += 1
      next if ok

      failures += 1
      warn "NG #{name} #{engine} exit=#{status.exitstatus.inspect} out=#{out[0, 120].inspect} err=#{err[0, 160].inspect}"
    end
  end
end
puts "#{ARGV.join(" ")}: #{checked}件中#{failures}件が不一致"
exit(checked > 0 && failures == 0 ? 0 : 1)
