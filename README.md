# spinel-payroll-formula-bench

給与規程の計算式を読み、従業員ごとの給与明細を計算するコマンドを、Ruby、Rust、Go、Kotlinで同じ仕様に作って速さを比べるベンチマークです。RubyのソースはCRubyでもそのまま動き、[Spinel](https://github.com/matz/spinel)でネイティブの実行ファイルにもコンパイルできます。

[SmartHRの記事](https://tech.smarthr.jp/entry/2026/12/21/155836)では、Rubyで書いたWasmランタイムをSpinelでビルドし、内部の設計を変えて大きく高速化していました。このリポジトリでは業務処理を題材に、コンパイラの効果と設計の効果を分けて測ります。

## 結果

Spinelでビルドすると`vm`実装は17267msから1118msになり、CRubyの15倍速く動きました。YJITと比べても4.6倍です。コンパイル言語との比較ではGoの2.1倍、Rustの3.0倍の時間で終わります。一方で最大メモリは496MBでCRubyの156MBの3.2倍に増えました。[設定を1つ加える](#メモリが増える理由と減らし方)と、速さをほぼ保ったまま211MBまで減らせます。

Apple M5 Pro（macOS 27.3）で従業員20万人の12か月分を計算し、5回の中央値を取った値です。

| 実装 | 構成 | 全体 ms（最小〜最大） | 読み込み ms | 計算 ms | 書き出し ms | 起動だけ ms | 最大メモリ MB |
|---|---|---|---|---|---|---|---|
| tree | CRuby | 17036（16903〜17472） | 490 | 15329 | 1193 | 30.6 | 168 |
| tree | CRuby+YJIT | 8512（8439〜8614） | 245 | 7440 | 801 | 33.6 | 170 |
| tree | Spinel | 4973（4940〜5006） | 67 | 4592 | 303 | 5.5 | 947 |
| tree | Spinel+RBS | 3518（3478〜3584） | 67 | 3144 | 288 | 5.8 | 756 |
| tree | Kotlin | 1616（1524〜1633） | 92 | 1344 | 132 | 64.0 | 818 |
| tree | Go | 2510（2489〜2526） | 43 | 2352 | 105 | 5.9 | 307 |
| tree | Rust | 2835（2824〜2845） | 16 | 2732 | 78 | 5.6 | 114 |
| tree | Rust+FNV | 1797（1791〜1819） | 16 | 1698 | 78 | 5.7 | 114 |
| vm | CRuby | 17267（17220〜17352） | 491 | 15535 | 1210 | 30.5 | 156 |
| vm | CRuby+YJIT | 5123（5087〜5200） | 244 | 4019 | 822 | 34.6 | 157 |
| vm | Spinel | 1118（1113〜1133） | 67 | 680 | 362 | 5.7 | 496 |
| vm | Kotlin | 676（654〜679） | 91 | 384 | 141 | 83.1 | 378 |
| vm | Go | 531（524〜538） | 44 | 374 | 106 | 5.9 | 295 |
| vm | Rust | 370（367〜379） | 16 | 270 | 76 | 5.6 | 114 |

- `tree` 計算式を構文木のまま再帰でたどり、変数を名前でHashから引く素直な実装です。
- `vm` 変数を番号に置き換え、計算式を平坦な整数配列の命令列に変えて実行する実装です。
- `Spinel+RBS` 同じRubyのソースに[型シグネチャ](ruby/sig/payroll.rbs)を渡してビルドした構成です。
- `Rust+FNV` `HashMap`のHash関数だけをFNV-1aに替えた構成です。

### 結果の読み方

計算の部分だけを比べると`vm`実装のSpinelは680msで、Rustの270msの2.5倍、GoとKotlinの1.8倍の時間がかかっています。

`tree`実装の差だけを見てSpinelがRustに近いとは言えません。`Spinel+RBS`の3518msは標準のRustの2835msの1.2倍ですが、Rustの`HashMap`は衝突攻撃に強い代わりに遅いHash関数を使います。Hash関数を替えたRustは1797msまで縮み、差は2.0倍に開きました。

`vm`実装の書き方はSpinelとYJITで有利になる一方、JITを使わないCRubyでは`tree`実装と変わりません。

Kotlinの時間にはJVMの起動とJITコンパイルが含まれています。起動だけで60msから80msほどかかるため、処理が短いほど不利です。

## Spinelを速くするには

このアプリで大きな差が出たのは型の渡し方とRubyコードの書き方です。最適化フラグを変えても時間はほとんど変わりませんでした。

### 効果があった変更

| どこを | どうするか | 効果 |
|---|---|---|
| [ruby/vm.rb](ruby/vm.rb) | 構文木とHashをやめ、変数を番号で引いて整数配列の命令列を実行する | 計算が4592msから680ms（6.8倍） |
| 整数かどうかの検証（[ruby/employees.rb](ruby/employees.rb)の`integer?`） | 正規表現をやめ、`getbyte`で1バイトずつ比べる | 読み込みが205msから68ms（3.0倍） |
| [ruby/tree.rb](ruby/tree.rb)の`payslip` | 明細ごとに`{}`を作らず、1つのHashを使い回す | `tree`実装の計算が3122msから1648ms（1.9倍） |
| ビルドコマンド | `--rbs ruby/sig`で型を渡す | `tree`実装の計算が4675msから3150ms（1.5倍） |

1行目と2行目の変更はこのリポジトリのコードに入っています。Hashの使い回しは`tree`実装を素直な書き方のまま残すため入れていません。

整数かどうかの検証を`getbyte`に替えるとYJITの読み込みも298msから246msに縮みます。ただし、JITを使わないCRubyでは337msから494msに延びます。

### 直す場所の見つけ方

1. 型が決まらない場所を探します。`--warn-widen`を付けてビルドすると、値がboxed（型の情報ごと包んだ形）になる引数と戻り値が表示されます。

   ```sh
   build/spinel/spinel ruby/main.rb -o build/app --warn-widen
   ```

2. 警告が出た場所の型を決めます。`--rbs`で型を渡すか、型が混ざる書き方を直してください。`tree`実装では空の`{}`と`[]`から始まる変数と、そこから値を受け取るメソッドに警告が出ました。`vm`実装でも命令番号を`{ add: 2 }.fetch(op)`のようにHashから引くと命令列全体の型が決まらなくなりました。`case`で整数リテラルを返す書き方に替えると警告はなくなります。

3. 時間のかかる場所を測ります。`--profile`を付けると、`perf`やmacOSの`sample`で関数名を読める実行ファイルになります。

   ```sh
   build/spinel/spinel ruby/main.rb --rbs ruby/sig --profile -o build/app
   ```

Spinelは渡されたRBSの型をそのまま信用します。コンパイル時に見つからない矛盾があると、実行時に違う型の値を別の型として読むおそれがあります。型を渡したあとは`check_cases.rb`のようなテストで出力を確かめてください。

### 効果がなかった変更

| 変更 | 結果 |
|---|---|
| `-O 3`、`--cc "cc -mcpu=native"` | 計算の変化は2%以内 |
| 環境変数`SPINEL_GC_THRESHOLD_KB=16384` | 計算の変化は3%以内 |
| `--int-overflow=wrap` | `vm`実装の計算が5%短縮。桁あふれが検出されず、誤った金額がそのまま出力される |
| `--gc=none` | `vm`実装の計算は1割短縮。書き出しが遅くなって全体は縮まらず、最大メモリは2285MBに増える |
| `Array#[]`を`fetch`に替える | `vm`実装の計算がSpinelで9%、YJITで80%延びる |

金額を扱うアプリでは`--int-overflow`を既定の`raise`のまま使ってください。

## メモリが増える理由と減らし方

### 理由

不要になったメモリの回収が始まるまでの間隔が長いためです。Spinelは次にGCを動かす時期を、[前回のGCで残った量の2倍](https://github.com/matz/spinel/blob/b1a14bc31ebbcfa9333c316cda2936e2d3774757/docs/internals/gc.md)を目安に決めます。計算結果のような大きなデータを持ち続けるプログラムでは、同じくらいの量の不要なオブジェクトが溜まるまでGCが動きません。

`vm`実装の最大メモリは計算が終わった時点で276MBでした。続く書き出しで約1460万個の短い文字列を作り、496MBまで増えています。CRuby+YJITは同じ書き出しでも157MBのまま変わりません。

参照が残って回収できないわけではありません。書き出しの途中で`GC.start`を呼ぶと、最大メモリは368MBに減ります。

### 減らし方

環境変数`SPINEL_GC_HEADROOM_KB`で、GCの間に増えてよい量に上限を付けます。

```sh
SPINEL_GC_HEADROOM_KB=1024 build/payroll-spinel-rbs vm 12 testdata/rules.txt employees.csv > payslips.csv
```

| 実装とビルド | 上限 | 最大メモリ | 全体の時間 |
|---|---|---|---|
| `vm`、`--rbs`あり | なし（既定） | 496MB | 1030ms |
| `vm`、`--rbs`あり | 4MB | 277MB | 1034ms |
| `vm`、`--rbs`あり | 1MB | 211MB | 1073ms |
| `tree`、`--rbs`あり | なし（既定） | 756MB | 3508ms |
| `tree`、`--rbs`あり | 4MB | 281MB | 3612ms |
| `tree`、`--rbs`あり | 1MB | 207MB | 3418ms |
| `tree`、`--rbs`なし | なし（既定） | 947MB | 5059ms |
| `tree`、`--rbs`なし | 4MB | 375MB | 13952ms |

先に型を決めてから上限を付けてください。型が決まらない`tree`実装では計算結果の配列がboxedになり、GCのたびに中身を1つずつたどります。上限を付けてGCの回数が増えると、時間は2.8倍に延びました。

明細ごとのHashを使い回すなど、作るオブジェクトを減らす変更もメモリの削減につながります。`tree`実装の最大メモリは756MBから496MBに減りました。

設定ごとの数値は[results/20261222-161653-spinel-tuning/summary.md](results/20261222-161653-spinel-tuning/summary.md)に、コード変更ごとの数値と段階別のメモリは[results/20261222-162115-spinel-code/summary.md](results/20261222-162115-spinel-code/summary.md)にあります。この2つの計測は3回の中央値です。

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
- 値 符号付き64ビット整数で計算します。計算式とCSVに書ける整数は18桁までです。除算は負の無限大方向へ丸めます。
- 演算 `+`、`-`、`*`、`/`、`>`と括弧が使えます。
- 関数 `if`、`min`、`max`、等級表を引く`lookup`があります。
- 変数 CSVの列名、`month`、それより前の行で定義した名前を参照できます。
- ファイル 文字コードはUTF-8、改行はLFかCRLFです。計算式の区切りにはスペースとタブを使えます。
- 誤り 構文の誤り、0での除算、桁あふれは、場所を標準エラーに出して終了コード1で終わります。CRubyの整数は桁あふれしないので、桁あふれの検出だけは対象外です。

[testdata/rules.txt](testdata/rules.txt)の料率、等級、税額は計測用の架空の値です。実際の給与計算には使えません。

## 使い方

Ruby 4.0、Go 1.27、Rust 1.98以降、JDK 21、Gradle、Cコンパイラが必要です。計測スクリプトはmacOSの`/usr/bin/time -l`を使います。

```sh
./setup.sh                      # Spinelを固定したコミットで取得し、全構成をビルドする
./parity.sh                     # 共通のテストケースで全構成の出力を確かめる
ruby bench.rb 200000 5          # 人数と回数を指定して全構成を測る
ruby tune_spinel.rb 200000 3    # Spinelの設定ごとの速さを測る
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
