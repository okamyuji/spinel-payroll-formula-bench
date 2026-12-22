require_relative "payroll"

begin
  timing = Payroll.run(ARGV) { |chunk| $stdout.write(chunk) }
  $stderr.puts timing
rescue Payroll::Error => e
  $stderr.puts "error: #{e.message}"
  exit 1
end
