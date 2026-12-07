# 公開Elasticsearch APIの運用

[English](ELASTICSEARCH_PUBLIC.md) | 日本語

`medicalfacts.info` は、5つのdatasetをHTTPSとnginx経由で読取専用公開します。
Elasticsearch自体の認証は維持し、browserやAPI clientには認証情報を渡しません。

server-side CGIは外部DNSやTLSを経由せず、loopback専用listener
`http://localhost:9401/elastic/`から同じ読取専用APIを使用します。公開datasetを読むCGIは
`espass.txt`を使用しません。listenerの番号は、8080がWordPressなどと衝突しやすく、
9200〜9400がElasticsearch自身のHTTP・transport範囲であるため9401としています。
別の番号にする場合は、CGIの環境変数`MSTATS_ELASTIC_URL`（例:
`http://localhost:9401/elastic`）をnginx設定と合わせます。

```text
公開名  Elasticsearchでの接続先
mstats  alias -> mstats20261207
kcor    alias -> kcor20260816
vdeath  alias -> vdeath20260816（接種後死亡data）
indiv   alias -> indiv20260816（週単位匿名化IND）
indivdth alias -> indivdth20260816（死亡者のみの週単位匿名化個票）
```

公開pathは次に限定します。

```text
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_search
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_count
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_mapping
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_field_caps
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_doc/{id}
```

`GET`、`POST`、CORS preflightの`OPTIONS`だけを受け付けます。`_doc/{id}`による
文書取得は`GET`と`OPTIONS`だけを受け付けます。Elasticsearch側でも
`config/elasticsearch/public-reader-role.json`により`read`と
`view_index_metadata`権限だけを許可します。

## 非公開credential

server上のrepository外に次のfileを置きます。

```text
~/.config/mstats/espublic.txt
```

形式:

```text
account:password
```

このaccountには公開読取専用roleだけを割り当てます。Nginxへ配置する設定には、このfileから
生成したBasic認証値が含まれるため、`/etc/nginx`内で非公開に保ちます。

## 配備順序

1. Elasticsearchの公開読取専用roleを作成または更新する。
2. `espublic.txt`から専用userを作成する。
3. 設定例から非公開Nginx設定を生成する。
4. `nginx -t`を実行する。
5. Nginxをreloadする。
6. client認証なしで5つの公開名を検証する。
7. 書込みAPIと対象外indexが403、404、または405になることを確認する。

内部listenerは`config/nginx/elasticsearch-internal.conf.example`を基に設定し、
外部interfaceでは待ち受けないでください。

Elasticsearchのanonymous認証を有効にせず、管理accountをNginx設定へ書いてはいけません。

利用者向けのquery例は[Elasticsearch APIの利用方法](ELASTICSEARCH_API_ja.md)を参照してください。

## 2026-10-24のサーバー移行

`medicalfacts.info`のCGIとElasticsearchはansinkoganei.orgと同じ新サーバーへ移行した。
旧サーバーはDNS切替中のアクセスを新側へ中継する。公開URLは変更しない。
`web/vaxx.rb`と、既存URL・cache workerの互換性を保つ`web/mortality.rb`・
`web/mortyear.rb`の直書き接続先も9401に揃えた。この3fileの直接接続先は固定9401で、
`MSTATS_ELASTIC_URL`による変更は共通helperを使う経路に適用する。
公開外の古いpageの機能改修は行わず、移行に必要な接続先の変更に限定した。

## DNS切替完了と運用時の注意（2026-12-07文書照合）

2026-10-25にDNS切替まで完了した。新サーバーは`153.127.51.230`、文書ルートは
`/home/magician/fujikawa/covid19/`。移行時の構成はホストのRuby 3.3.8＋fcgiwrapと、
DockerのElasticsearch 7.14.0（container `medicalfacts-elasticsearch-es-1`）である。
CGIの内部読取APIは`localhost:9401`を使い、mortyear cache workerを含むcronも新側へ移した。
旧`153.126.207.23`のWeb・ESは既存サービス依存と復旧用に保持した。

参照元は別workspace `~/icloud/sakura/sites/medicalfacts/README.md`の10月25日完了記録と
`sakura/WORK_STATUS.md`。今回の移行状況の整理は文書に基づく。証明書更新の実行結果は再確認していない。移行記録では証明書更新dry-runは未実施である。

本repositoryには旧配備例と`cdeath/Makefile`の`SERVER ?= fujikawa.org`が残る。
新側のdata投入用環境の確認範囲は下記のとおりであり、
ホスト名だけの置換で投入手順が動くとは扱わない。配備・投入前に接続先と実設定を確認する。
過去の引継ぎ内の「移行前」「未実施」は日付と後続の完了記録を照合して判断する。

### 同日の自動取得準備調査で確認した範囲

新側へSSHで読取確認し、Ruby 3.3.8、zsh、make、curl、unzipとWeb root・cache directoryの
存在を確認した。標準の`/home/magician/mstats`、`/home/magician/icloud/mstats`、`/Users`、
`/usr/share/logstash/bin/logstash`、`~/.config/mstats/hmdpass.txt`は存在しなかった。
CodexとLogstashは通常のPATHに見つからず、Pythonのpandas・xlrd・openpyxlも未導入だった。
別pathや別userでの配置は未調査。一般userでDocker socketへ接続できず、稼働containerの
再確認はしていない。公開`mstats` APIの系列別集計はHTTP 200で取得できた。

既存MakefileにはmacOS用`date -j`、旧server名、`/Users`固定pathが残るため、
サーバー自動取得には取得環境とLinux対応を整備する必要がある。取得・投入・cron変更は未実施。

## 2026-12-07のdata更新完了

上記の初回調査後、新serverに`/home/magician/mstats/`の投入用helper・設定・dataを配置した。
Logstash 7.14.0は一回実行用Dockerで使用し、既存Web・ES・cronは停止していない。
`mstats` aliasは3,873,138件の`mstats20261207`を指す。`morttr.rb`・`morttr2.rb`もalias参照へ統一した。
旧画面が直接読んでいた8月21日版の列名整理・overlayも保持した。
取得対象、原資料、全件照合、公開確認、次の自動取得環境の未実施事項は[更新記録](DATA_UPDATE_ja.md)を参照。

## 2026-12-08からの固定index更新（12月7日に設定）

magicianのcrontabへ毎朝05:15 JSTのHMD/e-Stat取得・CSV生成・差分反映を登録した。
`mstats20261207`の全3,873,138件を`mstats20261208`へコピー済みで、12月7日のaliasは元のまま。
12月8日の初回実行で`mstats`をコピーへ切り替え、以後は同じindexの変更行・新規IDを更新する。
日次のindex再作成は行わない。元indexは保持する。
起動予定はcron、実行のresource制限だけsystemd serviceを使い、旧timerは無効。
設定・検証・更新履歴は[自動取得・更新](AUTO_FETCH_ja.md)を参照する。
