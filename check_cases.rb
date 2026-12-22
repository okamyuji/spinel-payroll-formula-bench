# frozen_string_literal: true

# 使い方 ruby check_cases.rb [--bigint] COMMAND...
# 共通テストケースの出力、エラー、終了コードをコマンドごとに確かめる
require 'open3'
require 'tmpdir'

bigint = ARGV.delete('--bigint')
failures = 0
checked = 0
Dir.mktmpdir do |dir|
  Dir[File.join(__dir__, 'testdata/cases/*.txt')].each do |path|
    name = File.basename(path, '.txt')
    next if bigint && name.start_with?('overflow_')

    rules, employees, expected = File.binread(path).split("\n---\n", -1)
    File.binwrite("#{dir}/r", rules)
    File.binwrite("#{dir}/e", employees)
    %w[tree vm].each do |engine|
      out, err, status = Open3.capture3(*ARGV, engine, '2', "#{dir}/r", "#{dir}/e", binmode: true)
      failed = expected.start_with?('error:')
      ok = failed ? [out, err, status.exitstatus] == ['', expected, 1] : [out, status.exitstatus] == [expected, 0]
      checked += 1
      next if ok

      failures += 1
      warn "NG #{name} #{engine} exit=#{status.exitstatus.inspect} " \
           "out=#{out[0, 120].inspect} err=#{err[0, 160].inspect}"
    end
  end
end
# 書き込めるファイルの大きさを0にして、ディスクが満杯のときの代わりにする
Dir.mktmpdir do |dir|
  File.write("#{dir}/r", "output id\n")
  File.write("#{dir}/e", "id\n1\n")
  script = 'trap "" XFSZ; output=$1; shift; ulimit -f 0; exec "$@" > "$output"'
  _, err, status = Open3.capture3('sh', '-c', script, 'sh', "#{dir}/out", *ARGV, 'vm', '1', "#{dir}/r", "#{dir}/e")
  checked += 1
  unless status.exitstatus == 1 && err.start_with?('error: cannot write output: ')
    failures += 1
    warn "NG 書き込みの失敗 exit=#{status.exitstatus.inspect} err=#{err[0, 200].inspect}"
  end
end
puts "#{ARGV.join(' ')}: #{checked}件中#{failures}件が不一致"
exit(checked.positive? && failures.zero? ? 0 : 1)
