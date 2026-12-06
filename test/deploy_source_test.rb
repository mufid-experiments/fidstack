# Runs skills/heroku-create/scripts/deploy_source.rb against a fake Heroku API, a fake heroku CLI,
# and a temporary SHA-256 git repository.
#
#   ruby test/deploy_source_test.rb                               # the script on the current Ruby
#   SCRIPT_RUBY=/usr/bin/ruby ruby test/deploy_source_test.rb     # the script on macOS system Ruby 2.6

require "minitest/autorun"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "rubygems/package"
require "socket"
require "stringio"
require "tmpdir"
require "zlib"

DEPLOY = File.expand_path("../skills/heroku-create/scripts/deploy_source.rb", __dir__)
SCRIPT_RUBY = ENV.fetch("SCRIPT_RUBY", RbConfig.ruby)
# Unset rvm and Bundler gem paths, so another Ruby does not load this Ruby's gems.
CLEAN_ENV = { "GEM_HOME" => nil, "GEM_PATH" => nil, "RUBYLIB" => nil, "RUBYOPT" => nil }.freeze

FAKE_HEROKU = <<-'RUBY'.freeze
#!/usr/bin/env ruby
abort "fake heroku: unexpected #{ARGV.inspect}" unless ARGV == ["auth:token"]
if ENV["FAKE_HEROKU_FAIL"]
  warn " ›   Error: not logged in"
  exit 1
end
puts "fake-token"
RUBY

Request = Struct.new(:method, :path, :headers, :body)

# Plain-HTTP stand-in for api.heroku.com, the signed upload URL, and the build log stream.
class FakeHerokuApi
  BUILD_ID = "b-1".freeze
  LOG_LINES = ["-----> Building on the Heroku-24 stack\n", "-----> Compressing...\n", "       Done\n"].freeze

  attr_reader :port, :requests

  def initialize(final_status)
    @final_status = final_status
    @requests = []
    @uploads = []
    @polls = 0
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @thread = Thread.new { loop { Thread.new(@server.accept) { |client| handle(client) } } }
  end

  def stop
    @thread.kill
    @server.close
  end

  def upload
    @requests.find { |request| request.method == "PUT" }
  end

  def build_request
    @requests.find { |request| request.method == "POST" && request.path.end_with?("/builds") }
  end

  def build_json
    JSON.parse(build_request.body)
  end

  def get_url
    "http://127.0.0.1:#{@port}/blob/get"
  end

  private

  def handle(client)
    method, path, = client.gets.split(" ")
    headers = {}
    while (line = client.gets) && line != "\r\n"
      key, value = line.chomp.split(": ", 2)
      headers[key.downcase] = value
    end
    body = client.read(headers.fetch("content-length", "0").to_i)
    @requests << Request.new(method, path, headers, body)
    status, payload = respond(method, path)
    payload = JSON.generate(payload) unless payload.is_a?(String)
    client.write("HTTP/1.1 #{status} X\r\nContent-Length: #{payload.bytesize}\r\nConnection: close\r\n\r\n#{payload}")
  ensure
    client.close
  end

  def respond(method, path)
    case [method, path]
    when ["POST", "/sources"]
      [201, { "source_blob" => { "put_url" => "http://127.0.0.1:#{@port}/blob/put", "get_url" => get_url } }]
    when ["PUT", "/blob/put"]
      [200, ""]
    when ["GET", "/stream/#{BUILD_ID}"]
      [200, LOG_LINES.join]
    else
      respond_to_app(method, path)
    end
  end

  def respond_to_app(method, path)
    if method == "POST" && path =~ %r{\A/apps/[^/]+/builds\z}
      [201, { "id" => BUILD_ID, "status" => "pending", "output_stream_url" => "http://127.0.0.1:#{@port}/stream/#{BUILD_ID}" }]
    elsif method == "GET" && path =~ %r{\A/apps/[^/]+/builds/#{BUILD_ID}\z}
      [200, { "id" => BUILD_ID, "status" => poll_status }]
    else
      [404, { "message" => "fake api: no route for #{method} #{path}" }]
    end
  end

  def poll_status
    @polls += 1
    @polls == 1 ? "pending" : @final_status
  end
end

class DeploySourceTest < Minitest::Test
  parallelize_me!

  def setup
    @dir = Dir.mktmpdir
    @bin = File.join(@dir, "bin")
    FileUtils.mkdir(@bin)
    File.write(File.join(@bin, "heroku"), FAKE_HEROKU)
    FileUtils.chmod(0o755, File.join(@bin, "heroku"))
    @repo = File.join(@dir, "repo")
    FileUtils.mkdir(@repo)
    git("init", "-q", "--object-format=sha256")
    commit_file("first.txt", "one\n")
    @first = git("rev-parse", "HEAD").strip
    commit_file("committed.txt", "two\n")
    @head = git("rev-parse", "HEAD").strip
    File.write(File.join(@repo, "uncommitted.txt"), "scratch\n")
  end

  def teardown
    @api.stop if @api
    FileUtils.rm_rf(@dir)
  end

  def test_uploads_the_committed_files_and_not_the_working_tree
    deploy("--app", "demo")
    names = tar_names(@api.upload.body)
    assert_includes names, "committed.txt"
    refute_includes names, "uncommitted.txt"
  end

  def test_build_request_names_the_full_commit_and_the_uploaded_blob
    deploy("--app", "demo")
    assert_match(/\A\h{64}\z/, @head)
    blob = @api.build_json.fetch("source_blob")
    assert_equal @head, blob["version"]
    assert_equal @api.get_url, blob["url"]
    assert_equal "/apps/demo/builds", @api.build_request.path
    assert_equal "Bearer fake-token", @api.build_request.headers["authorization"]
  end

  def test_upload_sends_no_content_type
    deploy("--app", "demo")
    assert_includes [nil, ""], @api.upload.headers["content-type"]
  end

  def test_successful_build_exits_0_and_prints_the_log
    out, _err, status = deploy("--app", "demo")
    assert_equal 0, status, out
    assert_includes out, "Compressing..."
    assert_match(/build b-1 succeeded/, out)
  end

  def test_failed_build_exits_1
    out, _err, status = deploy("--app", "demo", final: "failed")
    assert_equal 1, status, out
    assert_match(/build b-1 failed/, out)
  end

  def test_ref_deploys_that_commit
    deploy("--app", "demo", "--ref", @first)
    assert_equal @first, @api.build_json.dig("source_blob", "version")
    names = tar_names(@api.upload.body)
    assert_includes names, "first.txt"
    refute_includes names, "committed.txt"
  end

  def test_app_comes_from_the_heroku_remote
    git("remote", "add", "heroku", "https://git.heroku.com/from-remote.git")
    _out, _err, status = deploy
    assert_equal 0, status
    assert_equal "/apps/from-remote/builds", @api.build_request.path
  end

  def test_app_comes_from_an_ssh_heroku_remote
    git("remote", "add", "heroku", "git@heroku.com:ssh-app.git")
    deploy
    assert_equal "/apps/ssh-app/builds", @api.build_request.path
  end

  def test_no_app_and_no_remote_is_a_usage_error
    out, err, status = deploy
    assert_equal 2, status, out
    assert_match(/Usage: ruby deploy_source.rb/, err)
    assert_empty @api.requests
  end

  def test_failing_heroku_login_exits_2
    _out, err, status = deploy("--app", "demo", login: false)
    assert_equal 2, status
    assert_match(/heroku auth:token/, err)
    assert_nil @api.build_request
  end

  def test_uncommitted_changes_warn_and_still_deploy
    _out, err, status = deploy("--app", "demo")
    assert_equal 0, status, err
    assert_match(/uncommitted changes are not deployed/, err)
  end

  def test_clean_tree_does_not_warn
    FileUtils.rm(File.join(@repo, "uncommitted.txt"))
    _out, err, status = deploy("--app", "demo")
    assert_equal 0, status, err
    refute_match(/uncommitted/, err)
  end

  private

  def git(*args)
    out, err, status = Open3.capture3("git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args, chdir: @repo)
    raise "git #{args.join(' ')}: #{err}" unless status.success?

    out
  end

  def commit_file(name, content)
    File.write(File.join(@repo, name), content)
    git("add", name)
    git("commit", "-q", "-m", name)
  end

  def tar_names(gzip)
    tar = Zlib::GzipReader.new(StringIO.new(gzip))
    Gem::Package::TarReader.new(tar).map(&:full_name)
  end

  def deploy(*args, final: "succeeded", login: true)
    @api = FakeHerokuApi.new(final)
    env = CLEAN_ENV.merge("PATH" => "#{@bin}:#{ENV['PATH']}", "HEROKU_API_URL" => "http://127.0.0.1:#{@api.port}")
    env["FAKE_HEROKU_FAIL"] = "1" unless login
    out, err, status = Open3.capture3(env, SCRIPT_RUBY, DEPLOY, *args, chdir: @repo)
    [out, err, status.exitstatus]
  end
end
