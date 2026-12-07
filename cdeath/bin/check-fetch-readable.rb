#!/usr/bin/env ruby
# frozen_string_literal: true
require 'json'

root = File.expand_path(ARGV.fetch(0))
files = JSON.parse(File.read(File.join(root, 'state/ready.json'))).fetch('files')
paths = files.map do |path|
  abort 'CSV outside data directory' unless File.realpath(path).start_with?(File.join(root, 'data') + '/')
  "/data/#{File.basename(path)}"
end

# 投入は行わず、実際のimage・UIDでCSV headerだけを読み取る。
# Read only CSV headers with the actual image/UID, without importing records.
script = <<~'SH'
  count=0
  for path in "$@"; do
    IFS= read -r header < "$path" || exit 1
    case "$header" in id,*) ;; *) exit 1 ;; esac
    count=$((count + 1))
  done
  printf 'container_uid=%s readable_csvs=%s\n' "$(id -u)" "$count"
SH
args = ['sudo', '-n', 'docker', 'run', '--rm', '--network', 'none', '--entrypoint', '/bin/sh',
        '--mount', "type=bind,src=#{root}/data,dst=/data,readonly",
        'docker.elastic.co/logstash/logstash:7.14.0', '-c', script, 'read-check', *paths]
abort 'import-container readability check failed' unless system(*args)
