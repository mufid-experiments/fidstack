#!/usr/bin/env ruby
# Feeds the agentmemoryloop agent the AgentMemory actions of the current git repository.
#
#   ruby agentmemory_loop.rb start [--project NAME]... [--force]   begin a run and print its queue
#   ruby agentmemory_loop.rb next --run ID [--wait 540] [--interval 15]  wait for an action, claim it, print it as JSON
#   ruby agentmemory_loop.rb finish ID --status done|blocked --result TEXT
#   ruby agentmemory_loop.rb stop [--release]                      ask the watcher to stop after its current action
#   ruby agentmemory_loop.rb status
#   ruby agentmemory_loop.rb push --title TEXT [--description TEXT] [--priority 1-10] [--tag TAG]... [--agent NAME]
#   ruby agentmemory_loop.rb requeue ID --agent NAME               return an action assigned to NAME to the queue
#   ruby agentmemory_loop.rb turn-end                              the plugin's Stop hook: start a yielded run again
#
# A run watches the actions whose project is the repository path or its folder name, plus each --project.
# next claims only pending, unblocked, unleased actions, and skips those tagged needs-decision.
# push --agent marks the action active for that agent, so next never claims it; that agent records the
# outcome with finish, which needs no run. requeue undoes the claim if the agent never starts.
# A run belongs to the Claude Code session that started it (CLAUDE_PID), because its agentmemoryloop agent
# lives in that session. start replaces a run that is stopped, that belongs to this session, or whose session
# closed. It refuses a run whose session is still open, or unknown, unless --force.
# Conductor sends a queued message only after the session's turn ends, and the turn lasts while the
# agentmemoryloop agent runs. So next yields the run to a waiting message, and its agent ends. Once the session
# has answered, turn-end tells it to run start, which resumes the yielded run of its own session.
# Exit status of start: 0 started, 5 the run of another open session goes on, 6 a message waits for this Conductor
# session, so the run yielded at once and no agent may start before the session answers it.
# Exit status of next: 0 claimed an action, 3 the run is stopped or replaced, 4 nothing to claim within --wait,
# 6 a message waits for the run's Conductor session, so the run yielded.
# Every command but turn-end: 1 AgentMemory or git failed, 2 usage error. turn-end exits 0 and never writes to stderr.
#
# The server is AGENTMEMORY_URL (default http://localhost:3111). The secret is read in the same order as
# the AgentMemory MCP: AGENTMEMORY_SECRET, then ~/.agentmemory/.env, then ~/.agentmemory/secret.
# A run lives in <git common dir>/agentmemoryloop/, so all worktrees of a repository share it.
# Needs Ruby 4 or newer, and nothing outside its standard library.

require "fileutils"
require "json"
require "net/http"
require "open3"
require "optparse"
require "securerandom"
require "socket"
require "time"

class LoopError < StandardError; end
class RunElsewhere < LoopError; end

class AgentMemory
  UNREACHABLE = [Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, Errno::ETIMEDOUT,
                 Net::OpenTimeout, Net::ReadTimeout, EOFError, SocketError].freeze
  LEASE_MS = 3_600_000 # the server's maximum

  def self.secret
    explicit = usable(ENV["AGENTMEMORY_SECRET"])
    return explicit if explicit

    home = File.join(Dir.home, ".agentmemory")
    secret_file = File.join(home, "secret")
    usable(env_file_value(File.join(home, ".env"))) || usable(File.exist?(secret_file) ? File.read(secret_file) : nil)
  end

  def self.env_file_value(path)
    return unless File.exist?(path)

    raw = File.foreach(path).filter_map { it[/\A\s*(?:export\s+)?AGENTMEMORY_SECRET\s*=\s*(.*)/, 1] }.last
    raw && (raw.strip[/\A(["'])(.*?)\1/, 2] || raw.strip.sub(/\s+#.*/, ""))
  end

  # An unexpanded "${VAR}" placeholder counts as no secret, as it does for the MCP.
  def self.usable(value)
    value = value.to_s.strip
    value unless value.empty? || (value.start_with?("${") && value.end_with?("}"))
  end

  def initialize
    @base = URI(ENV.fetch("AGENTMEMORY_URL", "http://localhost:3111"))
    @secret = self.class.secret
    return unless @secret && @base.scheme == "http" && !%w[localhost 127.0.0.1 ::1 [::1]].include?(@base.host)

    raise LoopError, "refusing to send the AgentMemory secret over plain HTTP to #{@base.host}"
  end

  def create(fields)
    body = request(:post, "/agentmemory/actions", body: fields)
    body["success"] ? body["action"] : raise(LoopError, "cannot create the action: #{body['error']}")
  end

  def frontier(project)
    request(:get, "/agentmemory/frontier", query: { project: project, limit: 200 }).fetch("frontier")
  end

  def action(id)
    request(:get, "/agentmemory/actions/get", query: { actionId: id })["action"]
  end

  def acquire(id, agent_id)
    request(:post, "/agentmemory/leases/acquire", body: { actionId: id, agentId: agent_id, ttlMs: LEASE_MS })["success"]
  end

  def release(id, agent_id)
    request(:post, "/agentmemory/leases/release", body: { actionId: id, agentId: agent_id })
  end

  def update(id, fields)
    body = request(:post, "/agentmemory/actions/update", body: fields.merge(actionId: id))
    body["success"] ? body["action"] : raise(LoopError, "cannot update #{id}: #{body['error']}")
  end

  private

  def request(verb, path, query: nil, body: nil)
    uri = @base + path
    uri.query = URI.encode_www_form(query) if query
    req = (verb == :get ? Net::HTTP::Get : Net::HTTP::Post).new(uri)
    req["Authorization"] = "Bearer #{@secret}" if @secret
    if body
      req["Content-Type"] = "application/json"
      req.body = JSON.generate(body)
    end
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 30) do |http|
      http.request(req)
    end
    return JSON.parse(res.body) if res.is_a?(Net::HTTPSuccess)

    hint = res.code == "401" ? " (the secret does not match the server's)" : ""
    raise LoopError, "#{verb.upcase} #{path}: HTTP #{res.code}#{hint}"
  end
end

# The run's files. state.json is written by start, next, finish and stop; the stop file by stop.
# state is read afresh on every call, because a waiting next must see a start in another session.
class Run
  attr_reader :root

  def initialize(dir = Dir.pwd)
    common, err, status = Open3.capture3("git", "rev-parse", "--path-format=absolute", "--git-common-dir", chdir: dir)
    raise LoopError, "not inside a git repository: #{err.strip}" unless status.success?

    @dir = File.join(common.strip, "agentmemoryloop")
    @root = File.basename(common.strip) == ".git" ? File.dirname(common.strip) : dir
  end

  def state
    File.exist?(state_path) ? JSON.parse(File.read(state_path)) : nil
  end

  def state!
    state || raise(LoopError, "no run in this repository; run `start` first")
  end

  def save(state)
    FileUtils.mkdir_p(@dir)
    File.write("#{state_path}.tmp", JSON.pretty_generate(state))
    File.rename("#{state_path}.tmp", state_path)
  end

  def stop_requested?
    File.exist?(stop_path)
  end

  def request_stop
    FileUtils.mkdir_p(@dir)
    FileUtils.touch(stop_path)
  end

  def clear_stop
    FileUtils.rm_f(stop_path)
  end

  private

  def state_path
    File.join(@dir, "state.json")
  end

  def stop_path
    File.join(@dir, "stop")
  end
end

class WatchLoop
  SKIP_TAG = "needs-decision".freeze

  def initialize(run = Run.new, api = AgentMemory.new)
    @run = run
    @api = api
  end

  def start(projects:, force:)
    previous = @run.state
    resume = previous && yielded?(previous) && in_this_session?(previous)
    refuse_to_replace(previous) if previous && !replaceable?(previous) && !force
    worker = required_worker_brief
    if previous
      puts "#{resume ? 'resumed' : 'replaced'} run #{previous['agent_id']}" unless previous["stopped_at"]
      return_claim(previous.dig("current", "id"), previous["agent_id"])
    end

    state = resume ? previous : { "agent_id" => "agentmemoryloop-#{Socket.gethostname.split('.').first}-#{SecureRandom.hex(3)}",
                                  "projects" => [@run.root, File.basename(@run.root)], "started_at" => now, "finished" => [] }
    state.merge!("session" => this_session, "projects" => (state["projects"] + projects).uniq,
                 "stopped_at" => nil, "yielded_at" => nil, "current" => nil)
    queue, skipped = candidates(state["projects"]).partition { |action| claimable?(action) }
    @run.clear_stop
    @run.save(state)
    puts "run #{state['agent_id']} watches #{state['projects'].join(', ')}"
    puts "worker #{worker}"
    puts "queue #{queue.size}#{skipped.empty? ? '' : ", plus #{skipped.size} tagged #{SKIP_TAG}"}"
    queue.each { |action| puts "  #{action['id']} p#{action['priority']} #{action['title']}" }
    return yielded(state) if message_waiting?(state["session"])

    0
  end

  def next_action(run:, wait:, interval:)
    deadline = Time.now + wait
    unreachable = nil
    loop do
      state = @run.state!
      return replaced(state, run) if state["agent_id"] != run
      return stopped(state) if @run.stop_requested?
      return yielded(state) if message_waiting?(state["session"])

      begin
        action = candidates(state["projects"]).select { |a| claimable?(a) }.find { |a| @api.acquire(a["id"], state["agent_id"]) }
        return claimed(state, action) if action
      rescue *AgentMemory::UNREACHABLE => e
        warn "AgentMemory unreachable (#{e.class}); still polling" unless unreachable
        unreachable = e
      end
      break if Time.now + interval > deadline

      sleep interval
    end
    puts "nothing to claim within #{wait} s#{unreachable ? ", AgentMemory unreachable (#{unreachable.class})" : ''}"
    4
  end

  def finish(id, status:, result:)
    state = @run.state
    action = @api.update(id, status: status, result: result)
    # A Conductor workspace finishes its own action, which no run claimed; the run's files stay as they are.
    if state&.dig("current", "id") == id
      @api.release(id, state["agent_id"])
      state["finished"] << { "id" => id, "title" => action["title"], "status" => status, "result" => result, "at" => now }
      state["current"] = nil
      @run.save(state)
    end
    puts "#{id} #{status}"
    0
  end

  # --release means the caller has stopped the agentmemoryloop agent, and a yielded run has none, so the run is over at once.
  def stop(release:)
    state = @run.state!
    @run.request_stop
    if release || yielded?(state)
      return_claim(state.dig("current", "id"), state["agent_id"])
      state["current"] = nil
      state["stopped_at"] ||= now
      @run.save(state)
    end
    status
  end

  def status
    state = @run.state!
    puts "run #{state['agent_id']} started #{state['started_at']}#{state['stopped_at'] ? ", stopped #{state['stopped_at']}" : ''}"
    if (session = state["session"])
      puts "session #{session['id']} pid #{session['pid']}#{session_open?(state) ? '' : ', closed'}"
    end
    puts "yielded at #{state['yielded_at']} to a message for its session; `start` resumes it" if yielded?(state)
    puts "stop requested" if @run.stop_requested? && !state["stopped_at"]
    current = state["current"]
    puts current ? "working on #{current['id']} #{current['title']} since #{current['claimed_at']}" : "idle"
    puts "finished #{state['finished'].size}"
    state["finished"].each { |f| puts "  #{f['status']} #{f['id']} #{f['title']}: #{f['result'].to_s.lines.first.to_s.strip}" }
    0
  end

  # The project is the repository path, which start always watches. The server creates every action pending,
  # so the agent's claim is a second call. Unlike a lease, the claim does not expire.
  def push(title:, description:, priority:, tags:, agent:)
    worker = required_worker_brief if agent
    fields = { title: title, description: description, priority: priority, tags: tags, project: @run.root, createdBy: "agentmemoryloop-push" }
    action = @api.create(fields.compact)
    if agent
      @api.update(action["id"], status: "active", assignedTo: agent)
      puts "#{action['id']} assigned to #{agent} for #{@run.root}", "worker #{worker}"
      return 0
    end

    puts "#{action['id']} queued for #{@run.root}"
    state = @run.state
    live = state && !state["stopped_at"] && !@run.stop_requested? && session_open?(state)
    puts live ? "the running watcher claims it at its next poll" : "no watcher is running in this repository"
    0
  end

  def requeue(id, agent:)
    return_claim(id, agent) || raise(LoopError, "#{id} is not active for #{agent}; left it alone")
    0
  end

  # Returns the Stop hook's decision as JSON, or nil to let the turn end. stop_hook_active means that this turn
  # goes on because of an earlier decision, and a second one could keep the session from ever stopping.
  def turn_end(hook)
    state = @run.state
    return unless hook["stop_hook_active"] != true && state && yielded?(state) && in_this_session?(state)
    return if message_waiting?(state["session"])

    reason = "The agentmemoryloop of #{@run.root} ended its agent at #{state['yielded_at']}, so that a waiting message " \
             "could reach this session. Start the loop again now: invoke the Skill tool with `fidstack-exp:agentmemoryloop` " \
             "and the argument `start`. If the user asked to stop the agentmemoryloop, run its `stop` subcommand instead."
    JSON.generate(decision: "block", reason: reason)
  end

  private

  def candidates(projects)
    projects.flat_map { |project| @api.frontier(project) }
            .reject { |entry| entry["leased"] || entry.dig("action", "status") != "pending" }
            .uniq { |entry| entry.dig("action", "id") }
            .sort_by { |entry| -entry["score"].to_f }
            .map { |entry| entry["action"] }
  end

  def claimable?(action)
    !Array(action["tags"]).include?(SKIP_TAG)
  end

  def claimed(state, action)
    state["current"] = { "id" => action["id"], "title" => action["title"], "claimed_at" => now }
    @run.save(state)
    keys = %w[id title description priority tags project parentId]
    puts JSON.pretty_generate(action.slice(*keys).merge("branch" => "agentmemory/#{action['id']}"))
    0
  end

  def stopped(state)
    state["stopped_at"] = now
    @run.save(state)
    puts "stop requested; the run is over"
    3
  end

  # Leaves the state alone: it belongs to the run that replaced this one.
  def replaced(state, run)
    puts "run #{run} was replaced by #{state['agent_id']}; this watcher ends"
    3
  end

  def yielded(state)
    state["yielded_at"] = now
    @run.save(state)
    puts "A message waits for this Conductor session, so run #{state['agent_id']} yields to it, and no agentmemoryloop " \
         "agent may run. Conductor sends the message when this turn ends. Do not start an agent now. After the session " \
         "answers the message, the plugin's Stop hook asks for `start`, which resumes run #{state['agent_id']}."
    6
  end

  def yielded?(state)
    state["yielded_at"] && !state["stopped_at"]
  end

  # Conductor's database is outside this script's control, so a read that fails counts as no message, and the loop
  # works as it did before it yielded to messages.
  def message_waiting?(session)
    id, db = session&.values_at("conductor_id", "conductor_db")
    return false unless id && db

    sql = "SELECT count(*) FROM session_messages_inbox WHERE session_id = '#{id}' AND delivery_status = 'pending'"
    out, err, status = Open3.capture3("sqlite3", "-init", "/dev/null", "-readonly", "-cmd", ".timeout 2000", db, sql)
    raise LoopError, err.strip unless status.success?

    Integer(out).positive?
  rescue LoopError, ArgumentError, SystemCallError => e
    warn "agentmemory_loop: cannot read Conductor's inbox, so the agent does not yield to messages: #{e.message}" unless @inbox_unreadable
    @inbox_unreadable = true
    false
  end

  # The Conductor keys are nil outside Conductor, which holds back no message there, so nothing yields.
  # The Conductor id goes into SQL, so only a UUID counts.
  def this_session
    pid = Integer(ENV["CLAUDE_PID"].to_s, exception: false)
    pid && { "id" => ENV["CLAUDE_CODE_SESSION_ID"], "pid" => pid,
             "conductor_id" => ENV["CONDUCTOR_SESSION_ID"].to_s[/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/],
             "conductor_db" => ENV["CONDUCTOR_DB_PATH"] }
  end

  def in_this_session?(state)
    pid = state.dig("session", "pid")
    pid && pid == this_session&.dig("pid")
  end

  def replaceable?(state)
    state["stopped_at"] || in_this_session?(state) || !session_open?(state)
  end

  # A run without a recorded session counts as open, because nothing shows that its watcher ended.
  def session_open?(state)
    pid = state.dig("session", "pid") or return true
    Process.kill(0, pid)
    true
  rescue Errno::ESRCH
    false
  rescue Errno::EPERM
    true
  end

  def refuse_to_replace(state)
    session = state["session"]
    owner = session ? "Claude Code session #{session['id']} (pid #{session['pid']}), which is still open" : "a session that this script cannot check"
    working = state["current"] ? ", working on #{state['current']['id']}" : ""
    raise RunElsewhere, "run #{state['agent_id']} started #{state['started_at']} in #{owner}#{working}; " \
                        "use --force only if no agentmemoryloop agent runs there"
  end

  # Hands an agent's claim back to the queue, unless the action is no longer assigned to it (finished, or taken over).
  def return_claim(id, agent_id)
    return unless id

    action = @api.action(id)
    return unless action && action["status"] == "active" && action["assignedTo"] == agent_id

    @api.release(id, agent_id)
    @api.update(id, status: "pending", assignedTo: "")
    puts "returned #{id} to the queue"
    true
  end

  def required_worker_brief
    worker_brief || raise(LoopError, "pstack is not installed, and every action agent runs poteto-mode")
  end

  def worker_brief
    config = ENV["CLAUDE_CONFIG_DIR"] || File.join(Dir.home, ".claude")
    Dir.glob(File.join(config, "plugins", "cache", "*", "pstack", "*", "skills", "poteto-mode", "worker.md"))
       .max_by { |path| Gem::Version.new(path[%r{/pstack/([^/]+)/skills/}, 1]) rescue Gem::Version.new("0") }
  end

  def now
    Time.now.utc.iso8601
  end
end

command = ARGV.shift
options = { projects: [], force: false, wait: 540, interval: 15, release: false, tags: [] }
parser = OptionParser.new do |o|
  o.banner = "Usage: ruby #{File.basename($PROGRAM_NAME)} start|next|finish|stop|status|push|requeue|turn-end [options]"
  o.on("--project NAME", "also watch this AgentMemory project (start; repeatable)") { |v| options[:projects] << v }
  o.on("--force", "replace the run of another session, even an open one (start)") { options[:force] = true }
  o.on("--run ID", "the run that the calling agent does, as start printed it (next)") { |v| options[:run] = v }
  o.on("--wait SECONDS", Integer, "give up after this long with nothing to claim (next)") { |v| options[:wait] = v }
  o.on("--interval SECONDS", Integer, "seconds between polls (next)") { |v| options[:interval] = v }
  o.on("--status STATUS", %w[done blocked], "done or blocked (finish)") { |v| options[:status] = v }
  o.on("--result TEXT", "what happened, or the question that blocks it (finish)") { |v| options[:result] = v }
  o.on("--release", "return the current action to the queue (stop)") { options[:release] = true }
  o.on("--title TEXT", "the action's title (push)") { |v| options[:title] = v }
  o.on("--description TEXT", "everything the action agent needs to know (push)") { |v| options[:description] = v }
  o.on("--priority N", Integer, "1 to 10, 10 first; default 5 (push)") { |v| options[:priority] = v }
  o.on("--tag TAG", "tag the action (push; repeatable)") { |v| options[:tags] << v }
  o.on("--agent NAME", "assign the action to this agent, so next never claims it (push); the agent it is assigned to (requeue)") { |v| options[:agent] = v }
end
begin
  parser.parse!(ARGV)
  id = ARGV.shift if %w[finish requeue].include?(command)
  usable = case command
           when "start", "stop", "status", "turn-end" then true
           when "next" then options[:run]
           when "finish" then id && options[:status] && options[:result]
           when "push" then options[:title]
           when "requeue" then id && options[:agent]
           end
  raise OptionParser::ParseError, "missing or unknown arguments" unless usable && ARGV.empty?
rescue OptionParser::ParseError => e
  warn e.message, parser.help
  exit 2
end

# The Stop hook runs at the end of every turn of every session, in any folder, so it must not disturb a session
# without a loop: it writes nothing but a decision, and whatever it cannot read (its input, a folder outside git,
# a run) means no decision.
if command == "turn-end"
  $stderr.reopen(File::NULL)
  decision = begin
    hook = JSON.parse($stdin.read)
    WatchLoop.new(Run.new(hook["cwd"] || Dir.pwd)).turn_end(hook)
  rescue StandardError
    nil
  end
  puts decision if decision
  exit 0
end

begin
  app = WatchLoop.new
  exit case command
       when "start" then app.start(projects: options[:projects], force: options[:force])
       when "next" then app.next_action(run: options[:run], wait: options[:wait], interval: options[:interval])
       when "finish" then app.finish(id, status: options[:status], result: options[:result])
       when "stop" then app.stop(release: options[:release])
       when "push" then app.push(title: options[:title], description: options[:description], priority: options[:priority], tags: options[:tags], agent: options[:agent])
       when "requeue" then app.requeue(id, agent: options[:agent])
       else app.status
       end
rescue RunElsewhere => e
  warn "agentmemory_loop: #{e.message}"
  exit 5
rescue LoopError => e
  warn "agentmemory_loop: #{e.message}"
  exit 1
rescue *AgentMemory::UNREACHABLE => e
  warn "agentmemory_loop: cannot reach AgentMemory at #{ENV.fetch('AGENTMEMORY_URL', 'http://localhost:3111')} (#{e.class})"
  exit 1
end
