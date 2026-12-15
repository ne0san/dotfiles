import { describe, expect, test } from 'claude-code/testing'

import { allNodes, canOpen, parseOutline } from './outline'

describe('parseOutline', () => {
  test('先頭の # を題、## 以下を木にする', async () => {
    const outline = parseOutline(
      ['# 題', '全体のまとめ', '', '## A', 'A のまとめ', '', '### A1', '細部', '## B', '- 箇条'].join('\n'),
    )
    expect(outline.title).toBe('題')
    expect(outline.summary).toBe('全体のまとめ')
    expect(outline.nodes.map(n => n.title)).toEqual(['A', 'B'])
    const a = outline.nodes[0]!
    expect(a.summary).toBe('A のまとめ')
    expect(a.children.map(n => n.id)).toEqual(['A / A1'])
    const b = outline.nodes[1]!
    expect(b.summary).toBe('')
    expect(b.body).toBe('- 箇条')
    expect(allNodes(outline.nodes).length).toBe(3)
  })

  test('コードブロックの中の # は見出しにしない', async () => {
    const outline = parseOutline(['## A', '```', '# no', '```', '## B'].join('\n'))
    expect(outline.nodes.map(n => n.title)).toEqual(['A', 'B'])
    expect(canOpen(outline.nodes[0]!)).toBe(true)
    expect(canOpen(outline.nodes[1]!)).toBe(false)
  })

  test('同じ名前の見出しも区別する', async () => {
    const outline = parseOutline(['## X', '## X'].join('\n'))
    expect(outline.nodes.map(n => n.id)).toEqual(['X', 'X #2'])
  })
})
