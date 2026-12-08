#!/usr/bin/env ruby
# Deploys the committed HEAD to a Heroku app through the Build API, without `git push`.
# Use it when `git push heroku` cannot work, for example in a SHA-256 repository:
# Heroku's git server accepts only SHA-1 repositories.
#
#   ruby deploy_source.rb [--app NAME] [--ref HEAD]
#
# Without --app, the app comes from the `heroku` git remote (https://git.heroku.com/NAME.git
# or git@heroku.com:NAME.git). Uncommitted changes are not deployed; the script warns about them.
#
# Exit status: 0 the build succeeded, 1 the build failed, 2 the build could not start.
# HEROKU_API_URL overrides the API base (default https://api.heroku.com). Tests point it at a fake server.
# Needs Ruby 4 or newer, and nothing outside its standard library.

require "json"
require "net/http"
require "open3"
require "optparse"
require "tempfile"
require "uri"

class DeployError < StandardError; end

class SourceDeploy
  API = URI(ENV.fetch("HEROKU_API_URL", "https://api.heroku.com"))

  def self.app_from_heroku_remote
    url, _err, status = Open3.capture3("git", "remote", "get-url", "heroku")
    url[%r{\A(?:https://git\.heroku\.com/|git@heroku\.com:)([^/\s]+?)(?:\.git)?\s*\z}, 1] if status.success?
  end

  def initialize(app:, ref:)
    @app = app
    @ref = ref
  end

  def run
    warn "warning: uncommitted changes are not deployed" unless git("status", "--porcelain").empty?
    commit = git("rev-parse", "#{@ref}^{commit}").strip
    Tempfile.create([ "source", ".tar.gz" ]) do |archive|
      git("archive", "--format=tar.gz", "--output=#{archive.path}", commit)
      blob = api(:post, "/sources")["source_blob"]
      upload(blob.fetch("put_url"), archive.path)
      build = api(:post, "/apps/#{@app}/builds", "source_blob" => { "url" => blob.fetch("get_url"), "version" => commit })
      puts "build #{build['id']} started for #{commit}"
      stream(build["output_stream_url"])
      finish(wait_for(build["id"]))
    end
  end

  private

  def finish(build)
    status = build["status"]
    release = build.dig("release", "id")
    puts "build #{build['id']} #{status}#{release ? ", release #{release}" : ''}"
    status == "succeeded" ? 0 : 1
  end

  def wait_for(build_id)
    loop do
      build = api(:get, "/apps/#{@app}/builds/#{build_id}")
      return build unless build["status"] == "pending"

      sleep 3
    end
  end

  # The stream ends when the build finishes. A dropped stream is fine: wait_for reads the result.
  def stream(url)
    return unless url

    uri = URI(url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", read_timeout: 900) do |http|
      http.request(Net::HTTP::Get.new(uri)) { |response| response.read_body { |chunk| $stdout.write(chunk) } }
    end
  rescue IOError, SystemCallError, Net::ReadTimeout => e
    warn "build output stream ended early: #{e.class}"
  end

  # The signed URL rejects any Content-Type, and Net::HTTP adds one unless the header is present.
  def upload(put_url, path)
    uri = URI(put_url)
    request = Net::HTTP::Put.new(uri, "Content-Type" => "")
    request.body = File.binread(path)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") { |http| http.request(request) }
    raise DeployError, "source upload failed: HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
  end

  def api(verb, path, body = nil)
    request = (verb == :post ? Net::HTTP::Post : Net::HTTP::Get).new(API + path)
    request["Accept"] = "application/vnd.heroku+json; version=3"
    request["Authorization"] = "Bearer #{token}"
    request["Content-Type"] = "application/json"
    request.body = JSON.generate(body) if body
    response = Net::HTTP.start(API.host, API.port, use_ssl: API.scheme == "https") { |http| http.request(request) }
    return JSON.parse(response.body) if response.is_a?(Net::HTTPSuccess)

    message = (JSON.parse(response.body)["message"] rescue response.body.to_s[0, 200])
    raise DeployError, "#{verb.upcase} #{path}: HTTP #{response.code}: #{message}"
  end

  def token
    @token ||= begin
      out, _err, status = Open3.capture3("heroku", "auth:token")
      raise DeployError, "`heroku auth:token` failed; run `heroku login`" unless status.success? && !out.strip.empty?

      out.strip
    end
  end

  def git(*args)
    out, err, status = Open3.capture3("git", *args)
    raise DeployError, "git #{args.first} failed: #{err.strip}" unless status.success?

    out
  end
end

options = { ref: "HEAD" }
parser = OptionParser.new do |o|
  o.banner = "Usage: ruby #{File.basename($PROGRAM_NAME)} [--app NAME] [--ref HEAD]"
  o.on("--app NAME", "Heroku app name (default: the `heroku` git remote)")
  o.on("--ref REF", "commit to deploy (default HEAD)")
end
begin
  parser.parse!(into: options)
rescue OptionParser::ParseError => e
  warn e.message, parser.help
  exit 2
end
begin
  app = options[:app] || SourceDeploy.app_from_heroku_remote
  unless app
    warn parser.help
    exit 2
  end
  exit SourceDeploy.new(app: app, ref: options[:ref]).run
rescue DeployError, Errno::ENOENT => e
  warn "deploy failed to start: #{e.message}"
  exit 2
end
