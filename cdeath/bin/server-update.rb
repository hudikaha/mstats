#!/usr/bin/env ruby
# frozen_string_literal: true

require 'csv'
require 'json'
require 'net/http'
require 'fileutils'
require 'set'

$stdout.sync = true
ROOT = File.expand_path('..', __dir__)
USER_NAME, PASSWORD = File.read(File.expand_path('~/.config/mstats/espass.txt')).strip.split(':', 2)

# 認証値はRuby内部で渡し、command lineや出力へ含めない。
# Keep credentials inside Ruby requests and subprocess environments.
def es(method, path, body = nil)
  uri = URI("http://127.0.0.1:9200/#{path}")
  req = Net::HTTP.const_get(method.capitalize).new(uri)
  req.basic_auth(USER_NAME, PASSWORD)
  if body
    req['Content-Type'] = body.is_a?(String) ? 'application/x-ndjson' : 'application/json'
    req.body = body.is_a?(String) ? body : JSON.generate(body)
  end
  res = Net::HTTP.start(uri.host, uri.port, read_timeout: 600) { |h| h.request(req) }
  abort "ES #{method} #{path}: HTTP #{res.code}" unless res.is_a?(Net::HTTPSuccess)
  JSON.parse(res.body)
end

def physical!(index)
  abort 'dated physical index required' unless index&.match?(/\Amstats\d{8}(?:-\d+)?\z/)
end

# 今回再生成しないWPP・癌・UN等と、日本の実週次・米国公式年次を保持する。
# Preserve WPP, cancer, UN, Japanese observed weeks and US official annual series.
def preserved_query
  {bool: {minimum_should_match: 1, should: [
    {terms: {type: %w[ncc mcij ncr unmonth recon unwpp2024est unwpp2024prj unwpp2024expest unwpp2024expprj]}},
    {bool: {filter: [{term: {type: 'stmf'}}, {regexp: {loc: 'jp.*'}}]}},
    {bool: {filter: [{term: {type: 'cfm'}}, {term: {loc: 'usa'}}]}}
  ]}}
end

# 長時間taskの進捗を残し、失敗を検出してから次へ進む。
# Record asynchronous task progress and stop on failures.
def task_wait(task)
  loop do
    status = es('get', "_tasks/#{task}")
    if status['completed']
      abort "ES task failed: #{task}" if status['error'] || !status.fetch('response', {}).fetch('failures', []).empty?
      puts JSON.generate(status.fetch('response'))
      return status.fetch('response')
    end
    puts JSON.generate(status.dig('task', 'status'))
    sleep 20
  end
end

command, index, *files = ARGV
physical!(index)
case command
when 'difference'
  source, id = files
  physical!(source)
  a = es('get', "#{source}/_doc/#{id}").fetch('_source')
  b = es('get', "#{index}/_doc/#{id}").fetch('_source')
  puts JSON.pretty_generate((a.keys | b.keys).reject { |key| key == '@timestamp' || a[key] == b[key] }.to_h { |key| [key, {source: a[key], target: b[key]}] })
when 'status'
  puts JSON.pretty_generate(indices: es('get', '_cat/indices/mstats*?format=json&h=index,docs.count,store.size,status'),
                            aliases: es('get', '_cat/aliases/mstats*?format=json&h=alias,index'))
when 'prepare'
  aliases = es('get', '_alias/mstats')
  abort 'mstats must resolve to exactly one physical index' unless aliases.length == 1
  src = aliases.keys.first
  abort 'destination is live' if index == src
  mapping = es('get', "#{src}/_mapping").fetch(src).fetch('mappings')
  es('put', index, settings: {number_of_shards: 1, number_of_replicas: 0,
                            max_result_window: 1_000_000, 'index.mapping.coerce': false}, mappings: mapping)
  FileUtils.mkdir_p(File.join(ROOT, 'logs'))
  record = {source: src, destination: index, before: es('get', "#{src}/_count"), time: Time.now.utc.to_s}
  File.write(File.join(ROOT, 'logs', "#{index}-before.json"), JSON.pretty_generate(record))
  job = es('post', '_reindex?wait_for_completion=false', source: {index: src}, dest: {index: index, op_type: 'create'})
  task_wait(job.fetch('task'))
  es('post', "#{index}/_refresh")
  abort 'copied count differs' unless es('get', "#{index}/_count")['count'] == record[:before]['count']
  record[:copy_complete] = true
  File.write(File.join(ROOT, 'logs', "#{index}-before.json"), JSON.pretty_generate(record))
when 'import'
  abort 'CSV files required' if files.empty?
  abort 'refusing to import into live index' if es('get', '_alias/mstats').key?(index)
  record = JSON.parse(File.read(File.join(ROOT, 'logs', "#{index}-before.json")))
  abort 'verified index copy required' unless record['destination'] == index && record['copy_complete']
  age_mapping = es('get', "#{index}/_mapping").dig(index, 'mappings', 'properties', 'age_all')
  abort 'canonical age mapping required' unless age_mapping == {'type' => 'scaled_float', 'scaling_factor' => 100.0}
  files.each do |path|
    path = File.realpath(path)
    abort 'CSV outside data directory' unless path.start_with?(File.join(ROOT, 'data') + '/')
    expected = 0
    ids = []
    delete_batch = lambda do
      next if ids.empty?
      body = ids.map { |id| JSON.generate(delete: {_index: index, _id: id}) }.join("\n") + "\n"
      result = es('post', '_bulk', body)
      abort 'bulk delete failed' if result['errors']
      ids.clear
    end
    # 指定CSVのIDだけを削除してから完全なdocumentを投入する。
    # Delete only supplied CSV IDs before indexing complete documents.
    # canonical CSVの先頭IDは引用符・commaを持たないので、削除準備では残りの列を解析しない。
    # Canonical leading IDs contain no quotes or commas; skip parsing other columns for deletion.
    File.foreach(path).with_index do |line, number|
      if number.zero?
        abort 'expected leading id column' unless line.start_with?('id,')
        next
      end
      id = line.split(',', 2).first
      abort 'invalid canonical id' unless id.match?(/\A[a-z0-9_.-]+\z/)
      expected += 1
      ids << id
      delete_batch.call if ids.length >= 5000
      puts "prepared=#{expected} file=#{File.basename(path)}" if (expected % 100_000).zero?
    end
    delete_batch.call
    puts "import #{File.basename(path)} rows=#{expected}"
    env = {'MSTATS_ES_USER' => USER_NAME, 'ES_PASSWORD' => PASSWORD,
           'MSTATS_ES_HOST' => '127.0.0.1:9200', 'MSTATS_YEARLY_INDEX' => index,
           'MSTATS_IMPORT_PATH' => path, 'LS_JAVA_OPTS' => '-Xms512m -Xmx512m',
           'XPACK_MONITORING_ENABLED' => 'false'}
    args = ['docker', 'run', '--rm', '--network', 'host']
    env.each_key { |key| args += ['--env', key] }
    args += ['--mount', "type=bind,src=#{ROOT},dst=#{ROOT},readonly",
             'docker.elastic.co/logstash/logstash:7.14.0',
             '-w', '1', '--pipeline.ordered', 'true', '--http.host', '127.0.0.1',
             '-f', File.join(ROOT, 'config', 'mstats-import.conf')]
    abort "Logstash failed: #{File.basename(path)}" unless system(env, 'sudo', '-n', '--preserve-env=' + env.keys.join(','), *args)
  end
  es('post', "#{index}/_refresh")
when 'activate'
  abort 'expected count required' unless files.first&.match?(/\A\d+\z/)
  abort 'count differs' unless es('get', "#{index}/_count")['count'] == files.first.to_i
  aliases = es('get', '_alias/mstats')
  abort 'one source required' unless aliases.length == 1
  es('post', '_aliases', actions: [{remove: {index: aliases.keys.first, alias: 'mstats'}},
                                 {add: {index: index, alias: 'mstats'}}])
  puts JSON.generate(es('get', '_alias/mstats'))
when 'verify'
  abort 'CSV files required' if files.empty?
  source = es('get', '_alias/mstats').keys.fetch(0)
  abort 'verify before activation' if source == index
  removed = 0
  files.select { |path| path.end_with?('.json') }.each do |path|
    ids = JSON.parse(File.read(path))
    query = {query: {ids: {values: ids}}}
    removed += es('post', "#{source}/_count", query).fetch('count')
    abort 'obsolete IDs remain' unless es('post', "#{index}/_count", query).fetch('count').zero?
  end
  files = files.select { |path| path.end_with?('.csv') }
  added = 0
  checked = 0
  next_report = 100_000
  files.each do |path|
    batch = []
    check = lambda do
      next if batch.empty?
      ids = batch.map { |row| row.fetch('id') }
      original = es('post', "#{source}/_mget?_source=false", ids: ids).fetch('docs')
      added += original.count { |doc| !doc['found'] }
      actual = es('post', "#{index}/_mget", ids: ids).fetch('docs')
      batch.zip(actual).each do |row, doc|
        abort "missing imported ID #{row['id']}" unless doc['found']
        values = doc.fetch('_source')
        row.each do |key, expected|
          next if expected.to_s.empty?
          got = values[key]
          good = if key.start_with?('age_') || %w[year month week].include?(key)
                   (Float(expected) - Float(got)).abs < 0.0051
                 elsif key == 'src_url'
                   JSON.parse(expected) == got
                 else
                   expected == got
                 end
          abort "CSV mismatch #{row['id']} field=#{key}" unless good
        end
      end
      checked += batch.length
      if checked >= next_report
        puts "verified=#{checked} added=#{added}"
        next_report = (checked / 100_000 + 1) * 100_000
      end
      batch.clear
    end
    CSV.foreach(path, headers: true) do |row|
      batch << row.to_h
      check.call if batch.length >= 2000
    end
    check.call
    puts "verified file=#{File.basename(path)} total=#{checked} added=#{added}"
  end
  expected = es('get', "#{source}/_count").fetch('count') + added - removed
  actual = es('get', "#{index}/_count").fetch('count')
  abort "total mismatch expected=#{expected} actual=#{actual}" unless expected == actual
  puts "verification=ok checked=#{checked} expected_total=#{expected}"
when 'prune'
  abort 'refusing to prune live index' if es('get', '_alias/mstats').key?(index)
  ids = JSON.parse(File.read(files.fetch(0)))
  abort 'expected a small explicit ID array' unless ids.is_a?(Array) && ids.length <= 65_000 && ids.all? { |id| id.is_a?(String) }
  result = es('post', "#{index}/_delete_by_query?refresh=true", query: {ids: {values: ids}})
  abort 'prune failed' unless result.fetch('failures').empty?
  puts "pruned=#{result.fetch('deleted')}"
when 'hmd-withdrawn'
  ids = CSV.foreach(files.fetch(0), headers: true).map { |row| row['id'] }.to_set
  source = es('get', '_alias/mstats').keys.fetch(0)
  withdrawn = []
  after = nil
  loop do
    query = {size: 5000, _source: false, sort: [{id: 'asc'}],
             query: {bool: {filter: [{term: {type: 'stmf'}}], must_not: [{regexp: {loc: 'jp.*'}}]}}}
    query[:search_after] = after if after
    hits = es('post', "#{source}/_search", query).dig('hits', 'hits')
    break if hits.empty?
    hits.each { |hit| withdrawn << hit['_id'] unless ids.include?(hit['_id']) }
    after = hits.last.fetch('sort')
  end
  File.write(files.fetch(1), JSON.pretty_generate(withdrawn))
  puts "withdrawn=#{withdrawn.length}"
when 'preserve'
  source = files.fetch(0)
  physical!(source)
  abort 'refusing to overwrite live index' if es('get', '_alias/mstats').key?(index)
  job = es('post', '_reindex?wait_for_completion=false',
           source: {index: source, query: preserved_query}, dest: {index: index})
  task_wait(job.fetch('task'))
  es('post', "#{index}/_refresh")
  expected = es('post', "#{source}/_count", query: preserved_query).fetch('count')
  actual = es('post', "#{index}/_count", query: preserved_query).fetch('count')
  abort 'preserved series count differs' unless expected == actual
  puts "preserved=#{actual}"
when 'verify-preserved'
  # 別の公開画面が参照していたindexの未更新系列も値を照合する。
  # Compare unchanged series with the index previously used by another public page.
  source = files.fetch(0)
  physical!(source)
  after = nil
  checked = 0
  mismatches = []
  loop do
    query = {size: 5000, sort: [{id: 'asc'}], query: preserved_query}
    query[:search_after] = after if after
    hits = es('post', "#{source}/_search", query).dig('hits', 'hits')
    break if hits.empty?
    docs = es('post', "#{index}/_mget", ids: hits.map { |hit| hit['_id'] }).fetch('docs')
    hits.zip(docs).each do |hit, doc|
      expected = hit.fetch('_source').reject { |key, _| key == '@timestamp' }
      actual = doc.fetch('_source', {}).reject { |key, _| key == '@timestamp' }
      mismatches << hit['_id'] unless expected == actual
    end
    checked += hits.length
    puts "preserved_checked=#{checked} mismatches=#{mismatches.length}" if (checked % 100_000).zero?
    after = hits.last.fetch('sort')
  end
  puts JSON.generate(checked: checked, mismatches: mismatches.length, examples: mismatches.first(5))
  abort 'preserved series mismatch' unless mismatches.empty?
when 'count'
  puts JSON.pretty_generate(es('get', "#{index}/_count"))
else
  abort 'usage: server-update.rb COMMAND PHYSICAL_INDEX [FILES|SOURCE_INDEX|EXPECTED_COUNT]'
end
