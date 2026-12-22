# bench.rbとtune_spinel.rbが使う計測の共通部分
def execute(command, engine, employees, env = {})
  output = "build/output.csv"
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  succeeded = system(env, "/usr/bin/time", "-l", *command, engine, "12", "testdata/rules.txt", employees, out: output, err: "build/stderr.txt")
  total = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000
  err = File.read("build/stderr.txt")
  abort "失敗 #{command.join(" ")} #{engine}\n#{err}" unless succeeded
  timing = err.lines.first.scan(/(\w+)_ms=([\d.]+)/).to_h { |key, value| [key, value.to_f] }
  abort "別のエンジンが動いた #{err}" unless err.start_with?("engine=#{engine} ")
  timing.merge("total" => total, "rss_mb" => err[/(\d+)\s+maximum resident set size/, 1].to_i / 1048576.0)
end

def median(values)
  sorted = values.sort
  middle = sorted.size / 2
  sorted.size.odd? ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2.0
end

def generate(path, people)
  system("ruby", "gen.rb", people.to_s, out: path) or abort "データを作れない"
end
