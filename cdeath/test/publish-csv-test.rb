require 'minitest/autorun'
require 'tmpdir'
require_relative '../bin/publish-csv'

class PublisherTest < Minitest::Test
  class FakeES
    attr_reader :docs, :calls
    def initialize
      @docs = {}
      @calls = []
      @alias = 'mstats20261207'
    end
    def call(method, path, body)
      @calls << [method, path]
      return {@alias => {'aliases' => {'mstats' => {}}}} if path == '_alias/mstats'
      if path == '_aliases'
        @alias = body[:actions].last[:add][:index]
        return {'acknowledged' => true}
      end
      return {'count' => @docs.length} if path.end_with?('/_count')
      return {} if path.end_with?('/_refresh')
      if path.include?('/_mget')
        return {'docs' => body[:ids].map { |id| {'_id' => id, 'found' => @docs.key?(id), '_source' => @docs[id]} }}
      end
      if path == '_bulk'
        lines = body.lines.map { |line| JSON.parse(line) }
        items = []
        until lines.empty?
          action = lines.shift
          if action['index']
            @docs[action['index']['_id']] = lines.shift
            items << {'index' => {'status' => 200}}
          else
            removed = @docs.delete(action['delete']['_id'])
            items << {'delete' => {'status' => removed ? 200 : 404}}
          end
        end
        return {'errors' => false, 'items' => items}
      end
      raise "unexpected request #{method} #{path}"
    end
  end

  class Publisher < MstatsPublisher
    attr_reader :catalog_runs
    def rebuild_catalog
      @catalog_runs = (@catalog_runs || 0) + 1
    end
  end

  def setup
    @root = Dir.mktmpdir
    %w[data state logs].each { |dir| Dir.mkdir(File.join(@root, dir)) }
    @es = FakeES.new
    @publisher = Publisher.new(@root, client: @es.method(:call))
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def csv(name, rows)
    path = File.join(@root, 'data', name)
    CSV.open(path, 'w') do |out|
      out << %w[id loc date year category sex rate age_all src_url]
      rows.each { |id, value| out << [id, 'jpn', '2025-01-01', '2025', 'death', 'both', nil, value, '["https://www.e-stat.go.jp/"]'] }
    end
    path
  end

  def test_changed_rows_replaced_added_and_withdrawn_without_deleting_unchanged
    old = csv('stmf-weekly-20261207-000001.csv', [['same', 10], ['changed', 20], ['withdrawn', 30]])
    CSV.foreach(old, headers: true) { |row| @es.docs[row['id']] = @publisher.document(row) }
    @es.docs['same']['dname'] = nil
    new_path = csv('stmf-weekly-20261208-000001.csv', [['same', 10], ['changed', 21], ['added', 40]])
    stats = @publisher.apply_file('mstats20261208', new_path, old)
    assert_equal({checked: 3, updated: 1, added: 1, removed: 1}, stats)
    assert_equal 21.0, @es.docs['changed']['age_all']
    refute @es.docs.key?('withdrawn')
    calls = @es.calls.count { |_, path| path == '_bulk' }
    stats = @publisher.apply_file('mstats20261208', new_path, old)
    assert_equal 0, stats.values_at(:updated, :added, :removed).sum
    # 既に消えたIDのdeleteは再試行しても404として安全に扱う。
    assert_equal calls + 1, @es.calls.count { |_, path| path == '_bulk' }
  end

  def test_start_date_gate_and_fixed_index_are_reused
    path = csv('stmf-weekly-20261207-000001.csv', [['same', 10]])
    @es.docs['same'] = @publisher.document(CSV.read(path, headers: true).first)
    File.write(File.join(@root, 'state/ready.json'), JSON.generate(files: [path]))
    @publisher.seed('mstats20261208', '2026-12-08')
    assert_equal 'not_started', @publisher.run(today: Date.new(2026, 12, 7))[:status]
    refute @es.calls.any? { |_, name| name == '_aliases' }
    assert_equal 'unchanged', @publisher.run(today: Date.new(2026, 12, 8))[:status]
    assert_equal 'unchanged', @publisher.run(today: Date.new(2026, 12, 9))[:status]
    assert_equal 1, @es.calls.count { |_, name| name == '_aliases' }
    refute @es.calls.any? { |method, name| method == 'put' || name.include?('_reindex') || name == '_bulk' }
    refute File.exist?(File.join(@root, 'logs/index-updates.jsonl'))
  end

  def test_hash_change_with_identical_values_does_not_count_as_index_update
    old = csv('stmf-weekly-20261207-000001.csv', [['same', 10]])
    @es.docs['same'] = @publisher.document(CSV.read(old, headers: true).first)
    ready = File.join(@root, 'state/ready.json')
    File.write(ready, JSON.generate(files: [old]))
    @publisher.seed('mstats20261208', '2026-12-08')
    new_path = csv('stmf-weekly-20261208-000001.csv', [['same', '10.00']])
    File.write(ready, JSON.generate(files: [new_path]))
    result = @publisher.run(today: Date.new(2026, 12, 8))
    assert_equal 'csv_only', result[:status]
    refute @es.calls.any? { |_, name| name == '_bulk' }
    refute File.exist?(File.join(@root, 'logs/index-updates.jsonl'))
  end

  def test_id_moved_to_another_current_csv_is_not_deleted
    old = csv('jp-pop-cfm-legacy-20261207-000001.csv', [['moved', 10], ['stable', 20]])
    CSV.foreach(old, headers: true) { |row| @es.docs[row['id']] = @publisher.document(row) }
    current = csv('jp-pop-cfm-legacy-20261208-000001.csv', [['stable', 20]])
    other = csv('jp-pop-20261208-000001.csv', [['moved', 10]])
    stats = @publisher.apply_file('mstats20261208', current, old, retain_files: [other])
    assert_equal 0, stats[:removed]
    assert @es.docs.key?('moved')
  end
end
