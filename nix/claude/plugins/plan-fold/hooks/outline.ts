// Markdown を見出しで区切って木にする。見出しの名前や中身の意味は見ない。

export type OutlineNode = {
  /** 同じ文書の中で一意な、見出しの並びから作る識別子 */
  id: string
  /** 見出しの # の数 */
  level: number
  /** 木の中の深さ（0 が最上段） */
  depth: number
  title: string
  /** 見出しの直後にある最初の文の行（無ければ空） */
  summary: string
  /** summary を除いた、子の見出しより前の本文 */
  body: string
  children: OutlineNode[]
}

export type Outline = {
  /** 文書全体の見出し（# が1つだけ先頭にあるとき） */
  title: string
  summary: string
  /** 最初の見出しより前の本文、または文書見出しの本文 */
  body: string
  nodes: OutlineNode[]
}

type Heading = { level: number; title: string; start: number; end: number }

const HEADING = /^(#{1,6})[ \t]+(.+?)[ \t]*#*[ \t]*$/
const FENCE = /^[ \t]{0,3}(`{3,}|~{3,})/

function splitHeadings(lines: string[]): Heading[] {
  const found: Heading[] = []
  let fence: string | null = null
  lines.forEach((line, index) => {
    const opener = FENCE.exec(line)
    if (opener) {
      const mark = (opener[1] ?? '').charAt(0)
      if (fence === null) fence = mark
      else if (fence === mark) fence = null
      return
    }
    if (fence !== null) return
    const match = HEADING.exec(line)
    if (match) {
      found.push({ level: (match[1] ?? '').length, title: (match[2] ?? '').trim(), start: index, end: lines.length })
    }
  })
  found.forEach((heading, index) => {
    const following = found[index + 1]
    if (following) heading.end = following.start
  })
  return found
}

/** 本文の行から、最初の文の行（1行まとめ）と残りを分ける */
function splitSummary(lines: string[]): { summary: string; body: string } {
  const first = lines.findIndex(line => line.trim() !== '')
  if (first < 0) return { summary: '', body: '' }
  const line = (lines[first] ?? '').trim()
  const isProse = !/^([-*+]\s|\d+[.)]\s|\||>|```|~~~|<)/.test(line)
  if (!isProse) return { summary: '', body: trimBlank(lines).join('\n') }
  return { summary: line, body: trimBlank(lines.slice(first + 1)).join('\n') }
}

function trimBlank(lines: string[]): string[] {
  let start = 0
  let end = lines.length
  while (start < end && (lines[start] ?? '').trim() === '') start++
  while (end > start && (lines[end - 1] ?? '').trim() === '') end--
  return lines.slice(start, end)
}

export function parseOutline(text: string): Outline {
  const lines = text.replace(/\r\n?/g, '\n').split('\n')
  let headings = splitHeadings(lines)
  const outline: Outline = { title: '', summary: '', body: '', nodes: [] }

  const firstHeading = headings[0]
  const preface = firstHeading ? lines.slice(0, firstHeading.start) : lines
  if (!firstHeading) {
    const { summary, body } = splitSummary(preface)
    return { ...outline, summary, body }
  }

  // 一番浅い見出しが先頭に1つだけで、その下に見出しがあれば、文書の題として扱う
  const top = Math.min(...headings.map(h => h.level))
  const tops = headings.filter(h => h.level === top)
  const isTitle =
    tops.length === 1 &&
    firstHeading.level === top &&
    headings.length > 1 &&
    trimBlank(preface).length === 0
  if (isTitle) {
    const head = firstHeading
    outline.title = head.title
    const ownLines = lines.slice(head.start + 1, head.end)
    const { summary, body } = splitSummary(ownLines)
    outline.summary = summary
    outline.body = body
    headings = headings.slice(1)
  } else {
    const { summary, body } = splitSummary(preface)
    outline.summary = summary
    outline.body = body
  }

  const stack: OutlineNode[] = []
  const seen = new Map<string, number>()
  for (const heading of headings) {
    while ((stack[stack.length - 1]?.level ?? 0) >= heading.level) stack.pop()
    const parent = stack[stack.length - 1]
    const path = (parent ? parent.id + ' / ' : '') + heading.title
    const count = seen.get(path) ?? 0
    seen.set(path, count + 1)
    const { summary, body } = splitSummary(lines.slice(heading.start + 1, heading.end))
    const node: OutlineNode = {
      id: count === 0 ? path : `${path} #${count + 1}`,
      level: heading.level,
      depth: parent ? parent.depth + 1 : 0,
      title: heading.title,
      summary,
      body,
      children: [],
    }
    if (parent) parent.children.push(node)
    else outline.nodes.push(node)
    stack.push(node)
  }
  return outline
}

/** 木のすべての節を、上から順に */
export function allNodes(nodes: readonly OutlineNode[]): OutlineNode[] {
  return nodes.flatMap(node => [node, ...allNodes(node.children)])
}

/** 開く中身があるか（本文か子がある） */
export function canOpen(node: OutlineNode): boolean {
  return node.body !== '' || node.children.length > 0
}
