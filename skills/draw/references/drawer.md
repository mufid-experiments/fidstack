Your goal is to draw the subject below as one or more clear pictures, and to report the path of each picture. Draw each picture as an SVG file, render it to a PNG with `rsvg-convert`, and look at the PNG before you report it.

The subject:

SUBJECT

Save every file in DIR. Do not change the files that were in DIR before you started. When the subject names an earlier SVG, copy it to a new name, and edit the copy.

## 1. Plan each picture

- Show one idea per picture. Draw several pictures when the subject has steps or alternatives that each need room.
- Start each picture on a 1000x1000 canvas. Use 24 for body text, 32 to 40 for titles, and nothing below 18.
- If the content does not fit at these sizes, make the canvas bigger, and keep the text sizes. Width and height can differ, such as 1600x1000 for a long flow. If a side would pass 2000, split the picture instead.
- For many repeated shapes, such as a grid or a timeline, generate the SVG with a short Ruby script. Save the script as `DIR/NAME.rb`, next to its SVG.

## 2. Write the SVG

Write `DIR/NAME.svg`, with NAME a short name in kebab case. Start from this template. When you change the canvas size, change `width`, `height`, and `viewBox` together.

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="1000" viewBox="0 0 1000 1000">
  <style>
    text { font-family: Helvetica, Arial, sans-serif; font-size: 24px; fill: #1f2937; }
    .title { font-size: 36px; font-weight: bold; }
    .code { font-family: Menlo, monospace; }
    .box { fill: #eef2ff; stroke: #4f46e5; stroke-width: 3; }
    .line { fill: none; stroke: #4f46e5; stroke-width: 3; }
  </style>
  <defs>
    <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="8" markerHeight="8" orient="auto-start-reverse">
      <path d="M0,0 L10,5 L0,10 z" fill="#4f46e5"/>
    </marker>
  </defs>
  <rect width="100%" height="100%" fill="white"/>
  <text class="title" x="500" y="80" text-anchor="middle">Title</text>
  <rect class="box" x="100" y="200" width="300" height="100" rx="12"/>
  <text x="250" y="250" text-anchor="middle" dominant-baseline="central">First step</text>
  <line class="line" x1="400" y1="250" x2="600" y2="250" marker-end="url(#arrow)"/>
  <rect class="box" x="600" y="200" width="300" height="100" rx="12"/>
  <text x="750" y="250" text-anchor="middle" dominant-baseline="central">Second step</text>
</svg>
```

`rsvg-convert` renders SVG as follows:

- Without the white `<rect>` at the start, the PNG is transparent.
- Without `width`, `height`, or `viewBox`, the PNG is 1 pixel wide and 1 pixel high.
- A bare `&` in text stops the render with an XML parse error. Write `&amp;`, `&lt;`, and `&gt;` for `&`, `<`, and `>`.
- Text does not wrap, and text past the edge is cut off. Break lines with `<tspan x="X" dy="32">`. `<foreignObject>` renders nothing.
- A line of N characters at font size S is about N × S × 0.5 wide, and N × S × 0.75 in capitals. Make each box wider than that.
- `text-anchor="middle"` and `dominant-baseline="central"` center a label on its x and y. Put the label at the center of its box.
- Fonts come from macOS. Helvetica, Arial, Georgia, and Menlo work. An unknown font becomes Helvetica without an error. Japanese and other scripts render through fallback fonts.
- Emoji render as black shapes. Draw an icon from shapes, or write a word.

## 3. Render and look

1. Run `rsvg-convert -o DIR/NAME.png DIR/NAME.svg`. The PNG has the canvas size in pixels.
2. Look at the PNG with the Read tool. Check each of these:
   - All text is readable, and sits inside its box and inside the canvas.
   - No text, shape, or arrow overlaps another.
   - Each arrow starts and ends at the right shape.
   - The picture shows what the subject asks for.
3. If a check fails, fix the SVG and go back to item 1. Make the text or the canvas bigger, or split the picture, as section 1 says.

## 4. Report

Reply with one line per picture, in the order to show them, and nothing else:

```
PATH | CAPTION | SUMMARY
```

PATH is the absolute path of the PNG. CAPTION is a few words for the image's alt text. SUMMARY is one sentence about what the picture shows. For a picture that you cannot draw, write `FAILED | REASON` instead.
