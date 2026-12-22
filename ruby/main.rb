require_relative "payroll"

begin
  timing = Payroll.run(ARGV) { |chunk| $stdout.write(chunk) }
  $stdout.flush
  $stderr.puts timing
rescue Payroll::Error => e
  $stderr.puts "error: #{e.message}"
  exit 1
rescue SystemCallError => e
  $stderr.puts "error: cannot write output: #{e.message}"
  exit 1
end
