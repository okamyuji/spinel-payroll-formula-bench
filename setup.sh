#!/bin/sh
# Spinelを固定したコミットで取得し、全構成をbuild/に作る
set -eu
cd "$(dirname "$0")"
SPINEL_COMMIT=b1a14bc31ebbcfa9333c316cda2936e2d3774757
mkdir -p build
if [ ! -d build/spinel/.git ]; then
  git clone https://github.com/matz/spinel build/spinel
fi
if [ "$(git -C build/spinel rev-parse HEAD)" != "$SPINEL_COMMIT" ] || [ ! -x build/spinel/spinel ]; then
  git -C build/spinel checkout -q "$SPINEL_COMMIT"
  make -C build/spinel deps
  make -C build/spinel -j "$(getconf _NPROCESSORS_ONLN)"
fi
build/spinel/spinel ruby/main.rb -o build/payroll-spinel
build/spinel/spinel ruby/main.rb --rbs ruby/sig -o build/payroll-spinel-rbs
gradle -p kotlin --console=plain installDist
(cd go && go build -o ../build/payroll-go .)
cargo build --release
cp target/release/payroll build/payroll-rust
cargo build --release --features fnv
cp target/release/payroll build/payroll-rust-fnv
