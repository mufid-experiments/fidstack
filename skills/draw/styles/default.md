# Default

Draw dark gray text in Helvetica, light indigo boxes with an indigo outline and round corners, and indigo arrows.

Start from this template.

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
