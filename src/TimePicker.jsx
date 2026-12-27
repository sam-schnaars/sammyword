// Random Cafe's time picker: the time big and tappable, ‹ › to move it by
// 15 minutes, and quick picks for the usual coffee hours. Values are "HH:MM"
// (24 h). Mirrors CafeTimePicker in ios/SammyWordMessages/RandomCafeView.swift.
const QUICK = [
  ['morning', '08:30'],
  ['brunch', '10:30'],
  ['lunch', '12:30'],
  ['afternoon', '15:00'],
  ['evening', '18:30'],
]

const toMin = (v) => {
  const [h, m] = v.split(':').map(Number)
  return h * 60 + m
}
const fromMin = (n) => {
  const m = ((n % 1440) + 1440) % 1440
  return `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`
}
export function label(v) {
  const n = toMin(v)
  const h = Math.floor(n / 60)
  const m = n % 60
  return { clock: `${h % 12 || 12}:${String(m).padStart(2, '0')}`, ampm: h < 12 ? 'am' : 'pm' }
}

export default function TimePicker({ value, onChange }) {
  const { clock, ampm } = label(value)
  const step = (d) => onChange(fromMin(Math.round((toMin(value) + d) / 15) * 15))
  return (
    <div className="tp">
      <div className="tp-main">
        <button type="button" className="tp-step" onClick={() => step(-15)} aria-label="15 minutes earlier">‹</button>
        <label className="tp-time">
          <span className="tp-clock">{clock}</span>
          <span className="tp-ampm">{ampm}</span>
          {/* Tap the time to type any time you like. */}
          <input type="time" value={value} onChange={(e) => e.target.value && onChange(e.target.value)} aria-label="Time" />
        </label>
        <button type="button" className="tp-step" onClick={() => step(15)} aria-label="15 minutes later">›</button>
      </div>
      <div className="tp-quick">
        {QUICK.map(([name, v]) => (
          <button key={name} type="button" className={value === v ? 'on' : ''} onClick={() => onChange(v)} aria-pressed={value === v}>
            <b>{name}</b>
            <span>{label(v).clock} {label(v).ampm}</span>
          </button>
        ))}
      </div>
    </div>
  )
}
