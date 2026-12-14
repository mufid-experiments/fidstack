# Tabler

Draw like the Tabler admin dashboard: white cards on a light gray page, one blue accent, gray labels, and thin outline icons. This style suits charts, slides, diagrams, and flat illustrations.

The template shows these parts. Copy them with their sizes:

- a value card: an uppercase label, a big number, a trend, and a progress bar or a sparkline
- a chart card: a title, a legend, dashed grid lines, two lines, and an area fill
- diagram nodes: cards with an icon tile, joined by a gray arrow with a badge on it

## Layout and text

- Fill the canvas with `#fafafa`, and put all content on cards with the `card` class. Leave 32 inside each card and 24 between cards. Line the cards up on a grid.
- Left-align titles and labels. Put a `sub` pretitle and the `title` at the top left of the page.
- Write in `system-ui`, which is San Francisco, and code in Menlo. Write `sub` labels in capitals.
- Write text in `#171717`, and labels, axis values, and second lines in the `muted` gray `#737373`.
- Set the color, size, and weight of a text with a class or `style="fill:COLOR"`. A `fill` or `font-size` attribute on `<text>` loses to the `text` rule in `<style>`.

## Colors

- Blue `#066fd1` marks the one thing that matters most: the main series, the main step, or the selected item.
- Green `#008424` means up or success, red `#d33637` means down or failure, and yellow `#f59f00` means a warning.
- Fill a badge or an avatar with the tint of its color, and write its text in the color.

  | Name | Color | Tint |
  | --- | --- | --- |
  | blue | `#066fd1` | `#e6f1fa` |
  | azure | `#1877bd` | `#e8f1f8` |
  | green | `#008424` | `#e6f3e9` |
  | red | `#d33637` | `#fbebeb` |
  | yellow | `#f59f00` | `#fef5e6` |
  | purple | `#ae3ec9` | `#f7ecfa` |
  | gray | `#737373` | `#f1f1f1` |

- Use `#ededed` for progress tracks and grid lines, and `#a3a3a3` for arrows.

## Icons

- Draw icons like Tabler Icons: strokes on a 24 grid, 2 wide, with round ends and joins, and no fill.
- Define each icon as a `<symbol>` like those in the template, and place it with `<use>`: 24 wide next to text, or 36 wide in white on a 56 icon tile.
- More icon paths: check `M5 12l5 5l10 -10`, x `M18 6l-12 12M6 6l12 12`, plus `M12 5v14M5 12h14`, and arrow `M5 12h14M13 18l6 -6M13 6l6 6`.

## Charts

- Color the series in this order: `#2b84d8`, `#269745`, `#f6ad26`, `#da4f80`, `#ba5bd1`. Give an area fill only to the main series.
- Put the values at the left of the chart in `muted small` text. Draw no axis lines.
- Draw bars with square corners, about as wide as the gaps between them. Stack the bars of several series.
- Draw a donut or a gauge as a `#ededed` circle stroke 20 wide, with the value as an arc on top, with round ends. Write the value in its middle with the `number` class.

## Diagrams and slides

- Draw the arrows of the main path in blue, with the `arrow-blue` marker.
- Group nodes on a gray `#f1f1f1` `rect` with `rx="12"`, with a `sub` label at its top left.
- Draw a person as an avatar: a circle in a tint, with the initials in its color and weight 600.
- Give each slide one message: a `sub` pretitle and a `title`, with cards under them.

## Illustrations

Draw a flat scene, like the Tabler illustrations:

- Fill shapes flat, with no outlines and no gradients.
- Use blue `#066fd1` and its shade `#0563bb`, navy `#232b41` for hair, shoes, and dark objects, the grays `#dadce0`, `#a6a9b3`, and `#8d8f98`, and skin `#ffcb9d`.
- Put a soft `#eef3fa` blob with a lumpy outline behind the scene, and a flat `#e8eaf0` ellipse under it for the ground.
- Build each person from round shapes: a round head with navy hair and no face details, a blue or gray body, and thin legs.
- Scatter a few small bits around the scene: blue triangles, navy dots, and blue squiggles.

Start from this template.

```svg
<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="1000" viewBox="0 0 1000 1000">
  <style>
    text { font-family: system-ui, Helvetica, sans-serif; font-size: 24px; fill: #171717; }
    .title { font-size: 36px; font-weight: 600; }
    .card-title { font-size: 28px; font-weight: 600; }
    .number { font-size: 44px; font-weight: 600; }
    .sub { font-size: 20px; font-weight: 500; letter-spacing: 0.04em; fill: #737373; }
    .strong { font-weight: 600; }
    .small { font-size: 20px; }
    .badge { font-size: 18px; font-weight: 500; }
    .muted { fill: #737373; }
    .up { fill: #008424; font-weight: 500; }
    .down { fill: #d33637; font-weight: 500; }
    .code { font-family: Menlo, monospace; }
    .card { fill: #ffffff; stroke: #e5e5e5; stroke-width: 1.5; filter: url(#shadow); }
    .track { fill: #ededed; }
    .grid { stroke: #ededed; stroke-width: 1.5; stroke-dasharray: 6 6; }
    .series { fill: none; stroke-width: 3; stroke-linecap: round; stroke-linejoin: round; }
    .line { fill: none; stroke: #a3a3a3; stroke-width: 2; }
    .icon { fill: none; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
  </style>
  <defs>
    <filter id="shadow" x="-5%" y="-5%" width="110%" height="120%">
      <feDropShadow dx="0" dy="2" stdDeviation="2" flood-color="#121217" flood-opacity="0.06"/>
    </filter>
    <marker id="arrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
      <path d="M0,0 L10,5 L0,10 z" fill="#a3a3a3"/>
    </marker>
    <marker id="arrow-blue" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">
      <path d="M0,0 L10,5 L0,10 z" fill="#066fd1"/>
    </marker>
    <symbol id="trending-up" viewBox="0 0 24 24"><path d="M3 17l6 -6l4 4l8 -8"/><path d="M14 7l7 0l0 7"/></symbol>
    <symbol id="trending-down" viewBox="0 0 24 24"><path d="M3 7l6 6l4 -4l8 8"/><path d="M21 10l0 7l-7 0"/></symbol>
    <symbol id="user" viewBox="0 0 24 24"><path d="M8 7a4 4 0 1 0 8 0a4 4 0 0 0 -8 0"/><path d="M6 21v-2a4 4 0 0 1 4 -4h4a4 4 0 0 1 4 4v2"/></symbol>
    <symbol id="database" viewBox="0 0 24 24"><path d="M4 6a8 3 0 1 0 16 0a8 3 0 1 0 -16 0"/><path d="M4 6v6a8 3 0 0 0 16 0v-6"/><path d="M4 12v6a8 3 0 0 0 16 0v-6"/></symbol>
  </defs>
  <rect width="100%" height="100%" fill="#fafafa"/>
  <text class="sub" x="48" y="68">OVERVIEW</text>
  <text class="title" x="48" y="112">Title</text>

  <rect class="card" x="48" y="148" width="440" height="200" rx="12"/>
  <text class="sub" x="80" y="196">ACTIVE USERS</text>
  <text class="number" x="80" y="256">25,782</text>
  <text class="up small" x="244" y="256">4%</text>
  <use href="#trending-up" class="icon" stroke="#008424" x="282" y="238" width="24" height="24"/>
  <rect class="track" x="80" y="292" width="376" height="8" rx="4"/>
  <rect x="80" y="292" width="226" height="8" rx="4" fill="#066fd1"/>
  <text class="muted small" x="80" y="330">60% of the goal</text>

  <rect class="card" x="512" y="148" width="440" height="200" rx="12"/>
  <text class="sub" x="544" y="196">REVENUE</text>
  <text class="number" x="544" y="256">$4,300</text>
  <text class="down small" x="704" y="256">-2%</text>
  <use href="#trending-down" class="icon" stroke="#d33637" x="750" y="238" width="24" height="24"/>
  <path d="M544,324 C584,300 604,316 644,304 S724,286 764,300 S844,312 920,284 L920,328 L544,328 Z" fill="#066fd1" fill-opacity="0.14"/>
  <path class="series" stroke="#066fd1" d="M544,324 C584,300 604,316 644,304 S724,286 764,300 S844,312 920,284"/>

  <rect class="card" x="48" y="372" width="904" height="380" rx="12"/>
  <text class="card-title" x="80" y="424">Traffic</text>
  <circle cx="740" cy="416" r="6" fill="#2b84d8"/>
  <text class="small" x="754" y="423">Web</text>
  <circle cx="830" cy="416" r="6" fill="#269745"/>
  <text class="small" x="844" y="423">Social</text>
  <line class="grid" x1="128" y1="480" x2="920" y2="480"/>
  <line class="grid" x1="128" y1="550" x2="920" y2="550"/>
  <line class="grid" x1="128" y1="620" x2="920" y2="620"/>
  <line class="grid" x1="128" y1="690" x2="920" y2="690"/>
  <text class="muted small" x="112" y="487" text-anchor="end">300</text>
  <text class="muted small" x="112" y="557" text-anchor="end">200</text>
  <text class="muted small" x="112" y="627" text-anchor="end">100</text>
  <text class="muted small" x="112" y="697" text-anchor="end">0</text>
  <text class="muted small" x="128" y="728" text-anchor="middle">Mon</text>
  <text class="muted small" x="392" y="728" text-anchor="middle">Wed</text>
  <text class="muted small" x="656" y="728" text-anchor="middle">Fri</text>
  <text class="muted small" x="920" y="728" text-anchor="middle">Sun</text>
  <path d="M128,578 L260,550 L392,585 L524,522 L656,536 L788,501 L920,515 L920,690 L128,690 Z" fill="#2b84d8" fill-opacity="0.16"/>
  <path class="series" stroke="#2b84d8" d="M128,578 L260,550 L392,585 L524,522 L656,536 L788,501 L920,515"/>
  <path class="series" stroke="#269745" d="M128,648 L260,634 L392,655 L524,620 L656,641 L788,613 L920,627"/>

  <rect class="card" x="48" y="776" width="360" height="120" rx="12"/>
  <rect x="80" y="808" width="56" height="56" rx="8" fill="#066fd1"/>
  <use href="#user" class="icon" stroke="#ffffff" x="90" y="818" width="36" height="36"/>
  <text class="strong" x="160" y="828">Client</text>
  <text class="muted small" x="160" y="860">Sends a request</text>
  <line class="line" x1="408" y1="836" x2="590" y2="836" marker-end="url(#arrow)"/>
  <rect x="452" y="790" width="96" height="32" rx="8" fill="#e6f1fa"/>
  <text class="badge" x="500" y="806" text-anchor="middle" dominant-baseline="central" style="fill:#066fd1">HTTPS</text>
  <rect class="card" x="592" y="776" width="360" height="120" rx="12"/>
  <rect x="624" y="808" width="56" height="56" rx="8" fill="#008424"/>
  <use href="#database" class="icon" stroke="#ffffff" x="634" y="818" width="36" height="36"/>
  <text class="strong" x="704" y="828">Database</text>
  <text class="muted small" x="704" y="860">Stores the rows</text>
</svg>
```
