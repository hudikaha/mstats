#!/usr/bin/env ruby
# frozen_string_literal: true
require 'json'
require 'digest'

abort 'usage: check-fetch-baseline.rb DATA_ROOT BASELINE.json' unless ARGV.length == 2
root = File.expand_path(ARGV[0])
ready = JSON.parse(File.read(File.join(root, 'state/ready.json')))
baseline = JSON.parse(File.read(ARGV[1]))

# Linux再生成の結果を、既に公開・照合済みのCSVと全byteで比較する。
# Compare Linux regeneration byte-for-byte with previously published and verified CSVs.
baseline.fetch('series').each do |expected|
  prefix = expected.fetch('prefix')
  files = ready.fetch('files').select { |p| File.basename(p).match?(/\A#{Regexp.escape(prefix)}-\d{8}-\d{6}\.csv\z/) }
  abort "missing or ambiguous CSV: #{prefix}" unless files.length == 1
  path = File.realpath(files.first)
  abort 'CSV outside data directory' unless path.start_with?(File.join(root, 'data') + '/')
  abort "baseline mismatch: #{prefix}" unless Digest::SHA256.file(path).hexdigest == expected.fetch('sha256')
  puts "baseline=ok #{prefix} rows=#{expected.fetch('rows')}"
end
puts "baseline=ok files=#{baseline.fetch('series').length}"
