---
name: fid-writing-guide
description: Do a task, then have one Sonnet subagent per changed file, all in parallel, adjust the files to the user's writing guide, and consolidate their edits. Use once for each task that changed code, comments, or docs, after the last change and before you finish or commit, even when the change is small and the user does not ask for it.
argument-hint: "[request]"
compatibility: Needs Ruby 4 or newer, and AgentMemory.
allowed-tools: Bash(sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh")
---

!`sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh"`

# Writing guide

Request: $ARGUMENTS

1. If there is a request and it is not done yet, do it now, as you would without this skill. In a git repository, run `git status --short` before you change a file, so that you know which changes were there before. Without a request, the task is the work of this conversation. Finish it, and wait for every subagent that still changes files.
2. List the files that the task created, changed, or committed on its branch, including untracked files. Leave out generated files, lockfiles, and vendored code. If no file is left, say so in a few words, and stop here.
3. Write CHANGES, with one line for each file: its absolute path, and the numbers of the lines that the task changed, or `whole file` if the task created it. If the file also has uncommitted changes from before the task, add their line numbers as lines to leave alone. Then copy the files to a new temporary folder. The pass moves lines, so the numbers fit only these copies, and `git diff` can't tell the edits of the pass from the task's own uncommitted changes.
4. Start one subagent for each line of CHANGES with the Agent tool, all in one message, so that they run in parallel:
   - description: `writing guide: ` and the file's name
   - subagent_type: `fidstack-grad:fid-writing-guide`. Leave out model and effort, because the agent's definition decides them.
   - run_in_background: false, if the Agent tool has that parameter
   - prompt: `FILE:` and that line, then `OTHER FILES:` and the other lines of CHANGES

   Don't make batches. If Claude Code refuses some with `Concurrent subagent limit reached`, start those after the running ones finish.
5. Wait until every subagent has reported, and change no file before that. If a subagent can't start, fails, or ends without a report, look at what it already changed, and finish its file yourself with [its instructions](../../agents/fid-writing-guide.md).
6. Consolidate the edits. The subagents did not see each other's work, so the files can be broken until you finish this step. Compare each file with its copy to see what the pass changed:
   - For each name, heading, or anchor that a report says changed, search the whole project for the old one, and update every use in the lines that the task changed. If a use is anywhere else, such as in a line to leave alone, or if other code can rely on the old one, such as a public API, undo that change in every file.
   - Where the files now use different words for the same thing, use one word in all of them.
   - Do what the reports left for another file, if it follows the guide.
   - Undo each edit, also your own, that changes what the code does, or that changes a line that the task did not change.
7. If the project has tests or other checks, run them. Then read the final diff.
8. Tell the user in one or two sentences what the pass changed. Then go on with what is left, such as the `fid-word-selection` skill and the commit. Each task gets one pass, so don't use this skill again for the edits of the pass, or for a fix that you make after it.
