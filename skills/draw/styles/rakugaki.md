# Rakugaki

Draw a pencil doodle: grainy lines that look drawn twice by hand, handwritten text, and pencil hatching. Use no color.

- Use only graphite `#4a4a4a` on white paper. It is as dark as a soft pencil goes, so use nothing darker. Use no other color, not even for text, shading, or icons.
- Write text in Chalkboard SE, titles in Marker Felt, and code in Menlo.
- Draw every line in graphite, 2.2 wide, with round ends and joins.
- Leave a shape empty, or shade it with the `shade` class, which fills it with diagonal pencil hatching.
- Give boxes small corners (`rx="6"`). Circles and ellipses suit this style too.
- Draw each line as a `<path>` with a slight bend, such as `M400,250 Q500,238 600,250`, and end it with the open `arrow` marker.
- Put every shape and line in `<g id="sketch">`. The `pencil` filter makes them wobble and gives them a graphite grain, and the `<use>` draws them a second time, a little off.
- Put all text after the `<use>`, in `<g filter="url(#grain)">`. The `grain` filter gives text the same graphite grain without the wobble, so that it stays readable.

Start from this template.

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="1000" viewBox="0 0 1000 1000">
  <style>
    text { font-family: "Chalkboard SE", sans-serif; font-size: 24px; fill: #4a4a4a; }
    .title { font-family: "Marker Felt", sans-serif; font-size: 40px; }
    .code { font-family: Menlo, monospace; }
    .box { fill: none; stroke: #4a4a4a; stroke-width: 2.2; stroke-linecap: round; stroke-linejoin: round; }
    .shade { fill: url(#hatch); }
    .line { fill: none; stroke: #4a4a4a; stroke-width: 2.2; stroke-linecap: round; }
  </style>
  <defs>
    <filter id="pencil" x="-10%" y="-10%" width="120%" height="120%">
      <feTurbulence type="fractalNoise" baseFrequency="0.03" numOctaves="2" seed="1" result="wobble"/>
      <feDisplacementMap in="SourceGraphic" in2="wobble" scale="7" xChannelSelector="R" yChannelSelector="G" result="rough"/>
      <feTurbulence type="fractalNoise" baseFrequency="1.4 0.5" numOctaves="2" seed="4" result="noise"/>
      <feColorMatrix in="noise" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 2.2 -0.35" result="grain"/>
      <feComposite in="rough" in2="grain" operator="in"/>
    </filter>
    <filter id="pencil-again" x="-10%" y="-10%" width="120%" height="120%">
      <feTurbulence type="fractalNoise" baseFrequency="0.04" numOctaves="2" seed="9" result="wobble"/>
      <feDisplacementMap in="SourceGraphic" in2="wobble" scale="9" xChannelSelector="R" yChannelSelector="G" result="rough"/>
      <feTurbulence type="fractalNoise" baseFrequency="1.4 0.5" numOctaves="2" seed="7" result="noise"/>
      <feColorMatrix in="noise" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 2.2 -0.35" result="grain"/>
      <feComposite in="rough" in2="grain" operator="in"/>
    </filter>
    <filter id="grain" x="-5%" y="-5%" width="110%" height="110%">
      <feTurbulence type="fractalNoise" baseFrequency="1.4 0.5" numOctaves="2" seed="5" result="noise"/>
      <feColorMatrix in="noise" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 2.2 -0.35" result="grain"/>
      <feComposite in="SourceGraphic" in2="grain" operator="in"/>
    </filter>
    <pattern id="hatch" width="9" height="9" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
      <line x1="0" y1="0" x2="0" y2="9" stroke="#4a4a4a" stroke-width="1.2" opacity="0.6"/>
    </pattern>
    <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="9" markerHeight="9" orient="auto-start-reverse">
      <path d="M1,1 L9,5 L1,9" fill="none" stroke="#4a4a4a" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
    </marker>
  </defs>
  <rect width="100%" height="100%" fill="white"/>
  <g filter="url(#pencil)">
    <g id="sketch">
      <rect class="box shade" x="100" y="200" width="300" height="100" rx="6"/>
      <path class="line" d="M400,250 Q500,238 600,250" marker-end="url(#arrow)"/>
      <rect class="box" x="600" y="200" width="300" height="100" rx="6"/>
    </g>
  </g>
  <use href="#sketch" filter="url(#pencil-again)" opacity="0.5"/>
  <g filter="url(#grain)">
    <text class="title" x="500" y="80" text-anchor="middle">Title</text>
    <text x="250" y="250" text-anchor="middle" dominant-baseline="central">First step</text>
    <text x="750" y="250" text-anchor="middle" dominant-baseline="central">Second step</text>
  </g>
</svg>
```
