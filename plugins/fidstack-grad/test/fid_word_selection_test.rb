# Runs the script of the fid-word-selection skill on temporary files and git repositories, and checks its word files and agent.
#
#   rake test

require "minitest/autorun"
require "fileutils"
require "open3"
require "tmpdir"
require "yaml"

class FidWordSelectionTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  SKILL = File.join(ROOT, "skills/fid-word-selection")
  SCRIPT = File.join(SKILL, "scripts/disliked_words.rb")
  WORDS = Dir.glob(File.join(SKILL, "disliked/*.md")).to_h { |path| [File.basename(path, ".md"), YAML.load_file(path)] }

  def setup
    @project = File.realpath(Dir.mktmpdir("word-selection-"))
    @env = { "HOME" => @project, "GIT_CONFIG_GLOBAL" => File.join(@project, ".git/test-config"), "GIT_CONFIG_NOSYSTEM" => "1", "LC_ALL" => "C" }
  end

  def teardown = FileUtils.rm_rf(@project)

  def write(path, text)
    path = File.join(@project, path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
    path
  end

  def git(*arguments)
    output, status = Open3.capture2e(@env, "git", *arguments, chdir: @project)
    assert status.success?, output
    output.chomp
  end

  def commit
    git("add", "-A")
    git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-qm", "Change")
  end

  def start_repository(files = {})
    git("init", "-q", "-b", "main")
    files.each { |path, text| write(path, text) }
    commit if files.any?
  end

  def run_script(*arguments, folder: @project)
    output, status = Open3.capture2e(@env, RbConfig.ruby, SCRIPT, *arguments, chdir: folder)
    [output.force_encoding("UTF-8"), status.success?]
  end

  # { "app/query.rb" => [[3, 9], ["hold", "settle"]] }
  def found(*arguments, folder: @project)
    output, passed = run_script(*arguments, folder:)
    files = output.scan(/^(\/.+) \| lines ([\d, ]+) \| (.+)$/).to_h do |path, lines, words|
      [path.delete_prefix("#{@project}/"), [lines.split(", ").map(&:to_i), words.split(", ")]]
    end
    assert_equal files.empty?, passed, output
    files
  end

  # { "holdRow" => ["hold"], "threshold" => [] }
  def words_in(*texts)
    files = found(*texts.each_with_index.map { |text, index| write("#{index}.txt", text) })
    texts.each_with_index.to_h { |text, index| [text, files.dig("#{index}.txt", 1) || []] }
  end

  def assert_finds(word, texts) = assert_equal(texts.to_h { |text| [text, [word]] }, words_in(*texts))
  def assert_finds_nothing(texts) = assert_equal(texts.to_h { |text| [text, []] }, words_in(*texts))

  def test_finds_every_form_of_every_word
    WORDS.each do |word, file|
      assert_finds word, file["forms"].split(", ").flat_map { |form| [form, form.upcase, form.capitalize] }.map { |form| "It #{form}, then." }
    end
  end

  def test_finds_words_inside_names
    { "settle" => %w[settlePendingQuery settle_pending_query SettlePendingQuery SETTLE_PENDING query-settled @settled XMLSettled],
      "hold" => %w[holdOriginalPayload payloadHeld is_holding HOLDS hold2],
      "seed" => %w[seedLegacyUsers SeedLegacyUsers db/seeds.rb],
      "shape" => %w[rowShape row_shapes] }.each { |word, names| assert_finds word, names }
  end

  def test_does_not_find_other_words
    assert_finds_nothing %w[threshold placeholder folder household withhold unfold scaffold behold settlement holder seedling reshape shapely
                            remodel supermodel collapsible Threshold PLACEHOLDER row_placeholder folderPath words bytes]
  end

  # The subagent decides which uses are fine, so the script reports these too.
  def test_reports_uses_that_can_be_fine
    uses = { "settlePaymentNow" => ["settle"], "holdBalance" => ["hold"], "db/seeds.rb" => ["seed"], "form_with model: user" => ["model"] }
    assert_equal uses, words_in(*uses.keys)
  end

  def test_finds_phrases_in_text_and_names
    assert_finds "word-by-word", ["copy it word by word.", "Word-by-Word", "WORD FOR WORD", "word\u2011by\u2011word", "word_by_word", "wordByWord", "WordForWord", "WORD_BY_WORD"]
    assert_finds "byte-for-byte", ["copy it byte for byte.", "Byte-for-byte", "byte by byte", "byte_for_byte", "copyByteForByte"]
  end

  def test_finds_phrases_across_a_line_break
    { "Copy it byte for\nbyte." => [1, 2], "\n  # Copy it byte\n  # for byte.\n" => [2, 3], "/**\n * Copy it byte\n * for\n * byte.\n */" => [2, 3, 4],
      "> Copy it byte-\r\n> for-byte." => [1, 2] }.each do |text, lines|
      assert_equal({ "text.txt" => [lines, ["byte-for-byte"]] }, found(write("text.txt", text)), text)
    end
  end

  def test_does_not_find_a_phrase_across_punctuation
    assert_finds_nothing ["Read a byte. For byte 2, stop.", "word, by word", "word by words", "a word for the word", "byte for (byte)"]
  end

  def test_reads_only_the_changed_lines_of_a_branch
    start_repository("old.rb" => "settle\none\ntwo\nthree\nhold\n", "same.rb" => "settle\n", "gone.rb" => "settle\n")
    git("switch", "-qc", "task")
    write("old.rb", "settle\none\nseed\nthree\nhold\n")
    commit
    write("old.rb", "settle\none\nseed\nthree\nhold\nshape\n")
    File.delete(File.join(@project, "gone.rb"))
    write("new/my file.rb", "a\nfold\n")
    write("new/é \"q\".rb", "model\n")
    git("add", "new/é \"q\".rb")

    expected = { "old.rb" => [[3, 6], %w[seed shape]], "new/my file.rb" => [[2], ["fold"]], "new/é \"q\".rb" => [[1], ["model"]] }
    assert_equal expected, found
    assert_equal expected, found(folder: File.join(@project, "new"))
    assert_equal expected.merge("old.rb" => [[6], ["shape"]]), found("--since", "HEAD")
  end

  def test_compares_with_the_remote_branch_when_there_is_one
    start_repository("a.rb" => "settle\n")
    git("update-ref", "refs/remotes/origin/main", "HEAD")
    write("a.rb", "settle\nhold\n")
    commit
    assert_equal({ "a.rb" => [[2], ["hold"]] }, found)
  end

  def test_works_before_the_first_commit
    start_repository
    write("staged.rb", "hold\n")
    git("add", "staged.rb")
    write("untracked.rb", "seed\n")
    assert_equal({ "staged.rb" => [[1], ["hold"]], "untracked.rb" => [[1], ["seed"]] }, found)
  end

  def test_ignores_the_git_settings_of_the_user
    start_repository("a.rb" => "one\nseed\n")
    { "diff.mnemonicPrefix" => "true", "color.ui" => "always", "diff.external" => "false", "diff.interHunkContext" => "9" }.each { |key, value| git("config", key, value) }
    write("a.rb", "one\n++ b/other.rb\nseed\nhold\n")
    assert_equal({ "a.rb" => [[4], ["hold"]] }, found)
  end

  def test_reports_a_phrase_when_the_task_changed_a_part_of_it
    start_repository("a.md" => "Copy it byte for\nword.\n")
    write("a.md", "Copy it byte for\nbyte.\n")
    assert_equal({ "a.md" => [[1, 2], ["byte-for-byte"]] }, found)
  end

  def test_skips_ignored_and_binary_files_and_links
    start_repository(".gitignore" => "ignored.rb\n")
    write("ignored.rb", "hold\n")
    write("image.png", "\x89PNG\0hold\n")
    File.symlink(SCRIPT, File.join(@project, "link.rb"))
    assert_empty found
  end

  def test_shows_the_text_of_each_line
    path = write("message.txt", "Fix\n\n  It settles the query.  \n")
    assert_equal [<<~TEXT, false], run_script("message.txt")
      Disliked words in message.txt:

      #{path} | lines 3 | settle
        3: It settles the query.
    TEXT
  end

  def test_says_when_there_is_nothing
    write("message.txt", "Fix the threshold\n")
    assert_equal ["No disliked words in message.txt.\n", true], run_script("message.txt")
  end

  def test_fails_when_it_cannot_look
    ["missing.txt", "--unknown", "--since"].each { |argument| refute run_script(argument).last, argument }
    output, passed = run_script
    refute passed
    assert_includes output, "not a git repository"
  end

  def test_the_agent_runs_on_sonnet_and_cannot_loop
    assert_includes File.read(File.join(SKILL, "SKILL.md")), "subagent_type: `fidstack-grad:fid-word-selection`"

    agent = YAML.load_file(File.join(ROOT, "agents/fid-word-selection.md"))
    assert_equal "fid-word-selection", agent["name"]
    assert_equal "sonnet", agent["model"]
    # The directive of fidstack-personal reaches this agent too, and tells Claude to use the skill.
    assert_equal %w[Bash Edit Read], agent["tools"].split(", ").sort
  end
end
