#!/bin/sh
# 共通テストケースを全構成で確かめる
set -eu
cd "$(dirname "$0")"
ruby check_cases.rb --bigint ruby ruby/main.rb
ruby check_cases.rb --bigint ruby --yjit ruby/main.rb
for name in spinel spinel-rbs go rust rust-fnv; do
  ruby check_cases.rb "build/payroll-$name"
done
ruby check_cases.rb java -cp 'kotlin/build/install/payroll/lib/*' payroll.MainKt
