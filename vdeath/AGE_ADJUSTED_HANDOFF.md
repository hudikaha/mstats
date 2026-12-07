# 小金井市年齢調整死亡数の作業引き継ぎ

最終確認日: 2026-09-23

## 今回確認したこと

- 年齢調整処理は `vdeath/import/vdeathp.rb` の `excess` subcommand に実装されている。
- `~/icloud/vdeath/vdeathp.rb` は旧版で、`--excess` optionを持たない。旧版を起動すると `invalid option: --excess` になる。
- 現行版は `excess` を最初の引数に置き、`--start-year`、`--until-year`、`--standard-year`、`--output`を使う。
- 2025年を標準人口にして2010～2025年を再計算した。

## 実行したコマンド

```sh
cd ~/icloud/mstats/vdeath/import && ./vdeathp.rb excess --start-year 2010 --until-year 2025 --standard-year 2025 --headers ~/icloud/vdeath/src/jp132101_東京都小金井市-Koganei-Tokyo-JP_header.csv --loc jp13210 --area 'Koganei/Tokyo' --areaj '東京都小金井市' --prohibit-reason-in --output ~/icloud/vdeath/3-age-adjusted.csv ~/icloud/vdeath/src/jp132101_東京都小金井市-Koganei-Tokyo-JP_all3.csv
```

実行結果は `jp13210 rows=262479 age_reference=2025-12-25`。出力はrepository外の次のファイルに保存されている。

```text
~/icloud/vdeath/3-age-adjusted.csv
```

2025年の出力行は、人口126,836、死亡数1,058、年齢調整死亡数1,058.0、年齢調整死亡率834.15（10万人あたり）。

## 公式値との照合

東京都総務局「人口の動き（令和7年中）」第16-1表の小金井市総数は、2025年の死亡数1,106人。月別は151、100、93、77、91、65、97、96、92、72、80、92である。

2024年の公式死亡数は1,114人（東京都保健医療局の人口動態統計）。

個票CSVの月日はゼロ埋めされない場合がある。`2025/09`だけを検索すると誤りで、`2025/9`も含めて集計する必要がある。現在の個票の2025年死亡数は、1月134、2月105、3月88、4月86、5月82、6月72、7月100、8月97、9月72、10月76、11月84、12月63、合計1,059人。したがって「8月・9月が欠落」とした以前の説明は誤りである。

## 再開時の注意

- 公式1,106人と個票1,059人の差47人を、月別・個票の収録条件を確認して調べる。
- 年齢調整結果を更新する場合は、個票の最新ファイルを確認してから`excess`を再実行する。
- `~/icloud/vdeath/3-age-adjusted.csv`はrepository外の生成物で、Gitには追加しない。
- 旧版`~/icloud/vdeath/vdeathp.rb`と現行版`~/icloud/mstats/vdeath/import/vdeathp.rb`を混同しない。
- 月の比較では`2025/9`と`2025/09`を同じ月として扱う。

