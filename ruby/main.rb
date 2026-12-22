# frozen_string_literal: true

require_relative 'payroll'

begin
  timing = Payroll.run(ARGV) { |chunk| $stdout.write(chunk) }
  $stdout.flush
  warn timing
rescue Payroll::Error => e
  warn "error: #{e.message}"
  exit 1
rescue SystemCallError => e
  warn "error: cannot write output: #{e.message}"
  exit 1
end
