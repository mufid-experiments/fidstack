# Runs plugins/exp/skills/agentmemoryloop/scripts/agentmemory_loop.rb against a fake AgentMemory server
# and a temporary git repository.
#
#   ruby plugins/exp/test/agentmemory_loop_test.rb

require "minitest/autorun"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "securerandom"
require "socket"
require "tmpdir"
require "uri"

LOOP = File.expand_path("../skills/agentmemoryloop/scripts/agentmemory_loop.rb", __dir__)
# Keeps the developer's own AgentMemory, Claude settings, Claude Code session, and Conductor database out of the
# script under test.
ISOLATED_ENV = { "AGENTMEMORY_SECRET" => nil, "CLAUDE_CONFIG_DIR" => nil, "CLAUDE_PID" => nil, "CLAUDE_CODE_SESSION_ID" => nil,
                 "CONDUCTOR_SESSION_ID" => nil, "CONDUCTOR_DB_PATH" => nil }.freeze

# Plain-HTTP stand-in for the AgentMemory REST API, with the frontier, lease and update rules of 0.9.35.
class FakeAgentMemory
  attr_reader :port, :requests, :actions
  attr_accessor :secret, :steal

  def initialize
    @actions = {}
    @leases = {}
    @requests = []
    @steal = []
    @mutex = Mutex.new
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @thread = Thread.new { loop { Thread.new(@server.accept) { |client| handle(client) } } }
  end

  def url
    "http://127.0.0.1:#{@port}"
  end

  def stop
    @thread.kill
    @server.close
  end

  def add(id, project:, priority: 5, status: "pending", tags: [])
    @mutex.synchronize do
      @actions[id] = { "id" => id, "title" => "Title #{id}", "description" => "Do #{id}", "priority" => priority,
                       "project" => project, "status" => status, "tags" => tags }
    end
  end

  def lease(id, agent_id)
    @leases[id] = agent_id
  end

  def leased?(id)
    @leases.key?(id)
  end

  def calls(path)
    @requests.select { |request| request[:path] == path }
  end

  private

  def handle(client)
    method, target, = client.gets.split(" ")
    headers = {}
    while (line = client.gets) && line != "\r\n"
      key, value = line.chomp.split(": ", 2)
      headers[key.downcase] = value
    end
    body = headers["content-length"] ? JSON.parse(client.read(headers["content-length"].to_i)) : {}
    uri = URI(target)
    query = URI.decode_www_form(uri.query.to_s).to_h
    @mutex.synchronize { @requests << { method: method, path: uri.path, query: query, body: body, auth: headers["authorization"] } }
    status, json = authorized?(headers) ? @mutex.synchronize { route(method, uri.path, query, body) } : [401, { "error" => "unauthorized" }]
    payload = JSON.generate(json)
    client.write("HTTP/1.1 #{status} X\r\nContent-Type: application/json\r\nContent-Length: #{payload.bytesize}\r\nConnection: close\r\n\r\n#{payload}")
  ensure
    client.close
  end

  def authorized?(headers)
    @secret.nil? || headers["authorization"] == "Bearer #{@secret}"
  end

  def route(method, path, query, body)
    case [method, path]
    when ["GET", "/agentmemory/frontier"]
      open = @actions.values.select { |a| a["project"] == query["project"] && !%w[done cancelled].include?(a["status"]) }
      [200, { "success" => true, "frontier" => open.map { |a| { "action" => a, "score" => a["priority"] * 10, "blockers" => [], "leased" => @leases.key?(a["id"]) } } }]
    when ["POST", "/agentmemory/actions"]
      id = "act_#{@actions.size + 1}"
      @actions[id] = { "id" => id, "status" => "pending", "priority" => 5, "tags" => [] }.merge(body)
      [201, { "success" => true, "action" => @actions[id] }]
    when ["GET", "/agentmemory/actions/get"]
      [200, { "success" => true, "action" => @actions[query["actionId"]] }]
    when ["POST", "/agentmemory/leases/acquire"]
      acquire(body)
    when ["POST", "/agentmemory/leases/release"]
      release(body)
    when ["POST", "/agentmemory/actions/update"]
      action = @actions[body["actionId"]]
      return [200, { "success" => false, "error" => "action not found" }] unless action

      body.each { |key, value| action[key] = value unless key == "actionId" }
      [200, { "success" => true, "action" => action }]
    else
      [404, { "error" => "not found" }]
    end
  end

  def acquire(body)
    action = @actions[body["actionId"]]
    return [200, { "success" => false, "error" => "action is blocked" }] if action["status"] == "blocked"
    return [200, { "success" => false, "error" => "action already leased" }] if @steal.include?(action["id"]) || (@leases.key?(action["id"]) && @leases[action["id"]] != body["agentId"])

    @leases[action["id"]] = body["agentId"]
    action.merge!("status" => "active", "assignedTo" => body["agentId"])
    [200, { "success" => true }]
  end

  def release(body)
    return [200, { "success" => false, "error" => "no active lease found for this agent" }] unless @leases[body["actionId"]] == body["agentId"]

    @leases.delete(body["actionId"])
    action = @actions[body["actionId"]]
    action.merge!("status" => body["result"] ? "done" : "pending", "assignedTo" => nil) if action["status"] == "active" && action["assignedTo"] == body["agentId"]
    [200, { "success" => true, "released" => true }]
  end
end

class AgentMemoryLoopTest < Minitest::Test
  def setup
    @tmp = Dir.mktmpdir
    @home = File.join(@tmp, "home")
    FileUtils.mkdir_p(@home)
    @repo = File.join(@tmp, "myrepo")
    FileUtils.mkdir_p(@repo)
    git("init", "-q", "-b", "main")
    File.write(File.join(@repo, "README.md"), "hi\n")
    git("add", ".")
    git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "first")
    @root = File.realpath(@repo)
    @api = FakeAgentMemory.new
    @conductor_id = SecureRandom.uuid
    install_pstack("0.9.9", "0.10.1")
  end

  def teardown
    @api.stop
    FileUtils.rm_rf(@tmp)
  end

  def test_start_lists_the_queue_of_this_repository_only
    seed_queue
    out, _err, status = start_run

    assert_equal 0, status.exitstatus
    assert_match(/queue 2, plus 1 tagged needs-decision/, out)
    assert_operator out.index("by-name"), :<, out.index("by-path"), "the higher priority comes first"
    %w[other-repo blocked done].each { |id| refute_includes out, id }
  end

  def test_next_claims_the_best_action_and_prints_it
    seed_queue
    start_run
    out, _err, status = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    action = JSON.parse(out)
    assert_equal "by-name", action["id"]
    assert_equal "Do by-name", action["description"]
    assert_equal "agentmemory/by-name", action["branch"]
    assert_equal "active", @api.actions["by-name"]["status"]
    assert_match(/\Aagentmemoryloop-/, @api.actions["by-name"]["assignedTo"])
  end

  def test_next_skips_actions_that_another_agent_holds
    seed_queue
    @api.add("leased", project: @root, priority: 10)
    @api.lease("leased", "someone-else")
    @api.steal << "by-name"
    start_run
    out, _err, status = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    assert_equal "by-path", JSON.parse(out)["id"]
    refute(@api.calls("/agentmemory/leases/acquire").any? { |call| call[:body]["actionId"] == "leased" })
  end

  def test_next_returns_4_when_nothing_is_claimable_within_the_wait
    @api.add("other-repo", project: "other", priority: 9)
    start_run
    out, _err, status = claim("--wait", "1", "--interval", "1")

    assert_equal 4, status.exitstatus
    assert_match(/nothing to claim within 1 s/, out)
    assert_equal "pending", @api.actions["other-repo"]["status"]
  end

  def test_next_picks_up_an_action_created_while_it_waits
    start_run
    waiting = Thread.new { claim("--wait", "10", "--interval", "1") }
    sleep 1.5
    @api.add("late", project: @root)
    out, _err, status = waiting.value

    assert_equal 0, status.exitstatus
    assert_equal "late", JSON.parse(out)["id"]
  end

  def test_stop_ends_the_run_at_the_next_poll_without_claiming
    seed_queue
    start_run
    stop_out, _err, stop_status = run_loop("stop")
    out, _err, status = claim("--wait", "5")

    assert_equal 0, stop_status.exitstatus
    assert_match(/stop requested\nidle/, stop_out)
    assert_equal 3, status.exitstatus
    assert_empty @api.calls("/agentmemory/leases/acquire")
    assert_match(/stopped/, run_loop("status").first)
  end

  def test_finish_done_records_the_result_and_frees_the_watcher
    seed_queue
    start_run
    claim("--wait", "0")
    _out, _err, status = run_loop("finish", "by-name", "--status", "done", "--result", "Committed abc123 on agentmemory/by-name")

    assert_equal 0, status.exitstatus
    assert_equal "done", @api.actions["by-name"]["status"]
    assert_equal "Committed abc123 on agentmemory/by-name", @api.actions["by-name"]["result"]
    refute @api.leased?("by-name"), "the lease is released, so nothing holds a finished action"
    report = run_loop("status").first
    assert_match(/^idle$/, report)
    assert_match(/done by-name Title by-name: Committed abc123/, report)
  end

  def test_finish_blocked_keeps_the_action_out_of_the_queue
    seed_queue
    start_run
    claim("--wait", "0")
    run_loop("finish", "by-name", "--status", "blocked", "--result", "Which login provider should replace SSO?")
    out, = claim("--wait", "0")

    assert_equal "blocked", @api.actions["by-name"]["status"]
    assert_equal "by-path", JSON.parse(out)["id"]
  end

  def test_finish_of_an_unknown_action_fails
    start_run
    _out, err, status = run_loop("finish", "missing", "--status", "done", "--result", "x")

    assert_equal 1, status.exitstatus
    assert_match(/cannot update missing: action not found/, err)
  end

  def test_stop_release_returns_the_current_action_to_the_queue_and_ends_the_run
    seed_queue
    start_run(env: session(Process.pid))
    claim("--wait", "0")
    out, _err, status = run_loop("stop", "--release")

    assert_equal 0, status.exitstatus
    assert_match(/returned by-name to the queue/, out)
    assert_equal "pending", @api.actions["by-name"]["status"]
    assert_match(/, stopped .*\n.*\nidle$/, out)
    assert_equal 0, start_run(env: session(Process.ppid)).last.exitstatus, "another session starts without --force"
  end

  def test_start_refuses_the_run_of_another_open_session
    seed_queue
    start_run(env: session(Process.pid))
    claim("--wait", "0")
    _out, err, status = start_run(env: session(Process.ppid))

    assert_equal 5, status.exitstatus
    assert_match(/session session-#{Process.pid} \(pid #{Process.pid}\), which is still open, working on by-name/, err)
    assert_equal "active", @api.actions["by-name"]["status"], "the open session keeps its action"
  end

  def test_start_takes_over_the_run_of_a_closed_session
    seed_queue
    closed = closed_pid
    first, = start_run(env: session(closed))
    claim("--wait", "0")
    out, _err, status = start_run(env: session(Process.pid))

    assert_equal 0, status.exitstatus
    assert_match(/\Areplaced run #{first[/^run (\S+)/, 1]}\nreturned by-name to the queue\n/, out)
    assert_equal "pending", @api.actions["by-name"]["status"]
  end

  def test_start_in_the_same_session_replaces_its_run
    seed_queue
    start_run(env: session(Process.pid))
    claim("--wait", "0")
    out, _err, status = start_run(env: session(Process.pid))

    assert_equal 0, status.exitstatus
    assert_match(/returned by-name to the queue/, out)
  end

  def test_next_of_a_replaced_run_ends_without_claiming
    seed_queue
    start_run
    old_run = @run_id
    start_run("--force")
    out, _err, status = claim("--wait", "0", run: old_run)

    assert_equal 3, status.exitstatus
    assert_match(/run #{old_run} was replaced by #{@run_id}; this watcher ends/, out)
    assert_empty @api.calls("/agentmemory/leases/acquire")
    assert_equal 0, claim("--wait", "0").last.exitstatus, "the new run claims"
  end

  def test_status_and_push_see_that_the_runs_session_closed
    closed = closed_pid
    start_run(env: session(closed))
    pushed, = run_loop("push", "--title", "Later")

    assert_match(/^session session-#{closed} pid #{closed}, closed$/, run_loop("status").first)
    assert_match(/no watcher is running in this repository/, pushed)
  end

  def test_start_refuses_a_run_of_an_unknown_session_and_force_returns_its_claim
    seed_queue
    first, = start_run
    claim("--wait", "0")
    _out, err, refused = start_run
    forced_out, _err, forced = start_run("--force")

    assert_equal 5, refused.exitstatus
    assert_match(/a session that this script cannot check, working on by-name.*--force/, err)
    assert_equal 0, forced.exitstatus
    assert_match(/returned by-name to the queue/, forced_out)
    assert_equal "pending", @api.actions["by-name"]["status"]
    refute_equal first[/^run (\S+)/, 1], forced_out[/^run (\S+)/, 1]
  end

  def test_force_leaves_alone_an_action_the_earlier_run_already_finished
    seed_queue
    start_run
    claim("--wait", "0")
    @api.actions["by-name"]["status"] = "done"
    out, = start_run("--force")

    refute_match(/returned/, out)
    assert_equal "done", @api.actions["by-name"]["status"]
  end

  def test_push_queues_an_action_that_the_watcher_claims
    start_run
    out, _err, status = run_loop("push", "--title", "Add a CHANGELOG", "--description", "Create CHANGELOG.md.\nList 0.1.0.",
                                 "--priority", "8", "--tag", "docs", "--tag", "small")
    claimed, = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    assert_match(/act_1 queued for #{Regexp.escape(@root)}\nthe running watcher claims it/, out)
    assert_equal({ "title" => "Add a CHANGELOG", "description" => "Create CHANGELOG.md.\nList 0.1.0.", "priority" => 8,
                   "tags" => %w[docs small], "project" => @root, "createdBy" => "agentmemoryloop-push" },
                 @api.actions["act_1"].slice("title", "description", "priority", "tags", "project", "createdBy"))
    assert_equal "act_1", JSON.parse(claimed)["id"]
  end

  def test_push_without_a_run_says_no_watcher_is_running
    out, _err, status = run_loop("push", "--title", "Later")

    assert_equal 0, status.exitstatus
    assert_match(/no watcher is running in this repository/, out)
    assert_equal 5, @api.actions["act_1"]["priority"]
  end

  def test_push_with_an_agent_assigns_the_action_so_the_watcher_never_claims_it
    start_run
    out, _err, status = run_loop("push", "--title", "Conductor task", "--agent", "ws-1")

    assert_equal 0, status.exitstatus
    assert_match(%r{\Aact_1 assigned to ws-1 for #{Regexp.escape(@root)}\nworker .*/pstack/0\.10\.1/skills/poteto-mode/worker\.md\n\z}, out)
    assert_equal ["active", "ws-1"], @api.actions["act_1"].values_at("status", "assignedTo")
    assert_equal 4, claim("--wait", "0").last.exitstatus
  end

  def test_push_with_an_agent_without_pstack_creates_nothing
    FileUtils.rm_rf(File.join(@home, ".claude"))
    _out, err, status = run_loop("push", "--title", "Conductor task", "--agent", "ws-1")

    assert_equal 1, status.exitstatus
    assert_match(/pstack is not installed/, err)
    assert_empty @api.actions
  end

  def test_finish_needs_no_run
    run_loop("push", "--title", "Conductor task", "--agent", "ws-1")
    out, _err, status = run_loop("finish", "act_1", "--status", "done", "--result", "Merged #12")

    assert_equal 0, status.exitstatus
    assert_equal "act_1 done\n", out
    assert_equal ["done", "Merged #12"], @api.actions["act_1"].values_at("status", "result")
    assert_match(/no run in this repository/, run_loop("status")[1])
  end

  def test_finish_of_an_action_the_run_did_not_claim_leaves_the_run_alone
    seed_queue
    start_run
    claim("--wait", "0")
    pushed, = run_loop("push", "--title", "Conductor task", "--agent", "ws-1")
    id = pushed[/\A\S+/]
    _out, _err, status = run_loop("finish", id, "--status", "done", "--result", "Merged #12")
    report = run_loop("status").first

    assert_equal 0, status.exitstatus
    assert_equal "done", @api.actions[id]["status"]
    assert_match(/working on by-name/, report)
    assert_match(/^finished 0$/, report)
  end

  def test_a_repeated_finish_records_the_action_once
    seed_queue
    start_run
    claim("--wait", "0")
    2.times { run_loop("finish", "by-name", "--status", "done", "--result", "ok") }

    assert_match(/^finished 1$/, run_loop("status").first)
  end

  def test_requeue_returns_the_agents_action_to_the_queue
    start_run
    run_loop("push", "--title", "Conductor task", "--agent", "ws-1")
    out, _err, status = run_loop("requeue", "act_1", "--agent", "ws-1")
    claimed, = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    assert_equal "returned act_1 to the queue\n", out
    assert_equal "act_1", JSON.parse(claimed)["id"]
  end

  def test_requeue_leaves_alone_an_action_assigned_to_another_agent
    seed_queue
    start_run
    claim("--wait", "0")
    _out, err, status = run_loop("requeue", "by-name", "--agent", "ws-1")

    assert_equal 1, status.exitstatus
    assert_match(/by-name is not active for ws-1; left it alone/, err)
    assert_equal "active", @api.actions["by-name"]["status"]
    assert_match(/\Aagentmemoryloop-/, @api.actions["by-name"]["assignedTo"])
  end

  def test_start_after_a_stopped_run_needs_no_force
    start_run
    run_loop("stop")
    claim("--wait", "0")
    _out, _err, status = start_run

    assert_equal 0, status.exitstatus
    assert_equal 4, claim("--wait", "0").last.exitstatus, "the new run is not stopped"
  end

  def test_project_option_adds_a_project
    @api.add("shared", project: "agilecampus")
    _out, _err, status = start_run("--project", "agilecampus")
    out, = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    assert_equal "shared", JSON.parse(out)["id"]
  end

  def test_a_linked_worktree_shares_the_run_and_the_projects
    seed_queue
    start_run
    worktree = File.join(@tmp, "watcher")
    git("worktree", "add", "-q", worktree)
    out, _err, status = claim("--wait", "0", chdir: worktree)

    assert_equal 0, status.exitstatus
    assert_equal "by-name", JSON.parse(out)["id"]
    assert_match(/working on by-name/, run_loop("status").first)
  end

  def test_the_env_file_secret_wins_over_the_secret_file
    @api.secret = "from-env-file"
    agentmemory = File.join(@home, ".agentmemory")
    FileUtils.mkdir_p(agentmemory)
    File.write(File.join(agentmemory, ".env"), "OTHER=1\nAGENTMEMORY_SECRET=\"from-env-file\" # comment\n")
    File.write(File.join(agentmemory, "secret"), "from-secret-file\n")
    _out, _err, status = start_run

    assert_equal 0, status.exitstatus
    assert_equal ["Bearer from-env-file"], @api.requests.map { |request| request[:auth] }.uniq
  end

  def test_the_secret_file_is_used_when_nothing_else_is_set
    @api.secret = "from-secret-file"
    FileUtils.mkdir_p(File.join(@home, ".agentmemory"))
    File.write(File.join(@home, ".agentmemory", "secret"), "from-secret-file\n")

    assert_equal 0, start_run.last.exitstatus
  end

  def test_a_wrong_secret_fails_without_printing_it
    @api.secret = "right"
    out, err, status = start_run(env: { "AGENTMEMORY_SECRET" => "wrong-secret" })

    assert_equal 1, status.exitstatus
    assert_match(/HTTP 401 \(the secret does not match/, err)
    refute_includes out + err, "wrong-secret"
  end

  def test_the_secret_never_goes_over_plain_http_to_another_host
    _out, err, status = start_run(env: { "AGENTMEMORY_SECRET" => "s", "AGENTMEMORY_URL" => "http://memory.example.com:3111" })

    assert_equal 1, status.exitstatus
    assert_match(/refusing to send the AgentMemory secret over plain HTTP/, err)
    refute_match(/cannot reach/, err, "no request is attempted")
  end

  def test_start_fails_clearly_when_agentmemory_is_down
    _out, err, status = start_run(env: { "AGENTMEMORY_URL" => "http://127.0.0.1:#{closed_port}" })

    assert_equal 1, status.exitstatus
    assert_match(/cannot reach AgentMemory/, err)
  end

  def test_next_keeps_polling_through_an_outage
    start_run
    out, err, status = claim("--wait", "2", "--interval", "1", env: { "AGENTMEMORY_URL" => "http://127.0.0.1:#{closed_port}" })

    assert_equal 4, status.exitstatus
    assert_equal 1, err.scan("unreachable").size, "warns once, not on every poll"
    assert_match(/AgentMemory unreachable/, out)
  end

  def test_outside_a_git_repository_fails
    outside = File.join(@tmp, "plain")
    FileUtils.mkdir_p(outside)
    _out, err, status = run_loop("status", chdir: outside)

    assert_equal 1, status.exitstatus
    assert_match(/not inside a git repository/, err)
  end

  def test_usage_errors_exit_2
    assert_equal 2, run_loop("finish", "by-name", "--status", "done").last.exitstatus
    assert_equal 2, run_loop("finish", "by-name", "--status", "maybe", "--result", "x").last.exitstatus
    assert_equal 2, run_loop("watch").last.exitstatus
    assert_equal 2, run_loop("next", "--wait", "0").last.exitstatus, "next needs --run"
    assert_equal 2, run_loop("push", "--description", "no title").last.exitstatus
  end

  def test_requeue_without_an_id_or_an_agent_is_a_usage_error
    assert_equal 2, run_loop("requeue", "act_1").last.exitstatus
    assert_equal 2, run_loop("requeue", "--agent", "ws-1").last.exitstatus
  end

  def test_status_before_any_run_says_so
    _out, err, status = run_loop("status")

    assert_equal 1, status.exitstatus
    assert_match(/no run in this repository/, err)
  end

  def test_start_names_the_newest_pstack_worker_brief
    out, = start_run

    assert_match(%r{^worker .*/pstack/0\.10\.1/skills/poteto-mode/worker\.md$}, out)
  end

  def test_start_without_pstack_fails_before_recording_a_run
    FileUtils.rm_rf(File.join(@home, ".claude"))
    _out, err, status = start_run

    assert_equal 1, status.exitstatus
    assert_match(/pstack is not installed/, err)
    assert_match(/no run in this repository/, run_loop("status")[1])
  end

  def test_next_yields_to_a_message_that_waits_for_the_runs_conductor_session
    seed_queue
    start_run(env: in_conductor)
    queue_message
    out, _err, status = claim("--wait", "0")

    assert_equal 6, status.exitstatus
    assert_match(/\AA message waits for this Conductor session, so run #{@run_id} yields to it.*Do not start an agent now\..*resumes run #{@run_id}\.$/m, out)
    assert_empty @api.calls("/agentmemory/leases/acquire")
    assert_match(/^yielded at \S+ to a message for its session; `start` resumes it$/, run_loop("status").first)
  end

  def test_next_claims_when_no_message_waits_for_the_runs_conductor_session
    seed_queue
    start_run(env: in_conductor)
    queue_message(session_id: SecureRandom.uuid)
    queue_message(status: "ingested")
    out, err, status = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    assert_equal "by-name", JSON.parse(out)["id"]
    assert_empty err
  end

  def test_next_claims_with_one_warning_when_conductors_inbox_cannot_be_read
    changed = File.join(@tmp, "changed.db")
    sqlite(changed, "CREATE TABLE messages (id INTEGER)")
    start_run(env: in_conductor(db: changed))
    waiting = Thread.new { claim("--wait", "10", "--interval", "1") }
    sleep 2.5
    @api.add("late", project: @root)
    out, err, status = waiting.value

    assert_equal 0, status.exitstatus
    assert_equal "late", JSON.parse(out)["id"]
    assert_equal 1, err.scan("cannot read Conductor's inbox").size, "warns once, not on every poll"
  end

  def test_next_claims_when_conductors_database_is_missing
    seed_queue
    start_run(env: in_conductor(db: File.join(@tmp, "missing.db")))
    out, err, status = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    assert_equal "by-name", JSON.parse(out)["id"]
    assert_match(/cannot read Conductor's inbox.*unable to open database/, err)
  end

  def test_a_conductor_session_id_that_is_not_a_uuid_never_reaches_sql
    seed_queue
    start_run(env: in_conductor.merge("CONDUCTOR_SESSION_ID" => "x' OR '1'='1"))
    queue_message
    _out, err, status = claim("--wait", "0")

    assert_equal 0, status.exitstatus
    assert_empty err
  end

  def test_start_in_the_same_session_resumes_a_yielded_run
    seed_queue
    start_run(env: in_conductor)
    first = @run_id
    claim("--wait", "0")
    run_loop("finish", "by-name", "--status", "done", "--result", "Merged #1")
    queue_message
    claim("--wait", "0")
    deliver_messages
    out, _err, status = start_run("--project", "agilecampus", env: in_conductor)
    claimed, = claim("--wait", "0")
    report = run_loop("status").first

    assert_equal 0, status.exitstatus
    assert_match(/\Aresumed run #{first}\nrun #{first} watches .*, agilecampus\nworker /, out)
    assert_equal "by-path", JSON.parse(claimed)["id"]
    assert_match(/^finished 1\n  done by-name /, report)
    refute_match(/yielded/, report)
  end

  def test_start_in_another_open_session_refuses_a_yielded_run
    yield_run
    _out, err, status = start_run(env: in_conductor(Process.ppid))

    assert_equal 5, status.exitstatus
    assert_match(/which is still open/, err)
  end

  def test_start_replaces_the_yielded_run_of_a_closed_session
    yield_run(closed_pid)
    deliver_messages
    first = @run_id
    out, _err, status = start_run(env: in_conductor)

    assert_equal 0, status.exitstatus
    assert_match(/\Areplaced run #{first}\n/, out)
    refute_equal first, @run_id
  end

  def test_stop_ends_a_yielded_run_at_once
    yield_run
    out, _err, status = run_loop("stop")

    assert_equal 0, status.exitstatus
    assert_match(/\Arun \S+ started \S+, stopped \S+$/, out)
    refute_match(/yielded|stop requested/, out)
    assert_equal 0, start_run(env: session(Process.ppid)).last.exitstatus, "another session starts without --force"
  end

  def test_start_yields_at_once_while_a_message_waits_and_the_hook_restarts_it_after_delivery
    yield_run
    out, _err, status = start_run(env: in_conductor)
    waiting = turn_end
    deliver_messages

    assert_equal 6, status.exitstatus
    assert_match(/\Aresumed run (\S+)\n.*^A message waits for this Conductor session, so run \1 yields to it/m, out)
    assert_match(/^yielded at /, run_loop("status").first)
    assert_no_decision waiting, "the message still waits"
    assert_equal "block", JSON.parse(turn_end.first)["decision"]
  end

  def test_turn_end_asks_to_start_the_loop_again_once_the_message_was_delivered
    yield_run
    deliver_messages
    out, err, status = turn_end(env: in_conductor.merge("AGENTMEMORY_URL" => "http://127.0.0.1:#{closed_port}"))
    decision = JSON.parse(out)

    assert_equal [0, ""], [status.exitstatus, err]
    assert_equal "block", decision["decision"]
    assert_match(/\AThe agentmemoryloop of #{Regexp.escape(@root)} ended its agent at \S+, so that a waiting message/, decision["reason"])
    assert_match(/invoke the Skill tool with `fidstack:agentmemoryloop` and the argument `start`.*`stop` subcommand instead/, decision["reason"])
  end

  def test_turn_end_counts_an_unreadable_inbox_as_delivered_and_stays_quiet
    yield_run
    File.delete(inbox)
    out, err, status = turn_end

    assert_equal [0, ""], [status.exitstatus, err]
    assert_equal "block", JSON.parse(out)["decision"]
  end

  def test_turn_end_lets_the_turn_end_while_the_message_waits_or_the_hook_already_decided
    yield_run
    assert_no_decision turn_end, "the message still waits"
    deliver_messages
    assert_no_decision turn_end(stop_hook_active: true), "this turn already goes on because of the hook"
    assert_no_decision turn_end(env: in_conductor(Process.ppid)), "the run belongs to another session"
  end

  def test_turn_end_lets_the_turn_end_for_a_running_or_a_stopped_run
    start_run(env: in_conductor)
    assert_no_decision turn_end, "the run is running"
    queue_message
    claim("--wait", "0")
    deliver_messages
    run_loop("stop")
    assert_no_decision turn_end, "the run is stopped"
  end

  def test_turn_end_lets_the_turn_end_where_it_finds_no_run
    plain = File.join(@tmp, "plain")
    FileUtils.mkdir_p(plain)
    assert_no_decision turn_end, "no run in the repository"
    assert_no_decision turn_end(cwd: plain), "outside a git repository"
    assert_no_decision turn_end(input: "not json"), "input that is not JSON"
  end

  private

  def assert_no_decision(result, why)
    out, err, status = result
    assert_equal [0, "", ""], [status.exitstatus, out, err], why
  end

  # A Conductor session that the script sees: a Claude Code session, its Conductor id, and Conductor's database.
  def in_conductor(pid = Process.pid, db: inbox)
    session(pid).merge("CONDUCTOR_SESSION_ID" => @conductor_id, "CONDUCTOR_DB_PATH" => db)
  end

  # Conductor keeps a message here until the session's turn ends.
  def inbox
    @inbox ||= File.join(@tmp, "conductor.db").tap do |db|
      sqlite(db, "CREATE TABLE session_messages_inbox (id INTEGER PRIMARY KEY, session_id TEXT, delivery_mode TEXT, delivery_status TEXT)")
    end
  end

  def queue_message(session_id: @conductor_id, status: "pending")
    sqlite(inbox, "INSERT INTO session_messages_inbox (session_id, delivery_mode, delivery_status) VALUES ('#{session_id}', 'queue', '#{status}')")
  end

  def deliver_messages
    sqlite(inbox, "UPDATE session_messages_inbox SET delivery_status = 'ingested'")
  end

  def sqlite(db, sql)
    _out, err, status = Open3.capture3("sqlite3", db, sql)
    raise "sqlite3 #{sql}: #{err}" unless status.success?
  end

  # The agentmemoryloop agent of this Conductor session ends for a waiting message.
  def yield_run(pid = Process.pid)
    start_run(env: in_conductor(pid))
    queue_message
    claim("--wait", "0")
  end

  # Runs the Stop hook outside the repository, to show that it finds the run from the folder in its input.
  def turn_end(stop_hook_active: false, cwd: @root, env: in_conductor, input: nil)
    input ||= JSON.generate("session_id" => "session-#{Process.pid}", "cwd" => cwd, "hook_event_name" => "Stop",
                            "stop_hook_active" => stop_hook_active)
    run_loop("turn-end", env: env, chdir: @tmp, stdin_data: input)
  end

  def install_pstack(*versions)
    versions.each do |version|
      dir = File.join(@home, ".claude", "plugins", "cache", "pstack-claude", "pstack", version, "skills", "poteto-mode")
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, "worker.md"), "rules\n")
    end
  end

  def seed_queue
    @api.add("by-path", project: @root, priority: 5)
    @api.add("by-name", project: "myrepo", priority: 9)
    @api.add("other-repo", project: "other", priority: 10)
    @api.add("decide", project: @root, priority: 8, tags: ["needs-decision"])
    @api.add("blocked", project: @root, priority: 7, status: "blocked")
    @api.add("done", project: @root, priority: 6, status: "done")
  end

  # Starts a run and keeps its id, which next needs, as the agentmemoryloop agent does.
  def start_run(*args, **opts)
    out, err, status = run_loop("start", *args, **opts)
    @run_id = out[/^run (\S+)/, 1] if status.success?
    [out, err, status]
  end

  def claim(*args, run: @run_id, **opts)
    run_loop("next", "--run", run, *args, **opts)
  end

  # The Claude Code session that the script sees. A live pid stands for an open session.
  def session(pid)
    { "CLAUDE_PID" => pid.to_s, "CLAUDE_CODE_SESSION_ID" => "session-#{pid}" }
  end

  def closed_pid
    Process.spawn(RbConfig.ruby, "-e", "0").tap { Process.wait(it) }
  end

  def run_loop(*args, env: {}, chdir: @repo, stdin_data: "")
    base = ISOLATED_ENV.merge("HOME" => @home, "AGENTMEMORY_URL" => @api.url)
    Open3.capture3(base.merge(env), RbConfig.ruby, LOOP, *args, chdir: chdir, stdin_data: stdin_data)
  end

  def git(*args)
    out, err, status = Open3.capture3("git", *args, chdir: @repo)
    raise "git #{args.join(' ')}: #{err}" unless status.success?

    out
  end

  def closed_port
    server = TCPServer.new("127.0.0.1", 0)
    port = server.addr[1]
    server.close
    port
  end
end
