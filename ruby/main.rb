# frozen_string_literal: true

require_relative 'payroll'

begin
  timing = Payroll.run(ARGV) { |chunk| $stdout.write(chunk) }
  $stdout.flush
  $stderr.write("#{timing}\n")
rescue Payroll::Error => e
  $stderr.write("error: #{e.message}\n")
  exit 1
rescue SystemCallError => e
  $stderr.write("error: cannot write output: #{e.message}\n")
  exit 1
end
