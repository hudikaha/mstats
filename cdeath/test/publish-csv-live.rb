#!/usr/bin/env ruby
# frozen_string_literal: true
require_relative '../bin/publish-csv'

root = File.realpath(ARGV.fetch(0))
publisher = MstatsPublisher.new(root)
config = JSON.parse(File.read(File.join(root, 'state/update-config.json')))
index = config.fetch('index')
abort 'live probe requires an inactive copy' if publisher.es('get', '_alias/mstats').key?(index)
id = 'jpn_2099_death__allcause__probe_both'
abort 'probe ID already exists' if publisher.es('post', "#{index}/_mget", ids: [id]).fetch('docs').first['found']
before = publisher.es('get', "#{index}/_count").fetch('count')
headers = %w[id loc area areaj date year category dcode type sex age_all src_url]
paths = [1, 2, 3].map { |n| File.join(root, 'data', ".publisher-probe-#{n}.csv") }
begin
  paths.each_with_index do |path, n|
    CSV.open(path, 'w') do |out|
      out << headers
      out << [id, 'jpn', 'Japan', '日本', '2099-01-01', '2099', 'death', 'allcause', 'probe', 'both', n + 1, '["https://www.e-stat.go.jp/"]'] unless n == 2
    end
  end
  added = publisher.apply_file(index, paths[0], nil)
  updated = publisher.apply_file(index, paths[1], paths[0])
  removed = publisher.apply_file(index, paths[2], paths[1])
  raise 'addition not verified' unless added[:added] == 1 && added[:updated] == 0
  raise 'correction not verified' unless updated[:updated] == 1 && updated[:added] == 0
  raise 'withdrawal not verified' unless removed[:removed] == 1
  raise 'copy count changed' unless publisher.es('get', "#{index}/_count").fetch('count') == before
  report = {index: index, result: 'ok', added: added, corrected: updated, withdrawn: removed, count: before}
  File.write(File.join(root, 'state/publisher-probe-20261207.json'), JSON.pretty_generate(report) + "\n")
  puts JSON.generate(report)
ensure
  publisher.bulk([{delete: {_index: index, _id: id}}])
  publisher.es('post', "#{index}/_refresh")
  paths.each { |path| File.unlink(path) if File.exist?(path) }
end
