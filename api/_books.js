// Book Club: the shelf, and turning a Project Gutenberg plain-text book into
// short daily parts. Everything here is public domain in the US; the text is
// fetched from gutenberg.org by api/books.js. Edit BOOKS to change the shelf
// without an app update (both apps read it from /api/books).
//
// A book: { id (Gutenberg ebook number), title, author, year, blurb, color
// (cover), start?, end? } — `start` / `end` are regexes for the line where the
// story begins / where the back matter (notes, glossary) begins, for books
// that fool the automatic finder.
export const BOOKS = [
  { id: 64317, title: 'The Great Gatsby', author: 'F. Scott Fitzgerald', year: 1925, color: '#1f6f78',
    blurb: 'Parties, old money, new money and one green light across the bay. Short, perfect, devastating.' },
  { id: 84, title: 'Frankenstein', author: 'Mary Shelley', year: 1818, color: '#3d4a3a',
    blurb: 'A scientist builds a life and runs from it. Written by a 19-year-old; invented science fiction.' },
  { id: 1184, title: 'The Count of Monte Cristo', author: 'Alexandre Dumas', year: 1844, color: '#7a2e2e',
    blurb: 'Betrayed, jailed, escaped, rich, and patient. The greatest revenge story ever written.' },
  { id: 1342, title: 'Pride and Prejudice', author: 'Jane Austen', year: 1813, color: '#b5577c',
    blurb: 'Elizabeth Bennet versus Mr. Darcy, and versus her own first impressions. Funnier than you think.' },
  { id: 2554, title: 'Crime and Punishment', author: 'Fyodor Dostoevsky', year: 1866, color: '#4b3f72',
    blurb: 'A broke student commits a murder to prove a theory, then has to live inside his own head.' },
  { id: 1661, title: 'The Adventures of Sherlock Holmes', author: 'Arthur Conan Doyle', year: 1892, color: '#2f4858',
    blurb: 'Twelve cases, each one a perfect little puzzle box. Great for a part a day.' },
  { id: 174, title: 'The Picture of Dorian Gray', author: 'Oscar Wilde', year: 1890, color: '#8a6d1f',
    blurb: 'Stay young forever; let a painting age for you. Every other line is a quotable one.' },
  { id: 345, title: 'Dracula', author: 'Bram Stoker', year: 1897, color: '#5c1a1b',
    blurb: 'Told in diaries, letters and telegrams, so it reads like a found-footage thriller.' },
  { id: 2680, title: 'Meditations', author: 'Marcus Aurelius', year: 180, color: '#6b5b45',
    blurb: "A Roman emperor's private notes on staying calm and decent. Built for reading a little each day.",
    start: '^(THE\\s+)?FIRST\\s+BOOK\\.?$', end: '^(APPENDIX|GLOSSARY|NOTES)\\.?$' },
  { id: 2701, title: 'Moby-Dick', author: 'Herman Melville', year: 1851, color: '#24476b',
    blurb: 'One captain, one whale, one obsession. Strange, funny and enormous.',
    start: '^CHAPTER\\s+1\\b' },
  { id: 1260, title: 'Jane Eyre', author: 'Charlotte Brontë', year: 1847, color: '#7d4f50',
    blurb: 'An orphan governess with a spine of steel, a brooding employer, and a secret in the attic.' },
  { id: 5200, title: 'Metamorphosis', author: 'Franz Kafka', year: 1915, color: '#5a6b2f',
    blurb: 'Gregor Samsa wakes up as a giant insect, and worries about being late for work.' },
  { id: 98, title: 'A Tale of Two Cities', author: 'Charles Dickens', year: 1859, color: '#8c3b1e',
    blurb: 'London, Paris, the Revolution, and the best opening and closing lines in English.' },
  { id: 11, title: "Alice's Adventures in Wonderland", author: 'Lewis Carroll', year: 1865, color: '#3f7fbf',
    blurb: 'Down the rabbit hole. Still the best nonsense ever written, and it rewards adults.' },
  { id: 2500, title: 'Siddhartha', author: 'Hermann Hesse', year: 1922, color: '#c07a2c',
    blurb: 'A young man leaves everything to find out how to live. Calm, short and beautiful.' },
  { id: 1727, title: 'The Odyssey', author: 'Homer (tr. Samuel Butler)', year: -700, color: '#2c5d63',
    blurb: 'Ten years of trying to get home: monsters, gods, and the original plot twist.' },
]

export const bookById = (id) => BOOKS.find((b) => b.id === Number(id)) || null

// --- Splitting a book into daily parts -------------------------------------

export const PART_WORDS = 1500 // ≈ 7 minutes at 220 words a minute
const MIN_BREAK_WORDS = 600 // a new chapter starts a new part once this much is read
const MAX_PART_WORDS = 2400
const LAST_PART_MIN = 400

const START_RE = /^\*{3}\s*START OF (?:THE|THIS) PROJECT GUTENBERG E-?BOOK[^\n]*$/im
const END_RE = /^(?:\*{3}\s*END OF (?:THE|THIS) PROJECT GUTENBERG E-?BOOK|End of (?:the )?Project Gutenberg)[^\n]*$/im

const ORDINAL = 'first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|eleventh|twelfth|last'
const HEADING_RES = [
  /^(chapter|book|part|letter|stave|adventure|volume|section|canto)\b/i,
  new RegExp(`^(the\\s+)?(${ORDINAL})\\s+(book|part)\\.?$`, 'i'),
  /^[IVXLC]+(\.|\.\s+\S.*)?$/, // "I", "IV.", "II. The Red-headed League"
  /^\d{1,3}\.?$/,
]

export const wordCount = (s) => (s.match(/\S+/g) || []).length

// "Chapter 4", "BOOK II", "Letter 1", "IV." — a numbered division.
export const isChapter = (p) => Boolean(p) && !p.includes('\n') && p.length <= 70 && HEADING_RES.some((re) => re.test(p))

export function isHeading(p) {
  if (!p || p.includes('\n') || p.length > 70) return false
  if (isChapter(p)) return true
  // A short line in capitals ("THE SON OF THE BRAHMAN", "ETYMOLOGY."), not dialogue.
  return /[A-Z]{2}/.test(p) && !/[a-z]/.test(p) && !/^["'“‘(]/.test(p) && p.length <= 60
}

// The body between Gutenberg's START and END markers, as clean paragraphs.
// Hard-wrapped prose is joined into one line; verse keeps its line breaks.
export function paragraphs(raw) {
  let text = String(raw).replace(/\r\n?/g, '\n').replace(/^﻿/, '')
  const s = text.search(START_RE)
  if (s >= 0) text = text.slice(text.indexOf('\n', s) + 1)
  const e = text.search(END_RE)
  if (e >= 0) text = text.slice(0, e)
  const out = []
  for (const block of text.split(/\n[ \t]*\n/)) {
    const lines = block.split('\n').filter((l) => l.trim())
    if (!lines.length) continue
    const joined = lines.join(' ')
    if (/^\s*\[(Illustration|Transcriber)/i.test(joined) && /\]\s*$/.test(joined)) continue
    const verse = lines.length >= 2 && lines.every((l) => /^\s{2,}\S/.test(l)) && lines.every((l) => l.trim().length < 60)
    let p = verse ? lines.map((l) => l.trim()).join('\n') : lines.map((l) => l.trim()).join(' ')
    p = p
      .replace(/\[Illustration[^\]]*\]/gi, '')
      .replace(/_([^_\n]+)_/g, '$1') // _italics_
      .replace(/[ \t]+/g, ' ')
      .trim()
    if (p) out.push(p)
  }
  return out
}

// Where the story starts: the first chapter heading that is followed by prose
// (so a table of contents or a title page doesn't count), else the first such
// heading of any kind, or the `start` line.
export function findStart(paras, start) {
  const prose = (p) => p.length >= 200 && !p.includes('\n') && !isHeading(p)
  // "CHAPTER I" then "CHAPTER II" is a contents list; "PART I" then
  // "CHAPTER I", or "ADVENTURE I." then "I.", is a real start.
  const kind = (p) => (/^[IVXLC]+\.?(\s|$)/.test(p) ? 'roman' : p.split(/[\s.:]/)[0].toLowerCase())
  const followedByProse = (i) => {
    let headings = 0
    for (let j = i + 1; j < Math.min(paras.length, i + 6); j++) {
      if (prose(paras[j])) return true
      if (isHeading(paras[j]) && (++headings > 1 || kind(paras[j]) === kind(paras[i]))) return false
    }
    return false
  }
  if (start) {
    const re = new RegExp(start, 'i')
    for (let i = 0; i < paras.length; i++) {
      if (!paras[i].includes('\n') && paras[i].length <= 80 && re.test(paras[i]) && followedByProse(i)) return i
    }
  }
  for (const test of [isChapter, isHeading]) {
    for (let i = 0; i < paras.length; i++) if (test(paras[i]) && followedByProse(i)) return i
  }
  return 0
}

// The book as daily parts: [{ n, chapter, words, blocks: [{ h } | { p }] }].
// A part is about PART_WORDS long, ends on a paragraph, and starts fresh at a
// new chapter once it has some reading in it.
export function splitParts(raw, { start, end } = {}) {
  let paras = paragraphs(raw)
  // Stop at the back matter: the book's `end` line, or just after "THE END".
  const from = findStart(paras, start)
  const endRe = end ? new RegExp(end, 'i') : null
  for (let i = from + 1; i < paras.length; i++) {
    if (endRe && !paras[i].includes('\n') && endRe.test(paras[i])) {
      paras = paras.slice(0, i)
      break
    }
    if (/^(THE END|FINIS)\.?$/i.test(paras[i])) {
      paras = paras.slice(0, i + 1)
      break
    }
  }
  const parts = []
  let chapter = ''
  let cur = null
  const open = () => {
    cur = { n: parts.length + 1, chapter, words: 0, blocks: [] }
  }
  const close = () => {
    if (cur && cur.blocks.some((b) => b.p)) parts.push(cur)
    cur = null
  }
  for (let i = from; i < paras.length; i++) {
    if (isHeading(paras[i])) {
      const run = [paras[i]]
      while (i + 1 < paras.length && isHeading(paras[i + 1]) && run.length < 3) run.push(paras[++i])
      const label = run.join(' · ')
      if (cur && cur.words >= MIN_BREAK_WORDS) close()
      chapter = label
      if (!cur) open()
      if (!cur.blocks.some((b) => b.p)) cur.chapter = label
      cur.blocks.push({ h: label })
      continue
    }
    const w = wordCount(paras[i])
    if (cur && cur.words >= MIN_BREAK_WORDS + 200 && cur.words + w > MAX_PART_WORDS) close()
    if (!cur) open()
    cur.blocks.push({ p: paras[i] })
    cur.words += w
    if (cur.words >= PART_WORDS) close()
  }
  close()
  const last = parts[parts.length - 1]
  if (parts.length > 1 && last.words < LAST_PART_MIN) {
    const prev = parts[parts.length - 2]
    prev.blocks.push(...last.blocks)
    prev.words += last.words
    parts.pop()
  }
  return parts
}
