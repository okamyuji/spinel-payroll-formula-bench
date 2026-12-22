# spinel-payroll-formula-bench

給与規程の計算式を読み、従業員ごとの給与明細を計算するコマンドを、Ruby、Rust、Go、Kotlinで同じ仕様に作って速さを比べるベンチマークです。RubyのソースはCRubyでもそのまま動き、[Spinel](https://github.com/matz/spinel)でネイティブの実行ファイルにもコンパイルできます。

[SmartHRの記事](https://tech.smarthr.jp/entry/2026/12/21/155836)では、Rubyで書いたWasmランタイムをSpinelでビルドし、内部の設計を変えて大きく高速化していました。このリポジトリでは業務処理を題材に、コンパイラの効果と設計の効果を分けて測ります。

## 結果

Apple M5 Pro（macOS 27.3）で従業員20万人の12か月分を計算し、5回の中央値を取りました。

`vm`実装の全体の時間はSpinelが1099msで、YJITの5069msより4.6倍速い結果でした。Rustの493msと比べると2.2倍、Goの527msと比べると2.1倍の時間がかかっています。

| 実装 | 構成 | 全体 ms（最小〜最大） | 読み込み ms | 計算 ms | 書き出し ms | 起動だけ ms | 最大メモリ MB |
|---|---|---|---|---|---|---|---|
| tree | CRuby | 16945（16825〜17204） | 442 | 15286 | 1179 | 29.9 | 166 |
| tree | CRuby+YJIT | 8469（8395〜8578） | 202 | 7451 | 773 | 33.0 | 166 |
| tree | Spinel | 4842（4776〜4966） | 50 | 4468 | 315 | 5.6 | 1153 |
| tree | Spinel+RBS | 3248（3240〜3425） | 51 | 2897 | 287 | 5.3 | 719 |
| tree | Kotlin | 1768（1688〜1848） | 90 | 1342 | 283 | 76.1 | 820 |
| tree | Go | 2496（2489〜2543） | 42 | 2342 | 104 | 5.7 | 372 |
| tree | Rust | 3007（2975〜3031） | 17 | 2790 | 196 | 5.5 | 114 |
| tree | Rust+FNV | 1899（1892〜1939） | 17 | 1680 | 196 | 5.4 | 114 |
| vm | CRuby | 17309（17211〜17372） | 444 | 15644 | 1191 | 30.0 | 155 |
| vm | CRuby+YJIT | 5069（4925〜5175） | 203 | 4040 | 798 | 34.0 | 156 |
| vm | Spinel | 1099（1095〜1112） | 49 | 677 | 364 | 5.3 | 495 |
| vm | Kotlin | 836（826〜871） | 92 | 389 | 302 | 83.6 | 562 |
| vm | Go | 527（521〜533） | 43 | 373 | 105 | 5.8 | 283 |
| vm | Rust | 493（488〜498） | 17 | 275 | 196 | 5.4 | 114 |

- `tree` 計算式を構文木のまま再帰でたどり、変数を名前でHashから引く素直な実装です。
- `vm` 変数を番号に置き換え、計算式を平坦な整数配列の命令列に変えて実行する実装です。
- `Spinel+RBS` 同じRubyのソースに[型シグネチャ](ruby/sig/payroll.rbs)を渡してビルドした構成です。
- `Rust+FNV` `HashMap`のHash関数だけをFNV-1aに替えた構成です。

### 結果の読み方

`tree`実装だけを見て、SpinelがRustに並んだとは言えません。`Spinel+RBS`の3248msは標準のRustの3007msに近い値ですが、Rustの`HashMap`は衝突攻撃に強い代わりに遅いHash関数を使います。Hash関数を替えたRustは1899msまで縮み、差は1.7倍に開きました。

`vm`実装の書き方はSpinelとYJITで有利になる一方、JITを使わないCRubyでは`tree`実装と変わりません。

Kotlinの時間にはJVMの起動とJITコンパイルが含まれています。起動だけで約80msかかるため、処理が短いほど不利です。

メモリはSpinelが多く使います。`vm`実装の最大メモリはRustの114MBに対して495MBでした。

## Spinelを速くするには

このアプリで大きな差が出たのは型の渡し方とRubyコードの書き方です。最適化フラグやGCの設定を変えても時間はほとんど変わりませんでした。

### 効果があった変更

| どこを | どうするか | 効果 |
|---|---|---|
| [ruby/vm.rb](ruby/vm.rb) | 構文木とHashをやめ、変数を番号で引いて整数配列の命令列を実行する | 計算が4468msから677ms（6.6倍） |
| 整数かどうかの検証（[ruby/employees.rb](ruby/employees.rb)の`integer?`） | 正規表現をやめ、`getbyte`で1バイトずつ比べる | 読み込みが184msから50ms（3.7倍） |
| [ruby/tree.rb](ruby/tree.rb)の`payslip` | 明細ごとに`{}`を作らず、1つのHashを使い回す | 計算が1475msから835ms（1.8倍） |
| ビルドコマンド | `--rbs ruby/sig`で型を渡す | `tree`実装の計算が2227msから1475ms（1.5倍） |

1行目と2行目は従業員20万人、3行目と4行目は10万人での値です。3行目はどちらも`--rbs`を付けてビルドした値です。1行目と2行目はこのリポジトリのコードに入っています。Hashの使い回しは`tree`実装を素直な書き方のまま残すため入れていません。

この検証を`getbyte`に替えるとYJITの読み込みも255msから202msに縮みます。ただし、JITを使わないCRubyでは275msから442msに延びます。

### 直す場所の見つけ方

1. 型が決まらない場所を探します。`--warn-widen`を付けてビルドすると、値がboxed（型の情報ごと包んだ形）になる引数と戻り値が表示されます。

   ```sh
   build/spinel/spinel ruby/main.rb -o build/app --warn-widen
   ```

2. 警告が出た場所の型を決めます。`--rbs`で型を渡すか、型が混ざる書き方を直してください。`tree`実装では空の`{}`と`[]`から始まる変数と、そこから値を受け取るメソッドに警告が出ました。`vm`実装でも命令番号を`{ add: 2 }.fetch(op)`のようにHashから引くと、命令列全体の型が決まらなくなりました。`case`で整数リテラルを返す書き方に替えると警告はなくなります。

3. 時間のかかる場所を測ります。`--profile`を付けると、`perf`やmacOSの`sample`で関数名を読める実行ファイルになります。

   ```sh
   build/spinel/spinel ruby/main.rb --rbs ruby/sig --profile -o build/app
   ```

Spinelは渡されたRBSの型をそのまま信用します。コンパイル時に見つからない矛盾があると、実行時に違う型の値を別の型として読むおそれがあります。型を渡したあとは`check_cases.rb`のようなテストで出力を確かめてください。

### 効果がなかった設定

| 設定 | 結果 |
|---|---|
| `-O 3` | 変化は1%以内 |
| `--cc "cc -mcpu=native"` | 変化は1%以内 |
| 環境変数`SPINEL_GC_THRESHOLD_KB`（4MB、16MB、64MB） | 計算の変化は1%以内 |
| `--int-overflow=wrap` | `vm`実装の計算だけが4%短縮。桁あふれが検出されず、誤った金額がそのまま出力される |
| `--gc=none` | `vm`実装の計算は1割短縮。書き出しが遅くなって全体は縮まらず、メモリは257MBから1114MBに増える |
| `Array#[]`を`fetch`に替える | Spinelの計算が3%延び、YJITでは約1.9倍に延びる |

GCの設定の効果はアプリによって変わります。短命なオブジェクトを大量に作るWebアプリなどでは`SPINEL_GC_THRESHOLD_KB`を大きくして測ってください。

金額を扱うアプリでは`--int-overflow`を既定の`raise`のまま使うことを勧めます。

設定ごとの数値は[results/20261222-154116-spinel-tuning/summary.md](results/20261222-154116-spinel-tuning/summary.md)にあります。

## 計算式の仕様

```text
$ build/payroll-spinel vm 12 testdata/rules.txt employees.csv > payslips.csv

table pension_table 0:88000 93000:98000 107000:110000
hourly = base / hours
overtime = hourly * overtime_hours * 125 / 100
gross = base + overtime
pension = lookup(pension_table, gross) * 915 / 10000
tax = if(gross > 88000, (gross - 88000) * 5 / 100, 0)
net = gross - pension - tax
output gross net
```

- 引数 実装の種類（`tree`か`vm`）、月数（1から12）、計算式、従業員のCSVの順に渡します。
- 値 符号付き64ビット整数だけを扱います。除算は負の無限大方向へ丸めます。
- 演算 `+`、`-`、`*`、`/`、`>`と括弧が使えます。
- 関数 `if`、`min`、`max`、等級表を引く`lookup`があります。
- 変数 CSVの列名、`month`、それより前の行で定義した名前を参照できます。
- 誤り 構文の誤り、0での除算、桁あふれは、場所を標準エラーに出して終了コード1で終わります。CRubyの整数は桁あふれしないので、桁あふれの検出だけは対象外です。

[testdata/rules.txt](testdata/rules.txt)の料率、等級、税額は計測用の架空の値です。実際の給与計算には使えません。

## 使い方

Ruby 4.0、Go 1.27、Rust、JDK 21、Gradle、Cコンパイラが必要です。計測スクリプトはmacOSの`/usr/bin/time -l`を使います。

```sh
./setup.sh                      # Spinelを固定したコミットで取得し、全構成をビルドする
./parity.sh                     # 共通のテストケースで全構成の出力を確かめる
ruby bench.rb 200000 5          # 人数と回数を指定して全構成を測る
ruby tune_spinel.rb 100000 5    # Spinelの設定ごとの速さを測る
```

`bench.rb`は計測の前に全構成の出力がバイト単位で一致することを確かめます。一致しなければ計測を始めません。そのあと全構成を1回ずつ動かす組を繰り返し、組ごとに順番をずらします。最初の1組は結果に含めません。

言語ごとのテストは次のコマンドで動きます。

```sh
ruby ruby/test_payroll.rb
(cd go && go test ./...)
cargo test && cargo test --features fnv
gradle -p kotlin test
```

## ディレクトリ

| パス | 内容 |
|---|---|
| `ruby/`、`rust/`、`go/`、`kotlin/` | 各言語の実装とテスト |
| `testdata/cases/` | 全言語が共有するテストケース |
| `testdata/rules.txt` | 計測に使う計算式 |
| `gen.rb` | 従業員データの生成 |
| `results/` | 計測結果 |

## ライセンス

MIT
