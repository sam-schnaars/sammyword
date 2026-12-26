// Fuzzy answer matching for the community daily (moved here from the
// retired Deep Cut game).

// Normalize free-typed text for matching: lowercase, strip accents, drop a
// leading "the", "&" → "and", then keep only a–z / 0–9.
export function normalize(s) {
  let t = String(s || '')
    .toLowerCase()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/&/g, ' and ')
    .trim()
  if (t.startsWith('the ')) t = t.slice(4)
  return t.replace(/[^a-z0-9]/g, '')
}

// Levenshtein distance capped early at `max + 1`.
export function editDistance(a, b, max) {
  if (Math.abs(a.length - b.length) > max) return max + 1
  let prev = Array.from({ length: b.length + 1 }, (_, j) => j)
  for (let i = 1; i <= a.length; i++) {
    const cur = [i]
    let rowMin = i
    for (let j = 1; j <= b.length; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1
      cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
      rowMin = Math.min(rowMin, cur[j])
    }
    if (rowMin > max) return max + 1
    prev = cur
  }
  return prev[b.length]
}
