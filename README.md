# spinel-payroll-formula-bench

給与規程の計算式を読み、従業員ごとの給与明細を計算するコマンドを、Ruby、Rust、Go、Kotlinで同じ仕様に作って速さを比べるベンチマークです。RubyのソースはCRubyでもそのまま動き、[Spinel](https://github.com/matz/spinel)でネイティブの実行ファイルにもコンパイルできます。

[SmartHRの記事](https://tech.smarthr.jp/entry/2026/12/21/155836)では、Rubyで書いたWasmランタイムをSpinelでビルドし、内部の設計を変えて大きく高速化していました。このリポジトリでは業務処理を題材に、コンパイラの効果と設計の効果を分けて測ります。

## 結果

Spinelでビルドすると`vm`実装は18271msから1018msになり、CRubyの17.9倍速く動きました。YJITと比べても4.6倍です。コンパイル言語との比較ではGoの1.9倍、Rustの2.8倍の時間で終わります。一方で最大メモリは522MBでCRubyの202MBの2.6倍に増えました。[設定を1つ加える](#メモリが増える理由と減らし方)と、速さをほぼ保ったまま212MBまで減らせます。

Apple M5 Pro（macOS 27.3）で従業員20万人の12か月分を計算し、5回の中央値を取った値です。

| 実装 | 構成 | 全体 ms（最小〜最大） | 読み込み ms | 計算 ms | 書き出し ms | 起動だけ ms | 最大メモリ MB |
|---|---|---|---|---|---|---|---|
| tree | CRuby | 18999（18900〜19018） | 485 | 17393 | 1089 | 30.4 | 163 |
| tree | CRuby+YJIT | 8485（8427〜8671） | 234 | 7559 | 662 | 32.6 | 164 |
| tree | Spinel | 3640（3622〜3647） | 67 | 3295 | 273 | 5.8 | 564 |
| tree | Spinel+RBS | 3639（3599〜3697） | 65 | 3290 | 273 | 5.7 | 564 |
| tree | Kotlin | 1589（1484〜1603） | 91 | 1310 | 133 | 63.4 | 823 |
| tree | Go | 2455（2442〜2472） | 43 | 2299 | 105 | 6.0 | 307 |
| tree | Rust | 2808（2801〜2820） | 16 | 2710 | 76 | 5.6 | 114 |
| tree | Rust+FNV | 1774（1767〜1784） | 16 | 1674 | 77 | 5.6 | 114 |
| vm | CRuby | 18271（18195〜18472） | 486 | 16480 | 1281 | 30.3 | 202 |
| vm | CRuby+YJIT | 4634（4588〜4670） | 237 | 3513 | 857 | 33.6 | 203 |
| vm | Spinel | 1018（1012〜1023） | 66 | 667 | 275 | 5.9 | 522 |
| vm | Kotlin | 655（652〜662） | 92 | 382 | 138 | 83.2 | 381 |
| vm | Go | 525（523〜535） | 43 | 369 | 105 | 6.1 | 303 |
| vm | Rust | 366（362〜367） | 16 | 269 | 75 | 5.5 | 114 |

- `tree` 計算式を構文木のまま再帰でたどり、変数を名前でHashから引く素直な実装です。
- `vm` 変数を番号に置き換え、計算式を平坦な整数配列の命令列に変えて実行する実装です。
- `Spinel+RBS` 同じRubyのソースに[型シグネチャ](ruby/sig/payroll.rbs)を渡してビルドした構成です。
- `Rust+FNV` `HashMap`のHash関数だけをFNV-1aに替えた構成です。

### 結果の読み方

計算の部分だけを比べると`vm`実装のSpinelは667msで、Rustの269msの2.5倍、Goの1.8倍、Kotlinの1.7倍の時間がかかっています。

`tree`実装の差だけを見てSpinelがRustに近いとは言えません。`Spinel`の3640msは標準のRustの2808msの1.3倍ですが、Rustの`HashMap`は衝突攻撃に強い代わりに遅いHash関数を使います。Hash関数を替えたRustは1774msまで縮み、差は2.1倍に開きました。

`vm`実装の書き方はSpinelとYJITで大きな効果があります。JITを使わないCRubyでは全体の時間の差は4%でした。

Kotlinの時間にはJVMの起動とJITコンパイルが含まれています。起動だけで60msから80msほどかかるため、処理が短いほど不利です。

## Spinelを速くするには

このアプリで大きな差が出たのは値の型が決まる書き方とRubyコードの設計です。最適化フラグを変えても時間はほとんど変わりませんでした。

### 効果があった変更

| どこを | どうするか | 効果 |
|---|---|---|
| [ruby/vm.rb](ruby/vm.rb) | 構文木とHashをやめ、変数を番号で引いて整数配列の命令列を実行する | 計算が3295msから667ms（4.9倍） |
| 整数かどうかの検証（[ruby/employees.rb](ruby/employees.rb)の`integer?`） | 正規表現をやめ、`getbyte`で1バイトずつ比べる | 読み込みが200msから66ms（3.0倍） |
| [ruby/tree.rb](ruby/tree.rb)の`payslip` | 明細ごとにHashを作らず、1つのHashを使い回す | `tree`実装の計算が3251msから1613ms（2.0倍） |
| [ruby/tree.rb](ruby/tree.rb)の`payslip` | 変数のHashを空の`{}`ではなく`{ 'month' => month }`から作り、値の型を決める | `tree`実装の計算が4685msから3251ms（1.4倍） |
| `min`と`max`の計算 | `[a, b].min`をやめ、比較で書く。このコードではSpinelが`[a, b].min`のたびに配列を作る | `vm`実装の計算が714msから665ms（1.1倍）、最大メモリが608MBから522MB |

Hashの使い回しは`tree`実装を素直な書き方のまま残すため入れていません。ほかの4つはこのリポジトリのコードに入っています。

型シグネチャを`--rbs`で渡すだけでは同じ効果は出ません。空の`{}`のままRBSを渡した場合の計算は4463msで、5%の短縮でした。値を入れて作る書き方にすると型はRBSなしで決まり、`--rbs`を付けても生成されるCは変わりません。

命令を実行する`VM#execute`は1つの長い`case`のままにしています。命令ごとに小さなメソッドへ分けると計算がSpinelで1.3倍、YJITで1.7倍、CRubyで1.6倍に延びました（従業員5万人での値）。

整数かどうかの検証を`getbyte`に替えるとYJITの読み込みも307msから233msに縮みます。ただし、JITを使わないCRubyでは333msから490msに延びます。

### 直す場所の見つけ方

1. 型が決まらない場所を探します。`--warn-widen`を付けてビルドすると、値がboxed（型の情報ごと包んだ形）になる引数と戻り値が表示されます。

   ```sh
   build/spinel/spinel ruby/main.rb -o build/app --warn-widen
   ```

2. 警告が出た場所の型を決めます。型が混ざる書き方を直すか、`--rbs`で型を渡してください。`tree`実装で変数のHashを空の`{}`から作ると、そのHashと、そこから値を受け取るメソッドに警告が出ます。`vm`実装でも命令番号を`{ add: 2 }.fetch(op)`のようにHashから引くと命令列全体の型が決まらなくなります。`case`で整数リテラルを返す書き方に替えると警告はなくなります。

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
| `--int-overflow=wrap` | `vm`実装の計算が6%短縮。桁あふれが検出されず、誤った金額がそのまま出力される |
| `--gc=none` | `vm`実装の計算は15%短縮。書き出しが遅くなって全体の時間は変わらず、最大メモリは2322MBに増える |
| `Array#[]`を`fetch`に替える | `vm`実装の計算がSpinelで11%延び、YJITで1.9倍になる |

金額を扱うアプリでは`--int-overflow`を既定の`raise`のまま使ってください。

## メモリが増える理由と減らし方

### 理由

不要になったメモリの回収が始まるまでの間隔が長いためです。Spinelは次にGCを動かす時期を、[前回のGCで残った量の2倍](https://github.com/matz/spinel/blob/b1a14bc31ebbcfa9333c316cda2936e2d3774757/docs/internals/gc.md)を目安に決めます。計算結果のような大きなデータを持ち続けるプログラムでは、同じくらいの量の不要なオブジェクトが溜まるまでGCが動きません。

`vm`実装の最大メモリは計算が終わった時点で275MBでした。続く書き出しで約1480万個の短い文字列を作り、522MBまで増えています。CRubyは同じ書き出しで155MBから202MBに増えるだけです。

参照が残って回収できないわけではありません。書き出しの途中で`GC.start`を呼ぶと、最大メモリは375MBに減ります。

GCが動く時期は人数や小さな書き方の違いでもずれるため、最大メモリは人数に比例しません。CRuby+YJITも18万人で144MB、20万人で203MB、22万人で173MBと上下します。1つの人数の値だけで比べず、[人数ごとの値](results/20261222-211200-spinel-code/summary.md)も見てください。

### 減らし方

環境変数`SPINEL_GC_HEADROOM_KB`で、GCの間に増えてよい量に上限を付けます。

```sh
SPINEL_GC_HEADROOM_KB=1024 build/payroll-spinel vm 12 testdata/rules.txt employees.csv > payslips.csv
```

| 実装 | 上限 | 最大メモリ | 全体の時間 |
|---|---|---|---|
| `vm` | なし（既定） | 522MB | 1020ms |
| `vm` | 16MB | 370MB | 1023ms |
| `vm` | 4MB | 286MB | 1025ms |
| `vm` | 1MB | 212MB | 1053ms |
| `tree` | なし（既定） | 564MB | 3639ms |
| `tree` | 16MB | 390MB | 3781ms |
| `tree` | 4MB | 286MB | 3714ms |
| `tree` | 1MB | 212MB | 3641ms |
| `tree`（変数のHashを空の`{}`から作る） | なし（既定） | 925MB | 5033ms |
| `tree`（変数のHashを空の`{}`から作る） | 4MB | 379MB | 13889ms |

上の8行は`--rbs`を付けたビルドで測りました。

先に型を決めてから上限を付けてください。型が決まらない書き方では計算結果の配列がboxedになり、GCのたびに中身を1つずつたどります。上限を付けてGCの回数が増えると、時間は2.8倍に延びました。

設定ごとの数値は[results/20261222-210804-spinel-tuning/summary.md](results/20261222-210804-spinel-tuning/summary.md)に、コード変更ごとの数値と段階別のメモリは[results/20261222-211200-spinel-code/summary.md](results/20261222-211200-spinel-code/summary.md)にあります。設定ごとと変更ごとの表は3回の中央値です。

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

RuboCop（1.93.0）と言語ごとのテストは次のコマンドで動きます。

```sh
rubocop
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
