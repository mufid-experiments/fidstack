# Finds the user's disliked words and phrases in the lines that a task changed. It needs no model.
#
#   ruby disliked_words.rb                  the lines that changed since the branch started, committed or not, and
#                                           every untracked file of this git repository
#   ruby disliked_words.rb --since COMMIT   the same, since COMMIT
#   ruby disliked_words.rb FILE...          every line of these files, such as a commit message
#
# It fails when it finds a word, so that `&&` stops the command that follows.
# Each file in ../disliked is one word or phrase, and its `forms` are what the script looks for.

require "open3"
require "optparse"
require "strscan"
require "yaml"

FORMS = Dir.glob(File.expand_path("../disliked/*.md", __dir__)).each_with_object({}) do |path, forms|
  YAML.safe_load_file(path).fetch("forms").split(",").each { |form| forms[form.split] = File.basename(path, ".md") }
end
FORM_SIZES = FORMS.keys.map(&:size).uniq

# A word of a sentence, or a part of a camelCase, snake_case, or kebab-case name.
WORD = /[[:upper:]]+(?![[:lower:]])|[[:upper:]]?[[:lower:]]+/
# What can be between the words of a phrase, also where a comment goes on in the next line.
INSIDE_PHRASE = %r{\A[[:space:]\p{Pd}_#/*>]*\z}

Word = Data.define(:text, :line, :follows)
Match = Data.define(:disliked, :lines)

def git(*arguments)
  output, errors, status = Open3.capture3("git", *arguments)
  abort errors unless status.success?
  output.force_encoding("UTF-8").scrub
end

def branch_start
  %w[origin/HEAD origin/main origin/master main master HEAD].each do |ref|
    commit, status = Open3.capture2("git", "merge-base", "HEAD", ref, err: File::NULL)
    return commit.chomp if status.success?
  end
  git("hash-object", "-t", "tree", File::NULL).chomp # A repository without commits
end

# The indicators make sure that only a header starts with +++.
DIFF = ["-c", "core.quotePath=false", "diff", "--unified=0", "--inter-hunk-context=0", "--no-prefix", "--no-relative",
        "--no-color", "--no-ext-diff", "--no-textconv", "--output-indicator-new= ", "--output-indicator-old= "].freeze

def changed_lines(since)
  root = git("rev-parse", "--show-toplevel").chomp
  changes = Hash.new { |files, path| files[path] = Set.new }
  path = nil
  git("-C", root, *DIFF, since, "--").each_line do |line|
    case line
    when /\A\+\+\+ (".+")/ then path = YAML.safe_load($1)
    when /\A\+\+\+ ([^\t\n]+)/ then path = $1
    when /\A@@ \S+ \+(\d+)(?:,(\d+))? @@/ then changes[path].merge($1.to_i...($1.to_i + ($2 || 1).to_i))
    end
  end
  git("-C", root, "ls-files", "--others", "--exclude-standard", "-z").split("\0").each { |file| changes[file] = (1..) }
  changes.transform_keys { |file| File.join(root, file) }.select { |file, _| File.file?(file) && !File.symlink?(file) }
end

def words(text)
  scanner = StringScanner.new(text)
  line = 1
  words = []
  until scanner.eos?
    gap = scanner.scan(/[^[:upper:][:lower:]]*/)
    line += gap.count("\n")
    word = scanner.scan(WORD)
    words << Word.new(word.downcase, line, gap.match?(INSIDE_PHRASE)) if word
  end
  words
end

def matches(text)
  words = words(text)
  words.each_index.flat_map do |index|
    FORM_SIZES.filter_map do |size|
      phrase = words[index, size]
      disliked = FORMS[phrase.map(&:text)]
      Match.new(disliked, phrase.first.line..phrase.last.line) if disliked && phrase.drop(1).all?(&:follows)
    end
  end
end

def report(path, changed)
  text = File.read(path, encoding: "UTF-8").scrub
  return if text.include?("\0")

  found = matches(text).select { |match| match.lines.any? { |line| changed.include?(line) } }
  return if found.empty?

  numbers = found.flat_map { |match| match.lines.to_a }.uniq
  texts = text.lines
  ["#{path} | lines #{numbers.join(", ")} | #{found.map(&:disliked).uniq.sort.join(", ")}",
   *numbers.map { |number| "  #{number}: #{texts[number - 1].strip[0, 160]}" }].join("\n")
end

begin
  since = nil
  files = OptionParser.new { |options| options.on("--since COMMIT") { |commit| since = commit } }.parse(ARGV)
  if files.empty?
    since ||= branch_start
    place = "the lines that changed since #{since[0, 12]}, committed or not, and in untracked files"
    changes = changed_lines(since)
  else
    place = files.join(", ")
    changes = files.to_h { |file| [File.expand_path(file), (1..)] }
  end
  reports = changes.filter_map { |path, changed| report(path, changed) }
rescue OptionParser::ParseError, SystemCallError => error
  abort error.message
end

if reports.empty?
  puts "No disliked words in #{place}."
else
  puts "Disliked words in #{place}:", *reports.flat_map { |report| ["", report] }
  exit 1
end
