// Client for the daily leaderboards (/api/leaderboard): one board per game per
// day, first round of the day counts. Mirrors ios/.../Leaderboard.swift.
// Games: wh Word Hunt Map of the Day (web), f Flag Match, r Scroll Recall.
// Each browser gets a stable anonymous id.

export function getClientId() {
  try {
    let id = localStorage.getItem('sw-cid')
    if (!id) {
      id = crypto.randomUUID?.() || `id-${Math.random().toString(36).slice(2)}${Date.now().toString(36)}`
      localStorage.setItem('sw-cid', id)
    }
    return id
  } catch {
    return 'anonymous-browser'
  }
}

const endpoint = () => `${import.meta.env.BASE_URL}api/leaderboard`

async function write(body) {
  const res = await fetch(endpoint(), {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ ...body, clientId: getClientId() }),
  })
  const data = await res.json()
  if (!res.ok) throw new Error(data?.error || 'leaderboard failed')
  return data
}

export const submitScore = ({ game = 'wh', day, score, bonus = 0, name }) => write({ game, day, score, bonus, name })
export const reportName = ({ game, day, id }) => write({ action: 'report', game, day, id })

export async function fetchLeaderboard(day, game = 'wh') {
  const q = new URLSearchParams({ game, day, clientId: getClientId() })
  const res = await fetch(`${endpoint()}?${q}`)
  const data = await res.json()
  if (!res.ok) throw new Error(data?.error || 'fetch failed')
  return data
}
