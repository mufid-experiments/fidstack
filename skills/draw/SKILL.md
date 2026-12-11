---
name: draw
description: Explain something to the user with a picture. A Sonnet subagent draws the picture as an SVG, renders it to a PNG with rsvg-convert, checks the PNG, and reports back. Use for /draw, and whenever a picture would explain something better than text, such as a diagram, a layout, a flow, or a comparison, even when the user does not ask for a drawing.
compatibility: Needs librsvg's rsvg-convert, which `brew install librsvg` installs. Draws in a Claude Code subagent, or in the agent itself when it cannot start one. Shows the pictures inline in Conductor. Elsewhere, gives their paths and opens them in Preview on macOS.
---

# Draw

Explain an idea with one or more pictures. A subagent draws each picture as an SVG file, renders it to a PNG with `rsvg-convert`, and checks the PNG. You show the PNGs to the user.

1. Run `command -v rsvg-convert`. If it prints nothing, stop and tell the user to install it with `brew install librsvg`.
2. Run `printenv CONDUCTOR_WORKSPACE_PATH`. If it prints a path, you run inside Conductor. Then pick DIR, the folder for the drawings. Never put drawings in the tracked repository.
   - Inside Conductor, DIR is `$CONDUCTOR_WORKSPACE_PATH/.context/draw`. Conductor keeps `.context/` out of git.
   - Otherwise, run `mktemp -d` once, and use its output as DIR for the whole conversation.

   Run `mkdir -p DIR`.
3. Write SUBJECT, the brief for the drawing. The subagent cannot see this conversation, so SUBJECT must contain everything that it draws: the idea, every name and label, and how the parts relate. When the idea is easier to follow in several pictures, such as one per step, or a before and an after, say which pictures to draw.
4. Start the drawing agent with the Agent tool, and wait for its report:
   - description: `draw` and a few words about the subject
   - subagent_type: `general-purpose`
   - model: `sonnet`
   - effort: `xhigh`
   - prompt: the text of [references/drawer.md](references/drawer.md), with DIR and SUBJECT replaced

   If your agent cannot start a subagent, follow [references/drawer.md](references/drawer.md) yourself.
5. If the report has a `FAILED` line, tell the user the reason. Show each picture that the report lists, in its order:
   - Inside Conductor, put the picture in your reply as `![CAPTION](<PATH>)`, with the absolute PATH from the report. Conductor shows an image only in this form. Do not open the picture in another app.
   - Otherwise, give PATH. On macOS, also run `open -a Preview PATH...` once, with every PATH from the report, so that the pictures open without the user looking for the files.

   Next to each picture, explain in a sentence or two what it shows.
6. When the user asks for a change, write a new SUBJECT with the change and the path of the SVG to change, and go back to step 4. The SVG has the PNG's path, with `.svg` in place of `.png`.
