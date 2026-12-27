import { useEffect, useRef } from 'react'
import L from 'leaflet'
import 'leaflet/dist/leaflet.css'

// Random Cafe's map: CARTO's light basemap (OpenStreetMap data), every
// nearby cafe as a soft dot, you as a blue dot, and the pick as a gradient
// pin with a pulse. While the spin runs, `focus` hops from cafe to cafe and
// the map glides after it; when it lands, it settles on the pick.
// Mirrors CafeMapView in ios/SammyWordMessages/RandomCafeView.swift.
const TILES = 'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png'
const ATTRIBUTION = '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> &copy; <a href="https://carto.com/attributions">CARTO</a>'

const dot = L.divIcon({ className: 'cm-dot', iconSize: [12, 12] })
const hop = L.divIcon({ className: 'cm-dot cm-hop', iconSize: [18, 18] })
const me = L.divIcon({ className: 'cm-me', iconSize: [16, 16] })
const pin = () =>
  L.divIcon({
    className: 'cm-pin-wrap',
    iconSize: [0, 0],
    html: `<div class="cm-pin"><span class="cm-pulse"></span><span class="cm-head"><i>☕</i></span><span class="cm-label"></span></div>`,
  })

export default function CafeMap({ center, cafes, focus, picked, here }) {
  const el = useRef(null)
  const map = useRef(null)
  const layer = useRef(null)
  const marks = useRef(new Map())

  // Create once.
  useEffect(() => {
    const m = L.map(el.current, { zoomControl: false, attributionControl: true, scrollWheelZoom: false, tap: true })
    L.tileLayer(TILES, { attribution: ATTRIBUTION, subdomains: 'abcd', maxZoom: 19, detectRetina: true }).addTo(m)
    L.control.zoom({ position: 'bottomright' }).addTo(m)
    m.attributionControl.setPrefix(false)
    layer.current = L.layerGroup().addTo(m)
    map.current = m
    return () => m.remove()
  }, [])

  // All cafes + you; fit them in view.
  useEffect(() => {
    const m = map.current
    layer.current.clearLayers()
    marks.current.clear()
    if (here) L.marker([here.lat, here.lng], { icon: me, interactive: false, keyboard: false }).addTo(layer.current)
    for (const c of cafes) {
      const mk = L.marker([c.lat, c.lng], { icon: dot, keyboard: false, title: c.name }).addTo(layer.current)
      marks.current.set(c.id, mk)
    }
    const pts = cafes.map((c) => [c.lat, c.lng])
    if (here) pts.push([here.lat, here.lng])
    if (pts.length) m.fitBounds(L.latLngBounds(pts).pad(0.15), { animate: false, maxZoom: 16 })
    else m.setView([center.lat, center.lng], 15, { animate: false })
  }, [cafes, center, here])

  // The spin's current cafe, then the pick.
  useEffect(() => {
    const m = map.current
    for (const [id, mk] of marks.current) {
      const isPick = picked && id === picked.id
      const isHop = !picked && focus && id === focus.id
      mk.setIcon(isPick ? pin() : isHop ? hop : dot)
      mk.setZIndexOffset(isPick ? 1000 : isHop ? 500 : 0)
      if (isPick) {
        const label = mk.getElement()?.querySelector('.cm-label')
        if (label) label.textContent = picked.name
      }
    }
    const target = picked || focus
    if (target) {
      const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
      if (picked) m.flyTo([target.lat, target.lng], Math.max(m.getZoom(), 16), { duration: reduce ? 0 : 0.9 })
      else m.panTo([target.lat, target.lng], { animate: !reduce, duration: 0.18 })
    }
  }, [focus, picked])

  return <div ref={el} className="cm" role="img" aria-label={picked ? `Map showing ${picked.name}` : 'Map of cafes nearby'} />
}
