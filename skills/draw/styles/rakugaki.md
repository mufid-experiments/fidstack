# Rakugaki

Draw a doodle: wobbly lines that look drawn twice by hand, handwritten text, and highlighter fills.

- Write text in Chalkboard SE, titles in Marker Felt, and code in Menlo. All text is ink `#2b2b2b`.
- Draw every line in ink `#2b2b2b`, 2.5 wide, with round ends and joins.
- Leave a shape empty, or fill it with one highlighter color: yellow `#fff3b0`, pink `#ffd6e0`, green `#d9f2d0`, or blue `#d6e9ff`.
- Give boxes small corners (`rx="6"`). Circles and ellipses suit this style too.
- Draw each line as a `<path>` with a slight bend, such as `M400,250 Q500,238 600,250`, and end it with the open `arrow` marker.
- Put every shape and line in `<g id="sketch">`. The `rough` filter makes them wobble, and the `<use>` draws them a second time, a little off.
- Put all text after the `<use>`, outside `sketch`, so that it stays sharp.

Start from this template.

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="1000" viewBox="0 0 1000 1000">
  <style>
    text { font-family: "Chalkboard SE", sans-serif; font-size: 24px; fill: #2b2b2b; }
    .title { font-family: "Marker Felt", sans-serif; font-size: 40px; }
    .code { font-family: Menlo, monospace; }
    .box { fill: none; stroke: #2b2b2b; stroke-width: 2.5; stroke-linecap: round; stroke-linejoin: round; }
    .yellow { fill: #fff3b0; }
    .line { fill: none; stroke: #2b2b2b; stroke-width: 2.5; stroke-linecap: round; }
  </style>
  <defs>
    <filter id="rough" x="-10%" y="-10%" width="120%" height="120%">
      <feTurbulence type="fractalNoise" baseFrequency="0.03" numOctaves="2" seed="1"/>
      <feDisplacementMap in="SourceGraphic" scale="7" xChannelSelector="R" yChannelSelector="G"/>
    </filter>
    <filter id="rough-again" x="-10%" y="-10%" width="120%" height="120%">
      <feTurbulence type="fractalNoise" baseFrequency="0.04" numOctaves="2" seed="9"/>
      <feDisplacementMap in="SourceGraphic" scale="9" xChannelSelector="R" yChannelSelector="G"/>
    </filter>
    <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="9" markerHeight="9" orient="auto-start-reverse">
      <path d="M1,1 L9,5 L1,9" fill="none" stroke="#2b2b2b" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
    </marker>
  </defs>
  <rect width="100%" height="100%" fill="white"/>
  <g filter="url(#rough)">
    <g id="sketch">
      <rect class="box yellow" x="100" y="200" width="300" height="100" rx="6"/>
      <path class="line" d="M400,250 Q500,238 600,250" marker-end="url(#arrow)"/>
      <rect class="box" x="600" y="200" width="300" height="100" rx="6"/>
    </g>
  </g>
  <use href="#sketch" filter="url(#rough-again)" opacity="0.5"/>
  <text class="title" x="500" y="80" text-anchor="middle">Title</text>
  <text x="250" y="250" text-anchor="middle" dominant-baseline="central">First step</text>
  <text x="750" y="250" text-anchor="middle" dominant-baseline="central">Second step</text>
</svg>
```
