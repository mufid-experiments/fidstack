---
name: fid-writing-guide
description: Do a task, then have one Sonnet subagent adjust the files that the task changed to the user's writing guide. Use once for each task that changed code, comments, or docs, after the last change and before you finish or commit, even when the change is small and the user does not ask for it.
argument-hint: "[request]"
compatibility: Needs Ruby 4 or newer, and AgentMemory.
allowed-tools: Bash(sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh")
---

!`sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh"`

# Writing guide

Request: $ARGUMENTS

1. If there is a request and it is not done yet, do it now, as you would without this skill. In a git repository, run `git status --short` before you change a file, so that you know which changes were there before. Without a request, the task is the work of this conversation. Finish it, and wait for every subagent that still changes files.
2. List the files that the task created, changed, or committed on its branch, including untracked files. Leave out generated files, lockfiles, and vendored code. If no file is left, say so in a few words, and stop here.
3. Write CHANGES, with one line for each file: its absolute path, and the numbers of the lines that the task changed, or `whole file` if the task created it. If the file also has uncommitted changes from before the task, add their line numbers as lines to leave alone.
4. Start one subagent with the Agent tool, and wait for its report:
   - description: `writing guide pass`
   - subagent_type: `fidstack-grad:fid-writing-guide`. Leave out model and effort, because the agent's definition decides them.
   - run_in_background: false, if the Agent tool has that parameter
   - prompt: CHANGES

   If you cannot start a subagent, follow [its instructions](../../agents/fid-writing-guide.md) yourself.
5. Look at the diff. Undo each edit of the subagent that changes what the code does, or that changes a line outside CHANGES. If the project has tests, run them again.
6. Tell the user in one sentence what the pass changed. Then go on with what is left, such as the commit. Each task gets one pass, so don't use this skill again for the edits of the pass, or for a fix that you make after it.
