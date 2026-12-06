#!/usr/bin/env ruby
# Checks that a Heroku app runs the commit you pushed and answers HTTP requests.
#
#   ruby verify.rb --app NAME [--path /up] [--expect TEXT] [--commit SHA] [--timeout 180]
#
# Exit status: 0 live, 1 a check failed, 2 a check could not run.
# Runs on Ruby 2.6 and newer with the standard library only, so macOS system Ruby works.

require "json"
require "net/http"
require "open3"
require "openssl"
require "optparse"
require "time"
require "timeout"
require "uri"

Check = Struct.new(:status, :name, :evidence)

class HerokuError < StandardError; end

class Verifier
  LOG_PROBLEM = /at=error code=H\d+|Error R\d+|State changed from \w+ to crashed/

  def initialize(options)
    @app = options.fetch(:app)
    @path = options.fetch(:path)
    @expect = options[:expect]
    @commit = options[:commit] || git_head
    @interval = options.fetch(:interval)
    @deadline = monotonic + options.fetch(:timeout)
    @releases = []
  end

  def run
    url = guarded("app") { heroku_json("apps:info").fetch("app").fetch("web_url") }
    return [url] if url.is_a?(Check)

    [
      guarded("release") { release_check },
      guarded("commit") { commit_check },
      guarded("dynos") { dyno_check },
      guarded("http") { http_check(url) },
      guarded("logs") { log_check },
    ]
  end

  private

  def guarded(name)
    yield
  rescue HerokuError => e
    Check.new(:inconclusive, name, e.message)
  end

  def release_check
    poll do
      @releases = heroku_json("releases").sort_by { |r| -r["version"].to_i }
      current = @releases.first
      next [true, Check.new(:fail, "release", "the app has no releases; push the code first")] unless current

      label = "v#{current['version']} #{current['status']} (#{current['description']})"
      case current["status"]
      when "succeeded" then [true, Check.new(:pass, "release", label)]
      when "pending" then [false, Check.new(:fail, "release", "#{label}, still pending at timeout")]
      else [true, Check.new(:fail, "release", "#{label}; read `heroku releases:output #{current['version']} -a #{@app}`")]
      end
    end
  end

  # Config changes and add-ons create releases too, so walk back to the newest deploy.
  # Failed releases never ran, so skip them.
  def commit_check
    return Check.new(:inconclusive, "commit", "no --commit given and no git HEAD in this directory") unless @commit

    @releases.select { |release| release["status"] == "succeeded" }.each do |release|
      description = release["description"].to_s
      if (deployed = description[/\ADeploy ([0-9a-f]{7,64})\b/, 1])
        same = @commit.start_with?(deployed) || deployed.start_with?(@commit)
        evidence = "v#{release['version']} runs #{deployed}"
        return same ? Check.new(:pass, "commit", evidence) : Check.new(:fail, "commit", "#{evidence}, expected #{@commit[0, 7]}; push again")
      elsif description.start_with?("Rollback")
        return Check.new(:fail, "commit", "v#{release['version']} is a rollback: #{description}")
      end
    end
    Check.new(:inconclusive, "commit", "no release names the commit it deployed")
  end

  def dyno_check
    poll do
      web = heroku_json("ps").select { |dyno| dyno["type"] == "web" }
      states = web.map { |dyno| "#{dyno['name']} #{dyno['state']}" }.join(", ")
      if web.empty?
        [true, Check.new(:fail, "dynos", "no web dynos; run `heroku ps:scale web=1 -a #{@app}`")]
      elsif web.any? { |dyno| dyno["state"] == "crashed" }
        [true, Check.new(:fail, "dynos", "#{states}; read `heroku logs -a #{@app} -n 300`")]
      elsif web.all? { |dyno| %w[up idle].include?(dyno["state"]) }
        [true, Check.new(:pass, "dynos", states)]
      else
        [false, Check.new(:fail, "dynos", "#{states} at timeout")]
      end
    end
  end

  # 5xx and connection errors are retried: the router answers 503 while a dyno boots.
  def http_check(url)
    target = URI.join(url, @path)
    poll do
      begin
        response, final = fetch(target, 5)
        code = response.code.to_i
        label = "GET #{final} -> #{code}"
        if code.between?(200, 299) && @expect && !response.body.to_s.include?(@expect)
          [true, Check.new(:fail, "http", "#{label}, body lacks #{@expect.inspect}")]
        elsif code.between?(200, 299)
          [true, Check.new(:pass, "http", label)]
        else
          [code < 500, Check.new(:fail, "http", label)]
        end
      rescue SystemCallError, SocketError, Timeout::Error, OpenSSL::SSL::SSLError, Net::HTTPBadResponse => e
        [false, Check.new(:fail, "http", "GET #{target}: #{e.class}: #{e.message}")]
      end
    end
  end

  # Router errors and crashes since the current release. A warning, because the HTTP
  # check decides liveness and old dynos can log errors while they restart.
  def log_check
    since = @releases.first && @releases.first["created_at"] && Time.iso8601(@releases.first["created_at"])
    return Check.new(:inconclusive, "logs", "no release time to read logs from") unless since

    problems = recent_logs.lines.select do |line|
      logged_at = (Time.iso8601(line[/\A\S+/].to_s) rescue nil)
      logged_at && logged_at >= since && line =~ LOG_PROBLEM
    end
    return Check.new(:pass, "logs", "no router errors or crashes since #{since.utc.iso8601}") if problems.empty?

    excerpt = problems.last(5).map { |line| "      #{line.strip}" }.join("\n")
    Check.new(:warn, "logs", "#{problems.size} problem lines since #{since.utc.iso8601}:\n#{excerpt}")
  end

  # Fir apps ignore -n and always stream, so read for a bounded time and stop the CLI.
  def recent_logs
    limit = [[@deadline - monotonic, 5].max, 20].min
    out = +""
    Open3.popen3("heroku", "logs", "-n", "1500", "-a", @app) do |stdin, stdout, stderr, thread|
      stdin.close
      begin
        Timeout.timeout(limit) { loop { out << stdout.readpartial(65_536) } }
      rescue EOFError
        fail_command(%w[logs -n 1500], stderr.read, thread.value) unless thread.value.success?
      rescue Timeout::Error
        Process.kill("TERM", thread.pid)
      end
    end
    out
  rescue Errno::ENOENT
    raise HerokuError, "the heroku CLI is not on PATH"
  end

  def fetch(uri, redirects_left)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 40) do |http|
      http.request(Net::HTTP::Get.new(uri))
    end
    return [response, uri] unless response.is_a?(Net::HTTPRedirection) && response["location"] && redirects_left > 0

    fetch(URI.join(uri, response["location"]), redirects_left - 1)
  end

  # The block returns [done, check]. Keep polling until done or the deadline passes.
  def poll
    loop do
      done, check = yield
      return check if done || monotonic >= @deadline

      sleep @interval
    end
  end

  def heroku_json(command)
    JSON.parse(heroku(command, "--json"))
  rescue JSON::ParserError
    raise HerokuError, "`heroku #{command} --json` did not print JSON"
  end

  def heroku(*args)
    out, err, status = Open3.capture3("heroku", *args, "-a", @app)
    return out if status.success?

    fail_command(args, err, status)
  rescue Errno::ENOENT
    raise HerokuError, "the heroku CLI is not on PATH"
  end

  def fail_command(args, err, status)
    reason = err.lines.map(&:strip).reject { |line| line.empty? || line.include?("update available") }.last
    raise HerokuError, "`heroku #{args.join(' ')} -a #{@app}` failed: #{reason || "exit #{status.exitstatus}"}"
  end

  def git_head
    out, _err, status = Open3.capture3("git", "rev-parse", "HEAD")
    status.success? ? out.strip : nil
  rescue Errno::ENOENT
    nil
  end

  def monotonic
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end

options = { path: "/", timeout: 180.0, interval: 5.0 }
parser = OptionParser.new do |o|
  o.banner = "Usage: ruby verify.rb --app NAME [options]"
  o.on("--app NAME", "Heroku app name (required)")
  o.on("--path PATH", "path to request (default /)")
  o.on("--expect TEXT", "text the response body must contain")
  o.on("--commit SHA", "commit that should be live (default: git HEAD here)")
  o.on("--timeout SECONDS", Float, "total wait for the release, dynos and HTTP (default 180)")
  o.on("--interval SECONDS", Float, "pause between polls (default 5)")
end
begin
  parser.parse!(into: options)
rescue OptionParser::ParseError => e
  warn e.message, parser.help
  exit 2
end
unless options[:app]
  warn parser.help
  exit 2
end

checks = Verifier.new(options).run
checks.each { |check| puts format("%-12s %-8s %s", check.status.to_s.upcase, check.name, check.evidence) }

statuses = checks.map(&:status)
if statuses.include?(:fail)
  puts "RESULT: not live"
  exit 1
elsif statuses.include?(:inconclusive)
  puts "RESULT: unknown, a check could not run"
  exit 2
end
puts "RESULT: live"
