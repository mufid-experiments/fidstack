# Push an action

The request is everything after `push`, together with this conversation. Words such as `new task:` only phrase it.

1. Write one action for each independent task in the request. An agent that cannot see this conversation does the action, so the description must contain everything it needs:
   - the goal, and how to tell that it is done
   - the files, commands, and decisions from this conversation that apply
   - anything it must not change

   Make the title an imperative sentence under 80 characters. Start the description with one to three plain sentences that tell a human what to do and why. If you have both the AgentMemory MCP tools and the `fidstack-grad:agentmemory-format` skill, use its format for actions. Fill gaps from the conversation and the code instead of asking.
2. Inside Conductor, follow [Start a Conductor workspace](#start-a-conductor-workspace) instead of steps 3 and 4. You are inside Conductor when `CONDUCTOR_IS_LOCAL` is `1` and Conductor's `CreateWorkspace` tool is available, even as a deferred tool. An action tagged `needs-decision` still takes steps 3 and 4, because it waits for the user.
3. Run the script once per action:

   ```sh
   ruby SCRIPT push --title "TITLE" --description "$(cat <<'EOF'
   DESCRIPTION
   EOF
   )"
   ```

   - Add `--priority N` when the user gives an urgency.
   - Add `--tag TAG` for each tag. Add `--tag needs-decision` to park the action.
4. Report each action's id and title, and the script's last line. That line says whether a running watcher will claim the action. If none runs, mention `/fidstack-exp:agentmemoryloop start`.

## Start a Conductor workspace

The workspace's first session does the action, records the outcome in AgentMemory, and reports it to this session, so the action ends as it does in the loop. Do steps 1 to 3 once per action.

1. Generate three UUIDs for WORKSPACE_ID, SESSION_ID, and MESSAGE_ID:

   ```sh
   ruby -rsecurerandom -e '3.times { puts SecureRandom.uuid }'
   ```
2. Run the push command of step 3 above with `--agent conductor-workspace-WORKSPACE_ID` added. The script assigns the action to that agent, so no watcher claims it. Its first line starts with the action id, and its `worker` line gives WORKER.
3. Call `CreateWorkspace` with these values:
   - workspaceId: WORKSPACE_ID
   - firstSession: sessionId SESSION_ID, messageId MESSAGE_ID, agent `claude`, and the text of [workspace.md](workspace.md) as message. Replace WORKER, SCRIPT, ID, TITLE, PRIORITY, and DESCRIPTION in that text, and leave the `<...>` values for the workspace's agent. PRIORITY is 5 unless you passed `--priority`.
4. After the last `CreateWorkspace` call, call `GetWorkspaces` with every WORKSPACE_ID. Return an action to the queue when its `CreateWorkspace` call failed, or when its workspace is `failed` or listed in `missingIds`:

   ```sh
   ruby SCRIPT requeue ID --agent conductor-workspace-WORKSPACE_ID
   ```
5. Report each action's id, title, and the workspace's `deepLink`. For a requeued action, report the failure instead of a link, say that the action waits in the queue, and mention `/fidstack-exp:agentmemoryloop start`.
