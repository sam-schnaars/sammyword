import { SPRITES } from './sprites.js'

// A game's pixel icon as crisp SVG squares, one solid color each.
export default function Sprite({ name, size = 40, className = '' }) {
  const art = SPRITES[name]
  if (!art) return null
  const w = art.rows[0].length
  const h = art.rows.length
  const rects = []
  art.rows.forEach((row, y) =>
    [...row].forEach((ch, x) => {
      const fill = art.palette[ch]
      if (fill) rects.push(<rect key={`${x}-${y}`} x={x} y={y} width="1.02" height="1.02" fill={fill} />)
    }),
  )
  return (
    <svg className={`sprite ${className}`} viewBox={`0 0 ${w} ${h}`} width={size} height={(size * h) / w}
      shapeRendering="crispEdges" aria-hidden="true">
      {rects}
    </svg>
  )
}
