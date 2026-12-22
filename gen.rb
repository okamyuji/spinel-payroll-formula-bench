# frozen_string_literal: true

# 使い方 ruby gen.rb 人数 > employees.csv
random = Random.new(20_261_222)
puts 'id,base,hours,overtime_hours,night_hours,absent_hours,commuting,dependents'
Integer(ARGV.fetch(0)).times do |i|
  pay = [random.rand(180..700) * 1000, random.rand(150..170), random.rand(46), random.rand(21)]
  absent = random.rand(10).zero? ? random.rand(1..16) : 0
  puts [i + 1, *pay, absent, random.rand(400) * 500, random.rand(6)].join(',')
end
