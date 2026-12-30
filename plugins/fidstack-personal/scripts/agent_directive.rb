# Adds the user's directive to Claude's context, in place of a ~/.claude/CLAUDE.md.
# SessionStart does not reach subagents, so hooks.json also runs this script on SubagentStart, which accepts only JSON.
#
# It uses no gems and no syntax newer than Ruby 2.6, for the reason that check_ruby_update.rb gives.

require "json"

INTRODUCTION = "The user's own instructions for all projects. They override default behavior. Follow them exactly as written."
DIRECTIVE = Dir.glob(File.expand_path("../directive/*.md", __dir__)).sort
# /setup-pstack writes this file, and expects CLAUDE.md to include it.
PSTACK_MODELS = File.join(ENV["CLAUDE_CONFIG_DIR"] || File.join(Dir.home, ".claude"), "pstack-models.md")

files = DIRECTIVE + [PSTACK_MODELS].select { |path| File.file?(path) }
context = [INTRODUCTION, *files.map { |path| File.read(path, encoding: "UTF-8").strip }].join("\n\n")
event = JSON.parse($stdin.read).fetch("hook_event_name")
puts JSON.generate(hookSpecificOutput: { hookEventName: event, additionalContext: context })
