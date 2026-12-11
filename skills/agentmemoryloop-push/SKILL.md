---
name: agentmemoryloop-push
description: Queue a task as an AgentMemory action for the current repository, so that the agentmemory-watch loop picks it up and ships it as a merged pull request. Use for /agentmemoryloop-push, and whenever the user wants to add, queue, or hand off a task to the AgentMemory loop or the background watcher.
compatibility: Needs the agentmemoryloop skill installed in the same skills folder.
---

# Push an action

Read [../agentmemoryloop/SKILL.md](../agentmemoryloop/SKILL.md) first. It defines SCRIPT, the priorities, and the tags that the loop skips.

1. Write one action for each independent task in the request. An agent that cannot see this conversation does the action, so the description must contain everything it needs:
   - the goal, and how to tell that it is done
   - the files, commands, and decisions from this conversation that apply
   - anything it must not change

   Make the title an imperative sentence under 80 characters. Fill gaps from the conversation and the code instead of asking.
2. Run the script once per action:

   ```sh
   ruby SCRIPT push --title "TITLE" --description "$(cat <<'EOF'
   DESCRIPTION
   EOF
   )"
   ```

   - Add `--priority N` when the user gives an urgency.
   - Add `--tag TAG` for each tag. Add `--tag needs-decision` to park the action.
3. Report each action's id and title, and the script's last line. That line says whether a running watcher will claim the action. If none runs, mention `/agentmemoryloop-start`.
