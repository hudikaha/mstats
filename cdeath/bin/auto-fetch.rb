#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require 'digest'
require 'fileutils'
require 'time'
require 'tmpdir'
require_relative '../import/fetch-estat'

$stdout.sync = true
abort 'usage: auto-fetch.rb DATA_ROOT [--rebuild]' unless (1..2).cover?(ARGV.length)
root = File.expand_path(ARGV[0])
rebuild = ARGV[1] == '--rebuild'
abort 'unknown option' if ARGV[1] && !rebuild
source = File.join(root, 'source')
state = File.join(root, 'state')
FileUtils.mkdir_p([state, File.join(source, 'tmp'), File.join(root, 'logs'), File.join(root, 'tmp')])
# /tmpがRAM上にあるserverでも、一時CSVは実diskへ保存する。
# Keep temporary CSVs on disk even when the server mounts /tmp as tmpfs.
ENV['TMPDIR'] = File.join(root, 'tmp')

# timerと手動起動を同じlockで直列化し、完了状態はatomicに保存する。
# Serialize timer/manual runs with one lock and write completion state atomically.
def save_json(path, value)
  File.write("#{path}.tmp", JSON.pretty_generate(value) + "\n")
  File.rename("#{path}.tmp", path)
end

def fingerprints(source)
  %w[popjp causejp causejp-cfm causejp-cfm-yearly popjp-cfm-legacy popjp-revised infantjp stmf].to_h do |name|
    paths = if name == 'stmf'
              [File.join(source, name, 'stmf.csv')]
            else
              Dir[File.join(source, name, '*')].select { |p| File.file?(p) }.sort
            end
    raise "source files missing: #{name}" if paths.empty?
    [name, Digest::SHA256.hexdigest(paths.map { |p| [File.basename(p), Digest::SHA256.file(p).hexdigest].join(':') }.join("\n"))]
  end
end

def make_stage(root, target)
  puts "conversion: #{target}"
  directory = File.expand_path('..', __dir__)
  raise "conversion failed: #{target}" unless system('make', '-C', directory, target,
    "DATA_DIR=#{root}/data", "STATE_DIR=#{root}/state/make")
end

File.open(File.join(state, 'fetch.lock'), File::RDWR | File::CREAT, 0o600) do |lock|
  unless lock.flock(File::LOCK_EX | File::LOCK_NB)
    puts 'another fetch is running; skipped'
    exit 0
  end
  status_path = File.join(state, 'fetch-status.json')
  status = {started_at: Time.now.iso8601, status: 'running', sources: {}, errors: {}}
  save_json(status_path, status)
  begin
    %w[pop death].each do |kind|
      status[:phase] = "fetch:#{kind}"
      save_json(status_path, status)
      begin
        status[:sources][kind] = EstatFetch.run(kind, source)
      rescue StandardError => e
        status[:errors][kind] = e.message
      end
      save_json(status_path, status)
    end
    begin
      status[:phase] = 'fetch:hmd'
      save_json(status_path, status)
      directory = File.join(source, 'stmf')
      current = File.join(directory, 'stmf.csv')
      download = File.join(directory, "stmf-#{Time.now.strftime('%Y%m%d-%H%M%S')}.csv")
      raise 'HMD download failed; check private log and authentication' unless system('ruby', File.expand_path('../import/fetch-stmf.rb', __dir__), download)
      changed = !File.exist?(current) || Digest::SHA256.file(current).hexdigest != Digest::SHA256.file(download).hexdigest
      if changed
        temporary_link = "#{current}.next"
        File.symlink(File.basename(download), temporary_link)
        File.rename(temporary_link, current)
      else
        File.unlink(download)
      end
      status[:sources][:hmd] = {changed: changed, latest_file: File.basename(File.realpath(current))}
    rescue StandardError => e
      status[:errors][:hmd] = e.message
    end
    raise 'one or more source downloads failed' unless status[:errors].empty?
    current = fingerprints(source)
    converted_path = File.join(state, 'converted-sources.json')
    previous = File.file?(converted_path) ? JSON.parse(File.read(converted_path)) : {}
    changed = current.keys.select { |key| rebuild || current[key] != previous[key] }
    japan_changed = (changed - ['stmf']).any?
    if japan_changed
      # 確定値を優先する週次を最後に生成する。各stageは順番に実行する。
      # Generate confirmed-priority weekly data last; never parallelize these stages.
      %w[monthly-csv confirmed-csv jp-yearly-csv jp-infant-yearly-csv].each do |target|
        status[:phase] = "convert:#{target}"
        save_json(status_path, status)
        make_stage(root, target)
      end
    end
    if changed.include?('stmf')
      status[:phase] = 'convert:stmf-csv'
      save_json(status_path, status)
      make_stage(root, 'stmf-csv')
    end
    prefixes = %w[jp-pop jp-pop-cfm-legacy jp-dcause jp-dcause-cfm jp-dcause-weekly jp-yearly jp-yearly-cfm jp-infant-yearly stmf-weekly]
    files = prefixes.map do |prefix|
      paths = Dir[File.join(root, 'data', "#{prefix}-*.csv")].select { |p| File.basename(p).match?(/\A#{Regexp.escape(prefix)}-\d{8}-\d{6}\.csv\z/) }
      raise "converted CSV missing: #{prefix}" if paths.empty?
      paths.max_by { |p| File.mtime(p) }
    end
    # 公開統計の完成CSVだけを、別UIDのLogstashからも読める権限へ揃える。
    # Make completed public-statistics CSVs readable by Logstash's separate container UID.
    files.each do |path|
      raise 'canonical CSV outside data directory' unless File.realpath(path).start_with?(File.join(root, 'data') + '/')
      File.chmod(0o644, path) unless (File.stat(path).mode & 0o777) == 0o644
    end
    ready = {completed_at: Time.now.iso8601, changed_sources: changed, files: files,
             publication: 'not_applied', note: 'Use dated-index import, verification and alias activation for publication.'}
    save_json(File.join(state, 'ready.json'), ready) unless changed.empty?
    save_json(converted_path, current)
    status.merge!(status: changed.empty? ? 'unchanged' : 'ready', phase: 'complete', changed_sources: changed,
                  completed_at: Time.now.iso8601, latest_csvs: files)
    save_json(status_path, status)
    puts JSON.generate(status)
  rescue Exception => e
    # 中断・変換失敗も状態に残し、成功fingerprintを進めない。
    # Retain interrupted/failed status without advancing successful fingerprints.
    status.merge!(status: 'failed', completed_at: Time.now.iso8601, failure: e.message)
    save_json(status_path, status)
    warn JSON.generate(status)
    exit 1
  end
end
