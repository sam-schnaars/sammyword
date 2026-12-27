import { useEffect, useRef } from 'react'
import maplibregl from 'maplibre-gl'
import 'maplibre-gl/dist/maplibre-gl.css'

// Random Cafe's map: OpenFreeMap's Positron vector basemap (OpenStreetMap
// data, free, no key), every nearby cafe as a soft dot, you as a blue dot,
// and the pick as a gradient pin with a pulse. While the spin runs, `focus`
// hops from cafe to cafe and the map glides after it; when it lands, the map
// tilts in on the pick. Mirrors CafeMapView in
// ios/SammyWordMessages/RandomCafeView.swift.
const STYLE = 'https://tiles.openfreemap.org/styles/positron'

function el(className, html = '') {
  const d = document.createElement('div')
  d.className = className
  d.innerHTML = html
  return d
}

export default function CafeMap({ center, cafes, focus, picked, here }) {
  const box = useRef(null)
  const map = useRef(null)
  const marks = useRef(new Map())
  const extra = useRef([])
  const reduce = typeof window !== 'undefined' && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches

  // Create once.
  useEffect(() => {
    const m = new maplibregl.Map({
      container: box.current,
      style: STYLE,
      center: [center.lng, center.lat],
      zoom: 15,
      attributionControl: false,
      dragRotate: false,
      pitchWithRotate: false,
      cooperativeGestures: false,
      scrollZoom: false,
    })
    m.addControl(new maplibregl.AttributionControl({ compact: true }), 'bottom-right')
    m.touchZoomRotate.disableRotation()
    map.current = m
    return () => m.remove()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // All cafes + you; fit them in view.
  useEffect(() => {
    const m = map.current
    for (const mk of marks.current.values()) mk.remove()
    for (const mk of extra.current) mk.remove()
    marks.current.clear()
    extra.current = []
    if (here) extra.current.push(new maplibregl.Marker({ element: el('cm-me') }).setLngLat([here.lng, here.lat]).addTo(m))
    for (const c of cafes) {
      const d = el('cm-spot', '<span class="cm-dot"></span>')
      d.title = c.name
      marks.current.set(c.id, new maplibregl.Marker({ element: d }).setLngLat([c.lng, c.lat]).addTo(m))
    }
    const pts = cafes.map((c) => [c.lng, c.lat])
    if (here) pts.push([here.lng, here.lat])
    if (pts.length > 1) {
      const b = pts.reduce((b, p) => b.extend(p), new maplibregl.LngLatBounds(pts[0], pts[0]))
      m.fitBounds(b, { padding: 40, maxZoom: 16, animate: false })
    } else m.jumpTo({ center: pts[0] || [center.lng, center.lat], zoom: 15 })
  }, [cafes, center, here])

  // The spin's current cafe, then the pick.
  useEffect(() => {
    const m = map.current
    for (const [id, mk] of marks.current) {
      const d = mk.getElement()
      const isPick = !!picked && id === picked.id
      const isHop = !picked && !!focus && id === focus.id
      d.classList.toggle('is-hop', isHop)
      d.classList.toggle('is-pick', isPick)
      d.style.zIndex = isPick ? 3 : isHop ? 2 : 1
      d.innerHTML = isPick
        ? `<div class="cm-pin"><span class="cm-pulse"></span><span class="cm-head"><i>☕</i></span><span class="cm-label"></span></div>`
        : '<span class="cm-dot"></span>'
      if (isPick) d.querySelector('.cm-label').textContent = picked.name
    }
    if (picked) {
      m.flyTo({ center: [picked.lng, picked.lat], zoom: Math.max(m.getZoom(), 16.4), pitch: 50, bearing: -12, duration: reduce ? 0 : 1400, essential: true })
    } else if (focus) {
      m.easeTo({ center: [focus.lng, focus.lat], pitch: 0, bearing: 0, duration: reduce ? 0 : 180 })
    }
  }, [focus, picked, reduce])

  return <div ref={box} className="cm" role="img" aria-label={picked ? `Map showing ${picked.name}` : 'Map of cafes nearby'} />
}
