# Mono

Draw in black and white, with one light gray.

- Use only black `#000000`, white `#ffffff`, and the gray `#e5e5e5`. Use no other color, not even for text, arrows, or icons.
- Use the gray only as a fill, to mark the shape that matters most or to group shapes.
- Write text in Helvetica, and code in Menlo.
- Draw boxes with a white fill, a black stroke 2 wide, and small corners (`rx="4"`).
- Draw lines and arrows in black, 2 wide, with the `arrow` marker. To tell two kinds of lines apart, make one dashed with the `dashed` class. Do not use color for that.

Start from this template.

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="1000" viewBox="0 0 1000 1000">
  <style>
    text { font-family: Helvetica, Arial, sans-serif; font-size: 24px; fill: #000000; }
    .title { font-size: 36px; font-weight: bold; }
    .code { font-family: Menlo, monospace; }
    .box { fill: #ffffff; stroke: #000000; stroke-width: 2; }
    .em { fill: #e5e5e5; }
    .line { fill: none; stroke: #000000; stroke-width: 2; }
    .dashed { stroke-dasharray: 8 6; }
  </style>
  <defs>
    <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="8" markerHeight="8" orient="auto-start-reverse">
      <path d="M0,0 L10,5 L0,10 z" fill="#000000"/>
    </marker>
  </defs>
  <rect width="100%" height="100%" fill="white"/>
  <text class="title" x="500" y="80" text-anchor="middle">Title</text>
  <rect class="box" x="100" y="200" width="300" height="100" rx="4"/>
  <text x="250" y="250" text-anchor="middle" dominant-baseline="central">First step</text>
  <line class="line" x1="400" y1="250" x2="600" y2="250" marker-end="url(#arrow)"/>
  <rect class="box em" x="600" y="200" width="300" height="100" rx="4"/>
  <text x="750" y="250" text-anchor="middle" dominant-baseline="central">Second step</text>
  <line class="line dashed" x1="750" y1="300" x2="750" y2="450" marker-end="url(#arrow)"/>
  <rect class="box" x="600" y="450" width="300" height="100" rx="4"/>
  <text x="750" y="500" text-anchor="middle" dominant-baseline="central">Maybe later</text>
</svg>
```
