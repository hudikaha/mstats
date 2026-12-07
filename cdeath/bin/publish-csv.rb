#!/usr/bin/env ruby
# frozen_string_literal: true

require 'csv'
require 'json'
require 'digest'
require 'date'
require 'time'
require 'net/http'
require 'fileutils'
require 'set'

class MstatsPublisher
  def initialize(root, client: nil)
    @root = File.realpath(root)
    @client = client
    unless client
      @user, @password = File.read(File.expand_path('~/.config/mstats/espass.txt')).strip.split(':', 2)
    end
  end

  # 認証値はHTTP内部だけで扱い、command lineとlogに出さない。
  # Keep credentials inside HTTP requests, outside command lines and logs.
  def es(method, path, body = nil)
    return @client.call(method, path, body) if @client
    uri = URI("http://127.0.0.1:9200/#{path}")
    request = Net::HTTP.const_get(method.capitalize).new(uri)
    request.basic_auth(@user, @password)
    if body
      request['Content-Type'] = body.is_a?(String) ? 'application/x-ndjson' : 'application/json'
      request.body = body.is_a?(String) ? body : JSON.generate(body)
    end
    response = Net::HTTP.start(uri.host, uri.port, open_timeout: 15, read_timeout: 300) { |h| h.request(request) }
    raise "ES #{method} #{path}: HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body)
  end

  def save(path, data)
    File.write("#{path}.tmp", JSON.pretty_generate(data) + "\n")
    File.rename("#{path}.tmp", path)
  end

  def checked_path(path)
    real = File.realpath(path)
    raise 'CSV outside data directory' unless real.start_with?(File.join(@root, 'data') + '/')
    real
  end

  def series(path)
    File.basename(path)[/\A(.+)-\d{8}-\d{6}\.csv\z/, 1] || raise('timestamped CSV required')
  end

  # CSVと既存Logstashの数値・欠測・出典表現を揃え、完全documentとして置換する。
  # Normalize CSV like existing Logstash and replace complete documents.
  def document(row)
    result = row.to_h.each_with_object({}) do |(key, value), out|
      next if value.nil? || value == ''
      out[key] = if key.start_with?('age_')
                   Float(value).round(2)
                 elsif %w[year month week].include?(key)
                   Integer(value, 10)
                 elsif key == 'src_url'
                   JSON.parse(value)
                 else
                   value
                 end
    end
    result['@timestamp'] = "#{result.fetch('date')}T00:00:00.000Z"
    result
  end

  def comparable(row)
    row.each_with_object({}) do |(key, value), out|
      next if value.nil? || value == '' || key == '@timestamp'
      out[key] = key.start_with?('age_') ? Float(value).round(2) : value
    end
  end

  def bulk(lines)
    return [] if lines.empty?
    result = es('post', '_bulk', lines.map { |line| JSON.generate(line) }.join("\n") + "\n")
    raise 'bulk update failed' if result['errors']
    result.fetch('items')
  end

  # 変更された行だけindexし、旧CSVから消えたIDだけ削除する。公開indexの全削除はしない。
  # Index changed rows and delete only IDs withdrawn from the preceding CSV.
  def apply_file(index, path, previous_path, retain_files: [])
    before = es('get', "#{index}/_count").fetch('count')
    old_ids = Set.new
    if previous_path
      File.foreach(checked_path(previous_path)).with_index do |line, number|
        old_ids << line.split(',', 2).first unless number.zero?
      end
    end
    stats = {checked: 0, updated: 0, added: 0, removed: 0}
    batch = []
    flush = lambda do
      next if batch.empty?
      docs = es('post', "#{index}/_mget", ids: batch.map { |row| row.fetch('id') }).fetch('docs')
      changed = batch.zip(docs).reject { |row, doc| doc['found'] && comparable(row) == comparable(doc.fetch('_source')) }
      lines = []
      changed.each do |row, doc|
        stats[:added] += 1 unless doc['found']
        stats[:updated] += 1 if doc['found']
        lines << {index: {_index: index, _id: row.fetch('id')}} << row
      end
      bulk(lines)
      unless changed.empty?
        actual = es('post', "#{index}/_mget", ids: changed.map { |row, _| row.fetch('id') }).fetch('docs')
        changed.zip(actual).each do |(row, _), doc|
          raise "readback mismatch: #{row['id']}" unless doc['found'] && comparable(row) == comparable(doc.fetch('_source'))
        end
      end
      stats[:checked] += batch.length
      puts "checked=#{stats[:checked]} updated=#{stats[:updated]} added=#{stats[:added]}" if (stats[:checked] % 100_000).zero?
      batch.clear
    end
    CSV.foreach(checked_path(path), headers: true) do |row|
      doc = document(row)
      old_ids.delete(doc.fetch('id'))
      batch << doc
      flush.call if batch.length >= 500
    end
    flush.call
    # 人口CSV間などで所属が移ったIDは、新しい別CSVに残っていれば削除しない。
    # Preserve IDs transferred between CSV series when another current CSV still owns them.
    unless old_ids.empty?
      retain_files.each do |other|
        File.foreach(checked_path(other)).with_index do |line, number|
          old_ids.delete(line.split(',', 2).first) unless number.zero?
        end
      end
    end
    old_ids.each_slice(500) do |ids|
      items = bulk(ids.map { |id| {delete: {_index: index, _id: id}} })
      stats[:removed] += items.count { |item| item.dig('delete', 'status') == 200 }
      docs = es('post', "#{index}/_mget?_source=false", ids: ids).fetch('docs')
      raise 'withdrawn IDs remain' if docs.any? { |doc| doc['found'] }
    end
    es('post', "#{index}/_refresh")
    expected = before + stats[:added] - stats[:removed]
    raise 'updated index count mismatch' unless es('get', "#{index}/_count").fetch('count') == expected
    stats
  end

  def seed(index, start_date)
    raise 'dated index required' unless index.match?(/\Amstats\d{8}\z/)
    Date.iso8601(start_date)
    raise 'update config already exists' if File.exist?(File.join(@root, 'state/update-config.json'))
    aliases = es('get', '_alias/mstats')
    raise 'one source index required' unless aliases.length == 1 && !aliases.key?(index)
    source = aliases.keys.first
    raise 'copy count mismatch' unless es('get', "#{source}/_count")['count'] == es('get', "#{index}/_count")['count']
    ready = JSON.parse(File.read(File.join(@root, 'state/ready.json')))
    files = ready.fetch('files').to_h do |path|
      [series(path), {path: checked_path(path), sha256: Digest::SHA256.file(path).hexdigest}]
    end
    save(File.join(@root, 'state/published-csv.json'), {index: index, files: files, pending_catalog: false})
    save(File.join(@root, 'state/update-config.json'), {index: index, start_date: start_date, source: source})
    puts JSON.generate(index: index, start_date: start_date, source: source, baseline_files: files.length)
  end

  def run(today: Date.today, activate_only: false, check_only: false)
    config = JSON.parse(File.read(File.join(@root, 'state/update-config.json')))
    index = config.fetch('index')
    raise 'invalid fixed index' unless index.match?(/\Amstats\d{8}\z/)
    return {status: 'not_started', start_date: config.fetch('start_date')} if today < Date.iso8601(config.fetch('start_date'))
    aliases = es('get', '_alias/mstats')
    raise 'unexpected public alias target' unless aliases.length == 1 && [index, config.fetch('source')].include?(aliases.keys.first)
    state_path = File.join(@root, 'state/published-csv.json')
    state = JSON.parse(File.read(state_path))
    raise 'publication state index mismatch' unless state.fetch('index') == index
    ready = JSON.parse(File.read(File.join(@root, 'state/ready.json')))
    candidates = ready.fetch('files').map do |path|
      name = series(path)
      raise 'unknown CSV series' unless state.fetch('files').key?(name)
      [name, checked_path(path), Digest::SHA256.file(path).hexdigest]
    end
    changed = candidates.reject { |name, _, sha| state.fetch('files').fetch(name).fetch('sha256') == sha }
    return {status: 'checked', index: index, changed_files: changed.map(&:first)} if check_only
    switched = !aliases.key?(index)
    if switched
      raise 'activation copy count mismatch' unless es('get', "#{index}/_count")['count'] == es('get', "#{config.fetch('source')}/_count")['count']
      es('post', '_aliases', actions: [{remove: {index: config.fetch('source'), alias: 'mstats'}}, {add: {index: index, alias: 'mstats'}}])
      raise 'alias activation failed' unless es('get', '_alias/mstats').keys == [index]
    end
    return {status: switched ? 'activated' : 'active', index: index} if activate_only
    summary = {status: 'unchanged', index: index, files: {}, completed_at: Time.now.iso8601}
    changed.each do |name, path, sha|
      state['pending_catalog'] = true
      save(state_path, state)
      retain = candidates.reject { |other, _, _| other == name }.map { |_, other, _| other }
      summary[:files][name] = apply_file(index, path, state.fetch('files').fetch(name).fetch('path'), retain_files: retain)
      state['files'][name] = {path: path, sha256: sha}
      state['pending_catalog'] = true
      save(state_path, state)
    end
    if state['pending_catalog']
      rebuild_catalog
      state['pending_catalog'] = false
      save(state_path, state)
    end
    effective = summary[:files].values.any? { |stats| stats.values_at(:updated, :added, :removed).sum.positive? }
    summary[:status] = effective ? 'updated' : (changed.empty? ? 'unchanged' : 'csv_only')
    save(File.join(@root, 'state/publish-status.json'), summary)
    File.open(File.join(@root, 'logs/index-updates.jsonl'), 'a') { |log| log.puts(JSON.generate(summary)) } if effective
    unless ready['publication'] == 'applied' && ready['index'] == index
      ready.merge!('publication' => 'applied', 'index' => index, 'published_at' => Time.now.iso8601,
                   'note' => 'CSV data applied to the configured fixed index.')
      save(File.join(@root, 'state/ready.json'), ready)
    end
    summary
  end

  # 更新後のESからcatalogを再生成し、正式alias用のfileをatomicに反映する。
  # Rebuild the catalog from updated ES and atomically install the public-alias file.
  def rebuild_catalog
    cache = File.join(@root, 'state/publish-catalog')
    FileUtils.mkdir_p(cache)
    page = '/home/magician/fujikawa/covid19/morttr.rb'
    raise 'catalog rebuild failed' unless system({'REQUEST_METHOD' => 'GET'}, 'ruby', page,
      '--index', 'mstats', '--cache-dir', cache, '--rebuild-catalog')
    source = File.join(cache, 'catalog.json')
    public_path = '/var/cache/medicalfacts/mortyear/catalog.json'
    raise 'catalog install failed' unless system('sudo', '-n', 'install', '-m', '644', '-o', 'www-data', '-g', 'www-data', source, "#{public_path}.next")
    raise 'catalog replacement failed' unless system('sudo', '-n', 'mv', "#{public_path}.next", public_path)
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  command, root, *args = ARGV
  abort 'usage: publish-csv.rb seed|run|activate|check DATA_ROOT [INDEX START_DATE]' unless root
  publisher = MstatsPublisher.new(root)
  File.open(File.join(root, 'state/publish.lock'), File::RDWR | File::CREAT, 0o600) do |lock|
    lock.flock(File::LOCK_EX)
    result = case command
             when 'seed' then publisher.seed(*args)
             when 'run' then publisher.run
             when 'activate' then publisher.run(activate_only: true)
             when 'check' then publisher.run(check_only: true)
             else abort 'unknown command'
             end
    puts JSON.generate(result) if result
  end
end
