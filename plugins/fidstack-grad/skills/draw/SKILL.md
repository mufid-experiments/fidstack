---
name: draw
description: Explain something to the user with a picture. Use whenever a picture would explain something better than text, such as a diagram, a layout, a flow, or a comparison, even when the user does not ask for a drawing.
compatibility: Needs Ruby 4 or newer, AgentMemory, and librsvg's rsvg-convert.
allowed-tools: Bash(sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh")
---

!`sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh"`

# Draw

Explain an idea with one or more pictures. A subagent draws each picture as an SVG file in a style, renders it to a PNG with `rsvg-convert`, and checks the PNG. You show the PNGs to the user.

1. Run `command -v rsvg-convert`. If it prints nothing, stop and tell the user to install it with `brew install librsvg`.
2. Run `printenv CONDUCTOR_WORKSPACE_PATH`. If it prints a path, you run inside Conductor. Then pick DIR, the folder for the drawings. Never put drawings in the tracked repository.
   - Inside Conductor, DIR is `$CONDUCTOR_WORKSPACE_PATH/.context/draw`. Conductor keeps `.context/` out of git.
   - Otherwise, run `mktemp -d` once, and use its output as DIR for the whole conversation.

   Run `mkdir -p DIR`.
3. Write SUBJECT, the brief for the drawing. The subagent cannot see this conversation, so SUBJECT must contain everything that it draws: the idea, every name and label, and how the parts relate. When the idea is easier to follow in several pictures, such as one per step, or a before and an after, say which pictures to draw.
4. Pick the style. Each file in [styles/](styles/) is one style, named after the file without `.md`.
   1. If the user names a style, use it. If no file has that name, tell the user the names of the styles, and go on to the next rule.
   2. Otherwise, use `mono` when the picture is a diagram: boxes and arrows, a flow, an architecture, a sequence, or a state machine.
   3. Otherwise, use `default`.

   STYLE is the absolute path of the style's file. Tell the user the style in one line. When the user did not name it, say why you picked it, such as "Drawing in mono, because this is a diagram."
5. Start the drawing agent with the Agent tool, and wait for its report:
   - description: `draw` and a few words about the subject
   - subagent_type: if the Agent tool lists a type named `draw`, or one that ends in `:draw`, such as the plugin's `fidstack-grad:draw` or the user's own `~/.claude/agents/draw.md`, use it. Otherwise, use `general-purpose`.
   - With a `draw` type, leave out model and effort, so that the agent's definition decides them.
   - With `general-purpose`, set model `sonnet` and effort `xhigh`.
   - prompt: the text of [references/drawer.md](references/drawer.md), with DIR, SUBJECT, and STYLE replaced

   If your agent cannot start a subagent, follow [references/drawer.md](references/drawer.md) yourself, with the same DIR, SUBJECT, and STYLE.
6. If the report has a `FAILED` line, tell the user the reason. Show each picture that the report lists, in its order:
   - Inside Conductor, put the picture in your reply as `![CAPTION](<PATH>)`, with the absolute PATH from the report. Conductor shows an image only in this form. Do not open the picture in another app.
   - Otherwise, give PATH. On macOS, also run `open -a Preview PATH...` once, with every PATH from the report, so that the pictures open without the user looking for the files.

   Next to each picture, explain in a sentence or two what it shows.
7. When the user asks for a change, write a new SUBJECT with the change and the path of the SVG to change, and go back to step 5. The SVG has the PNG's path, with `.svg` in place of `.png`. Keep the same STYLE, unless the user asks for another style. Then pick it with step 4, and tell the user.
