# 使い方 ruby bench.rb [人数] [組数]
# 全構成を1回ずつ実行する組を繰り返し、results/日時/ に生データと表を書く
require "digest"
require "fileutils"
require "json"
require_relative "measure"

Dir.chdir(__dir__)
WARMUP = 1
people = Integer(ARGV[0] || 200_000)
rounds = Integer(ARGV[1] || 5)

runners = {
  "CRuby" => %w[ruby ruby/main.rb],
  "CRuby+YJIT" => %w[ruby --yjit ruby/main.rb],
  "Spinel" => %w[build/payroll-spinel],
  "Spinel+RBS" => %w[build/payroll-spinel-rbs],
  "Kotlin" => ["java", "-cp", "kotlin/build/install/payroll/lib/*", "payroll.MainKt"],
  "Go" => %w[build/payroll-go],
  "Rust" => %w[build/payroll-rust],
  "Rust+FNV" => %w[build/payroll-rust-fnv]
}
configs = %w[tree vm].flat_map { |engine| runners.map { |name, command| [name, engine, command] } }
# RBSの型シグネチャとFNVはtree実装だけに使うので、vm実装では元の構成と同じになる
configs.reject! { |name, engine, _| engine == "vm" && ["Spinel+RBS", "Rust+FNV"].include?(name) }

FileUtils.mkdir_p("build")
employees = "build/employees-#{people}.csv"
generate(employees, people)
generate("build/employees-0.csv", 0)

digests = configs.to_h do |name, engine, command|
  execute(command, engine, employees)
  ["#{name} #{engine}", Digest::SHA256.file("build/output.csv").hexdigest]
end
abort "出力が一致しない #{digests}" unless digests.values.uniq.size == 1

samples = Hash.new { |hash, key| hash[key] = [] }
startup = Hash.new { |hash, key| hash[key] = [] }
load_before = `sysctl -n vm.loadavg`.strip
(WARMUP + rounds).times do |round|
  # 組ごとに開始位置をずらし、直前に動いた構成の影響を偏らせない
  configs.rotate(round).each do |name, engine, command|
    sample = execute(command, engine, employees)
    empty = execute(command, engine, "build/employees-0.csv")
    next if round < WARMUP

    samples[[name, engine]] << sample
    startup[[name, engine]] << empty["total"]
  end
  warn "#{round + 1}/#{WARMUP + rounds}"
end

directory = "results/#{Time.now.strftime("%Y%m%d-%H%M%S")}"
FileUtils.mkdir_p(directory)
environment = {
  "cpu" => `sysctl -n machdep.cpu.brand_string`.strip, "os" => "macOS #{`sw_vers -productVersion`.strip}",
  "ruby" => RUBY_DESCRIPTION, "spinel" => `build/spinel/spinel --version`.strip,
  "go" => `go version`.strip, "java" => `java -version 2>&1`.lines[1].strip, "kotlin" => File.read("kotlin/build.gradle.kts")[/version "([\d.]+)"/, 1],
  "rust" => `rustc --version`.strip,
  "people" => people, "months" => 12, "rounds" => rounds, "sha256" => digests.values.first,
  "loadavg_before" => load_before, "loadavg_after" => `sysctl -n vm.loadavg`.strip
}
raw = samples.map { |(name, engine), values| { name:, engine:, samples: values, startup_ms: startup[[name, engine]] } }
File.write("#{directory}/raw.json", JSON.pretty_generate({ environment:, raw: }))

table = +"| 実装 | 構成 | 全体 ms（最小〜最大） | 読み込み ms | 計算 ms | 書き出し ms | 起動だけ ms | 最大メモリ MB |\n|---|---|---|---|---|---|---|---|\n"
configs.each do |name, engine, _|
  values = samples[[name, engine]]
  totals = values.map { |value| value["total"] }
  phases = %w[load eval write].map { |key| format("%.0f", median(values.map { |value| value[key] })) }
  table << format("| %s | %s | %.0f（%.0f〜%.0f） | %s | %.1f | %.0f |\n", engine, name, median(totals), totals.min, totals.max,
                  phases.join(" | "), median(startup[[name, engine]]), median(values.map { |value| value["rss_mb"] }))
end
File.write("#{directory}/summary.md", table)
puts directory, table
