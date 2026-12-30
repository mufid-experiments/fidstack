# Once a day, tells Claude when a newer stable Ruby is out, so that Claude asks the user whether to update.
# The SessionStart hook runs it, and Claude Code adds what it prints to Claude's context.
#
# The session's ruby can be macOS's Ruby 2.6 while GEM_HOME belongs to a newer Ruby, whose gems 2.6 cannot load. So
# hooks.json turns off RubyGems and RUBYOPT, and this script uses no gems and no syntax newer than Ruby 2.6.

require "date"
require "json"
require "rbconfig" # Without RubyGems, net/http of Ruby 3.4.5 to 3.4.7 needs it.
require "net/http"
require "open3"

RELEASES = URI(ENV.fetch("RUBY_RELEASES_URL", "https://endoflife.date/api/v1/products/ruby/"))
STATE = File.join(ENV["CLAUDE_CONFIG_DIR"] || File.join(Dir.home, ".claude"), "personal-state.json")
RVM = ENV["rvm_path"] || File.join(Dir.home, ".rvm")
STABLE = /\A\d+\.\d+\.\d+\z/.freeze

# CLAUDE_CODE_SESSION_ATTENDED is not documented. Claude Code 2.1.355 sets it to 1 in a terminal, in VS Code, and in the
# desktop app, and to 0 for `claude -p` and the Agent SDK.
def user_reads_this_session?
  return false if ENV["CLAUDE_JOB_DIR"] # Claude Code sets it in background sessions.

  ENV["CLAUDE_CODE_SESSION_ATTENDED"] == "1" || conductor_chat_of_the_user?
end

# To Claude Code, every Conductor chat is an SDK session that nobody attends. Conductor's database knows which chats
# another agent started. A `claude -p` inside a chat has its own session id, so it is not in the database.
def conductor_chat_of_the_user?
  database = ENV["CONDUCTOR_DB_PATH"]
  session = ENV["CLAUDE_CODE_SESSION_ID"].to_s[/\A[\h-]+\z/]
  return false unless database && session

  query = "SELECT created_by_session_id IS NULL FROM sessions WHERE '#{session}' IN (id, claude_session_id)"
  Open3.capture3("sqlite3", "-readonly", database, query).first.strip == "1"
end

def newest(versions)
  versions.grep(STABLE).map { |version| version.split(".").map(&:to_i) }.max
end

def newest_installed
  newest(Dir.glob("#{RVM}/rubies/ruby-*/bin/ruby").map { |path| path[%r{/ruby-([^/]+)/bin/ruby\z}, 1] })
end

# Older Rubies cannot interrupt a DNS lookup. So the request has its own thread, and `exit!` below does not wait for it.
def newest_released
  request = Thread.new do
    Net::HTTP.start(RELEASES.host, RELEASES.port, use_ssl: RELEASES.scheme == "https") { |http| http.get(RELEASES.path) }
  end
  request.report_on_exception = false
  response = request.join(3) ? request.value : raise("no reply within 3 seconds")
  response.value # raises unless the status is 2xx
  releases = JSON.parse(response.body).fetch("result").fetch("releases")
  newest(releases.map { |release| release.dig("latest", "name") }) || raise("the reply names no stable Ruby")
end

# Returns what the block returns, or nil when today's check is done or another session is doing it.
# When the block raises, today's check stays open for the next session.
def once_a_day
  File.open(STATE, File::RDWR | File::CREAT, encoding: "UTF-8") do |file|
    return unless file.flock(File::LOCK_EX | File::LOCK_NB)

    today = Date.today.iso8601
    return if read_state(file)["last_ruby_check_date"] == today

    result = yield
    state = JSON.pretty_generate(read_state(file).merge("last_ruby_check_date" => today))
    file.rewind
    file.truncate(0)
    file.puts(state)
    result
  end
end

def read_state(file)
  file.rewind
  state = JSON.parse(file.read.scrub)
  state.is_a?(Hash) ? state : {}
rescue JSON::ParserError
  {}
end

def question(installed, released)
  <<~TEXT
    Ruby #{released} is out. The newest Ruby that rvm has installed on this Mac is #{installed}.

    First do what the user asks. Then, at the end of that reply, ask the user once whether to update. Name both versions and these commands:

    rvm install #{released}
    rvm use #{released} --default

    Do not install or switch Ruby unless the user says yes.
  TEXT
end

begin
  installed = newest_installed if user_reads_this_session?
  released = once_a_day { newest_released } if installed
  puts question(installed.join("."), released.join(".")) if released && (released <=> installed).positive?
rescue StandardError, LoadError => e # LoadError: a Ruby whose OpenSSL is missing.
  warn "check_ruby_update: #{e.class}: #{e.message}" # Claude Code shows it only in its debug log.
end
$stdout.flush
exit!(true)
