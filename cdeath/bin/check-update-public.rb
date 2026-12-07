#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require 'net/http'

index, count, controls = ARGV
abort 'usage: check-update-public.rb INDEX EXPECTED_COUNT CONTROLS.json' unless controls

# 認証不要の公開APIで、aliasの切替先と原資料の独立照合値を検査する。
# Check the public alias target and independent source controls without credentials.
def public_get(path)
  uri = URI("https://medicalfacts.info/elastic/mstats/#{path}")
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 30) { |http| http.get(uri.request_uri) }
  abort "public API HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
  JSON.parse(response.body)
end

abort 'public total differs' unless public_get('_count').fetch('count') == Integer(count)
JSON.parse(File.read(controls)).each do |control|
  record = public_get("_doc/#{control.fetch('id')}")
  abort "wrong public index: #{control['id']}" unless record['_index'] == index
  control.fetch('expect').each do |key, value|
    abort "wrong public value: #{control['id']} #{key}" unless record.fetch('_source')[key] == value
  end
  puts "public control=#{control.fetch('id')} index=#{index} ok"
end
puts "public count=#{count} verification=ok"
