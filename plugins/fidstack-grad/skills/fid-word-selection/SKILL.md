---
name: fid-word-selection
description: Do a task, then find the words that the user dislikes in the changed lines with a script, and have one Sonnet subagent per file that has one, all in parallel, swap them for the preferred words. Use once for each task that changed code, comments, or docs, after the fid-writing-guide skill and before you finish or commit, even when the change is small and the user does not ask for it. Use it also before you write a commit message or a pull request description.
argument-hint: "[request]"
compatibility: Needs Ruby 4 or newer, and AgentMemory.
allowed-tools: Bash(sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh"), Bash(ruby "${CLAUDE_PLUGIN_ROOT}/skills/fid-word-selection/scripts/disliked_words.rb":*), Read(/${CLAUDE_PLUGIN_ROOT}/**)
---

!`sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh"`

# Word selection

Request: $ARGUMENTS

1. If there is a request and it is not done yet, do it now, as you would without this skill. Without a request, the task is the work of this conversation. Finish it, and wait for every subagent that still changes files. If the `fid-writing-guide` skill is also due for this task, use it first and finish it, because it edits the same files.
2. If the task changed files, look for disliked words from the project's folder:

   ```sh
   ruby "${CLAUDE_PLUGIN_ROOT}/skills/fid-word-selection/scripts/disliked_words.rb"
   ```

   It fails when it finds one, and prints a line for each file, `path | lines | words`, with the text of these lines below it. It reads everything that changed since the branch started. If the task started later, add `--since` and the commit that it started from. Outside a git repository, add the files that the task changed.
3. Leave out lines that the task did not change, such as someone's unfinished work, and generated files, lockfiles, and vendored code. Leave out nothing else, because the subagents decide which uses are fine. If no line is left, go to step 8.
4. Copy the files that are left to a new temporary folder, so that you can see later what the pass changed.
5. Start one subagent for each file that is left with the Agent tool, all in one message, so that they run in parallel:
   - description: `word selection: ` and the file's name
   - subagent_type: `fidstack-grad:fid-word-selection`. Leave out model and effort, because the agent's definition decides them.
   - run_in_background: false, if the Agent tool has that parameter
   - prompt: `FILE:` and the file's `path | lines | words`, then `OTHER FILES:` and the same line of each other file

   Don't make batches. If Claude Code refuses some with `Concurrent subagent limit reached`, start those after the running ones finish.
6. Wait until every subagent has reported, and change no file before that. If a subagent can't start, fails, or ends without a report, look at what it already changed, and finish its file yourself with [its instructions](../../agents/fid-word-selection.md).
7. Consolidate the edits. The subagents did not see each other's work, so the files can be broken until you finish this step. Compare each file with its copy to see what the pass changed:
   - For each name, heading, or anchor that a report says changed, search the whole project for the old one, and update every use in the lines that the task changed. If a use is anywhere else, or if other code can rely on the old one, such as a public API, undo that change in every file.
   - Where the files now use different words for the same thing, use one preferred word in all of them.
   - Keep every preferred word as it is, such as `in verbatim`, also when it sounds unusual to you. The user chose it.
   - Do what the reports left for you. If a name must match its file's name, such as a class in Rails, change both, but only if the task created the file.
   - Undo each edit, also your own, that changes what the code does, or that changes a line that the task did not change.
   - Run the script of step 2 again. Each word that it still finds must be fine by a report, or be in a name that has to stay.
   - If the project has tests or other checks, run them. Then read the final diff.
8. Check the text that is not in a file, such as a commit message or a pull request description. Write it to a temporary file, and send it from there only if the script finds nothing:

   ```sh
   ruby "${CLAUDE_PLUGIN_ROOT}/skills/fid-word-selection/scripts/disliked_words.rb" MESSAGE_FILE && git commit -F MESSAGE_FILE
   ```

   If it finds a word, read that word's file in [disliked/](disliked), fix the text yourself, and send it. Send it as it is if the use is fine. This needs no subagent.
9. If the pass changed something, tell the user in one sentence what. Then go on with what is left, such as the commit. Each task gets one pass, so don't use this skill again for the edits of the pass, or for a fix that you make after it. Do step 8 for each later message.
