# frozen_string_literal: true

# 使い方 ruby tune_spinel.rb [人数] [組数]
# Spinelのビルドオプションと環境変数ごとの速さを比べる
require 'digest'
require 'fileutils'
require_relative 'measure'

Dir.chdir(__dir__)
people = Integer(ARGV[0] || 200_000)
rounds = Integer(ARGV[1] || 3)
headroom = ->(kilobytes) { { 'SPINEL_GC_HEADROOM_KB' => kilobytes.to_s } }
rbs = %w[--rbs ruby/sig]

variants = {
  '既定' => [[], {}],
  '-O 3' => [%w[-O 3], {}],
  '--cc "cc -mcpu=native"' => [['--cc=cc -mcpu=native'], {}],
  '--int-overflow=wrap' => [%w[--int-overflow=wrap], {}],
  'SPINEL_GC_THRESHOLD_KB=16384' => [[], { 'SPINEL_GC_THRESHOLD_KB' => '16384' }],
  'SPINEL_GC_HEADROOM_KB=4096' => [[], headroom.call(4096)],
  '--rbs' => [rbs, {}],
  '--rbs と SPINEL_GC_HEADROOM_KB=1024' => [rbs, headroom.call(1024)],
  '--rbs と SPINEL_GC_HEADROOM_KB=4096' => [rbs, headroom.call(4096)],
  '--rbs と SPINEL_GC_HEADROOM_KB=16384' => [rbs, headroom.call(16_384)]
}

FileUtils.mkdir_p('build/tune')
employees = "build/employees-#{people}.csv"
generate(employees, people)
binaries = variants.values.map(&:first).uniq.each_with_index.to_h do |flags, i|
  binary = "build/tune/payroll-#{i}"
  system('build/spinel/spinel', 'ruby/main.rb', *flags, '-o', binary, out: File::NULL) or abort "ビルドに失敗 #{flags}"
  [flags, [binary]]
end

jobs = variants.keys.product(%w[tree vm])
samples = Hash.new { |hash, key| hash[key] = [] }
digests = []
(rounds + 1).times do |round|
  jobs.rotate(round).each do |name, engine|
    flags, env = variants[name]
    sample = run_once(binaries[flags], engine, employees, env)
    round.zero? ? digests << Digest::SHA256.file('build/output.csv').hexdigest : samples[[name, engine]] << sample
  end
  warn "#{round + 1}/#{rounds + 1}"
end
abort '出力が一致しない' unless digests.uniq.size == 1

columns = %w[tree vm].map { |engine| "#{engine} 計算 ms（最小〜最大） | #{engine} 全体 ms | #{engine} メモリ MB" }
table = "| 設定 | #{columns.join(' | ')} |\n|---|---|---|---|---|---|---|\n"
variants.each_key do |name|
  cells = %w[tree vm].flat_map do |engine|
    values = samples[[name, engine]]
    [spread(values.map { |value| value['eval'] }), rounded_median(values, 'total'), rounded_median(values, 'rss_mb')]
  end
  table << "| #{name} | #{cells.join(' | ')} |\n"
end
directory = "results/#{Time.now.strftime('%Y%m%d-%H%M%S')}-spinel-tuning"
FileUtils.mkdir_p(directory)
File.write("#{directory}/summary.md", "#{people}人、12か月、#{rounds}組の中央値\n\n#{table}")
puts directory, table
