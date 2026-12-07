# HMD・日本統計の更新記録と再実行手順

[English](DATA_UPDATE.md) | 日本語

後続の運用変更（2026-12-07）: magicianのcronで毎朝05:15に取得・変換・差分反映する。
`mstats20261208`は現行indexのコピーとして一度だけ作成済み。12月8日の初回実行でaliasを切り替え、
以後は同じindexへ更新・追記する。以下の新index作成手順を毎回繰り返す運用ではない。
現在の設定・検証記録は[自動取得・更新](AUTO_FETCH_ja.md)を参照する。

## 2026-12-07の更新対象

1. HMD STMF: 2026-10-26更新のpooled CSV。変換後411,660件、最終期間2026w42。
2. 日本人口推計: 月報2026-11まで。2026-07以降の原資料はExcelで保存し、LibreOfficeでCSVへ変換した。2025年国勢調査に基づく2025-10～2026-05の改定値を月報より後に読み、同じIDの確定人口を置き換える。
3. 日本死因別月報: 2026-03～2026-07を追加。8月は取得時点で未公表。Shift_JISの原CSVも変換時に読み、原本は変更しない。
4. 日本確定死亡: 2025年を追加。月別・年齢・性・死因の確定表を使い、年次と週次を再生成する。
5. 日本乳児・周産期死亡: 2025年版6-1・8-1表から2000～2025年を再生成する。

2025年の全死因・男女計は、確定月次合計と生成年次値がともに1,589,533人。
人口の独立照合値は、2026-01確定人口122,733,000人（改定値）、2026-06確定人口122,598,000人、2026-11概算人口122,430,000人。

## 新serverと公開画面の参照先

新serverは`153.127.51.230`。旧serverへの投入を実行しない。
12月7日の実機調査では、公開alias `mstats`は`mstats20260819`（3,572,504件）を指す一方、
`morttr.rb`と`morttr2.rb`は`mstats20260821`（3,822,264件）を直接参照していた。
差分は既存COVID症例・死亡・接種CSVの249,760件で、今回の新indexにも保持する。
新しいOWID原データを取得したという意味ではない。
さらに8月19日版には旧列名`death_cause`が残り、8月21日版では`dname`へ整理されていた。
WPP・癌・UN月次・OECD近似系列、日本の実週次、米国公式年次は8月21日版から引き継ぎ直し、
同版との全件照合も実施する。今回再生成した日本・海外HMD系列はこの引継ぎの対象から除く。

更新用indexは`mstats20261207`。`mstats`のコピーへ更新CSVと上記overlayを投入する。
旧HMDのうち新版にない9件は、実indexのIDを照合して列挙し、更新用indexから除去する。
公開画面は開発版で検査した同一fileを正式版へ反映し、`mstats` alias参照へ揃える。
旧indexと変更前CGI・catalogは切戻し用に保持する。

## 原資料と変換

原資料・生成CSV・認証情報はGitへ入れない。ローカルの作業dataは`~/work/mstats/`、
新serverの投入用dataは`/home/magician/mstats/data/`へ置く。
原Excelは`popjp-reports/`、改定人口は`confirmed-update/pop-revised/`へ保存し、
`cdeath/src/popjp-reports`と`cdeath/src/popjp-revised`はそれらへのGit対象外のlinkとする。

| 原資料 | e-Stat statInfId | fileKind |
|---|---|---|
| 人口月報2026-07～11 | 000040475813、000040489775、000040501636、000040514717、000040526812 | 4 |
| 死因別月報2026-03～07 | 000040479786、000040497582、000040510315、000040520639、000040535204 | 1 |
| 改定人口2025-10～2026-05 | 000040526275 | 0 |
| 確定死亡2025年・全国・月／年齢／性／死因 | 000040502951 | 1 |
| 乳児2025年6-1 | 000040502588 | 1 |
| 周産期2025年8-1 | 000040502652 | 1 |

原資料の取得例（既存fileは上書きしない）:

```sh
make -C cdeath fetch-source \
  SOURCE_URL='https://www.e-stat.go.jp/stat-search/file-download?statInfId=000040502951&fileKind=1' \
  SOURCE_PATH="$HOME/work/mstats/confirmed-update/2025.csv"
```

確定死亡原CSVは`cdeath/src/causejp-cfm/2025.csv`、乳児・周産期原CSVは
`cdeath/src/infantjp/2025-infant-6-1.csv`と`2025-perinatal-8-1.csv`へ配置する。
人口月報Excelは`popjp-reports/YYYY-MM.xlsx`、改定人口Excelは`popjp-revised/revised.xlsx`を使う。

```sh
make -C cdeath fetch-stmf
make -C cdeath fetch
make -C cdeath prepare-pop-reports prepare-pop-revisions
make -C cdeath csv
make -C cdeath confirmed-csv
make -C cdeath jp-yearly-csv jp-infant-yearly-csv stmf-csv
```

`fetch`は現行のCodex探索による月次CSV取得。Excelのみの公表分と確定数・改定値は、
上表で確認した原資料を別途保存してから変換する。`csv`完了後に`confirmed-csv`を実行し、
その後に年次生成へ進む。これらを`make -j`で同時実行しない。
`confirmed-csv`は1999年からの連続した確定年を検査する。

## 新serverへの投入と検証

新serverには既存のElasticsearch 7.14.0が稼働する。Logstashは7.14.0の一回実行用Dockerを使い、
host networkから127.0.0.1:9200へ接続する。認証値はserver外部設定fileからRuby内部で読み、
command lineやGitへ含めない。Web・ES・既存cronを停止する手順ではない。

```sh
make -C cdeath server-update-setup
make -C cdeath server-update-prepare UPDATE_INDEX=mstatsYYYYMMDD
make -C cdeath server-update-upload UPDATE_FILES='/absolute/path/a.csv /absolute/path/b.csv'
make -C cdeath server-update-import UPDATE_INDEX=mstatsYYYYMMDD UPDATE_FILES='/absolute/path/a.csv /absolute/path/b.csv'
make -C cdeath server-update-preserve UPDATE_INDEX=mstatsYYYYMMDD PRESERVE_INDEX=mstats20260821
make -C cdeath server-update-verify-preserved UPDATE_INDEX=mstatsYYYYMMDD PRESERVE_INDEX=mstats20260821
make -C cdeath server-update-verify UPDATE_INDEX=mstatsYYYYMMDD UPDATE_FILES='/absolute/path/a.csv /absolute/path/b.csv' REMOVED_IDS=/absolute/path/removed.json
make -C cdeath server-update-activate UPDATE_INDEX=mstatsYYYYMMDD EXPECTED_COUNT=N
```

`server-update-preserve`と`server-update-verify-preserved`は、今回のaliasと画面の参照先の分離を解消するための手順である。通常の次回更新では、統一後の最新`mstats`からコピーするため、旧8月21日版からの引継ぎは不要。

`prepare`は新しい物理indexだけを作る。既存の同名indexを削除・再作成しない。
`import`は公開aliasの参照先への投入を拒否し、CSVのIDだけを削除してから完全なdocumentを投入する。
`verify`は全CSVの各ID・値・出典を新indexと照合し、旧indexにない追加ID数と明示した削除ID数から
総件数も検査する。`activate`は検証した件数と一致する場合にaliasをatomicに切り替える。
全対象CSVをまとめて`verify`へ渡す。個別fileだけの検査では、別fileの追加分を含む総件数が一致しない。

削除IDのJSONは文字列配列である。`server-update-prune REMOVED_IDS=...`で更新用indexだけから削除する。
HMDの削除候補はserver helperの`hmd-withdrawn`で旧実indexと新CSVを比較して作れる。
ローカルの旧CSVと実indexが一致するとは仮定しない。

catalogは`make -C cdeath morttr-catalog-csv YEARLY_INDEX=...`で再生成する。
公開alias用catalogのindex識別子とfile名も`mstats`に合わせる。
入力dataを含むcache keyは更新後のdataから変わるため、過去の完成cacheを一括削除しない。
公開確認は代表一pageでHTTP・埋込みdata・描画後DOM・loading消去・目視を確認する。

## 現在の作業状態

2026-12-07完了: 新serverの`mstats20261207`へ投入し、`mstats` aliasと正式・開発画面の参照先を統一した。
更新CSVの2,848,403件と、8月21日版から保持した1,024,735件の合計3,873,138件を全件照合し、不一致0。
公開APIでも切替先index、2025年確定死亡数、2026-11人口、ドイツ2026w41を確認した。
代表一page MY31のHTTP・HTML、描画後DOM、計算中表示の消去、3段の線・帯・累積の目視を確認した。
検査は`make -C cdeath server-update-public-check EXPECTED_COUNT=3873138`と`make -C cdeath morttr-update-check`で再実行できる。
開発版と正式版のSHA-256はともに`0a041f9397f25278a701b47a75460e4a55749cb1f3788543466f9f3e71774606`。
旧indexと`/home/magician/backups/mstats-update-20261207/`のCGI・catalogは保持した。
検査logとMY31 screenshotはローカル`cdeath/tmp/make/`、全件照合logはserverの`/home/magician/mstats/logs/`にある（Git対象外）。

この初回更新の取得・変換はローカルで実行した。その後に進めたserver側の自動取得環境、
検証範囲・resource制限・現在の運用状態は[自動取得の運用記録](AUTO_FETCH_ja.md)を参照する。
通常の月次取得にCodexの起動は不要。

投入中にDocker版Logstashの管理APIが既定で全interface待受となることを確認したため、
9600/tcpだけに一時的なIPv4・IPv6 INPUT拒否rule（comment `mstats-import-temporary`）を追加した。
変更前ruleは`/var/backups/mstats-update-20261207/`へ保存した。
server helperの以後の起動は`--http.host 127.0.0.1`を明示する。
今回の投入終了・管理portの消滅を確認し、一時ruleだけを撤去済み。修正したloopback固定の起動方法も、乳児・周産期104件の一回実行で正常終了を確認した。
