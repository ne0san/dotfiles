import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register, RenderElement } from 'claude-code'

import type { FoldDoc } from '../types'
import { allNodes, canOpen, parseOutline } from './outline'
import type { OutlineNode } from './outline'

const PANE = 'plan-fold'
const TITLE = 'Plan'

// 形を変えたら shape の版を上げる：前の版が残した値は無かったものとして読む
const doc = atom({ plugin: 'plan-fold', key: 'doc' } as const, null as FoldDoc | null, { shape: 'doc-1' })
const open = atom({ plugin: 'plan-fold', key: 'open' } as const, {} as Record<string, boolean>, { shape: 'open-1' })
const checked = atom({ plugin: 'plan-fold', key: 'checked' } as const, {} as Record<string, boolean>, {
  shape: 'checked-1',
})
const planPath = atom({ plugin: 'plan-fold', key: 'planPath' } as const, '', { shape: 'path-1' })

const SEP = '\u0000'
const keyOf = (source: string, id: string) => source + SEP + id
const storeKey = (source: string) => 'checked:' + source

/** 文書を差し替える。チェックは出どころごとに $.store から戻す */
async function loadDoc($: EngineInterface, source: string, text: string): Promise<void> {
  await update($, doc, () => ({ source, text }), { lasts: 'transcript' })
  const kept = (await $.store.get(storeKey(source))) as Record<string, boolean> | undefined
  if (kept && typeof kept === 'object') {
    await update(
      $,
      checked,
      map => {
        const next: Record<string, boolean> = {}
        for (const [key, value] of Object.entries(map)) if (!key.startsWith(source + SEP)) next[key] = value
        for (const [id, value] of Object.entries(kept)) if (value) next[keyOf(source, id)] = true
        return next
      },
      { lasts: 'transcript' },
    )
  }
}

async function saveChecks($: EngineInterface, source: string, map: Record<string, boolean>): Promise<void> {
  const own: Record<string, boolean> = {}
  for (const [key, value] of Object.entries(map)) {
    if (value && key.startsWith(source + SEP)) own[key.slice(source.length + 1)] = true
  }
  await $.store.set(storeKey(source), own)
  // 古い記録を溜めすぎない
  const keys = (await $.store.keys()).filter(key => key.startsWith('checked:'))
  for (const key of keys.slice(0, Math.max(0, keys.length - 50))) await $.store.delete(key)
}

async function openPane($: EngineInterface): Promise<void> {
  const opened = await $.ui.open({ id: PANE, title: TITLE })
  if (!opened.isPlaced) $.ui.log(`plan-fold: パネルを開けませんでした（${opened.reason}）`)
}

async function loadFile($: EngineInterface, path: string): Promise<boolean> {
  try {
    const text = await $.fs.read(path)
    await loadDoc($, path, text)
    return true
  } catch {
    return false
  }
}

async function rememberPlanPath($: EngineInterface, path: unknown): Promise<void> {
  if (typeof path === 'string' && path !== '') await update($, planPath, () => path, { lasts: 'transcript' })
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    await $.command.register({
      name: 'plan-fold',
      description: '計画を折りたたみとチェック付きでパネルに出す（引数に Markdown のパスを渡すとそれを出す）',
    })
    return next(e)
  })

  // plan mode の通知から、計画ファイルの場所を覚える
  on('prompt.attachment', { type: 'plan_mode' }, async ($, e, next) => {
    await rememberPlanPath($, e.detail?.planFilePath)
    return next(e)
  })
  on('prompt.attachment', { type: 'plan_mode_reentry' }, async ($, e, next) => {
    await rememberPlanPath($, e.detail?.planFilePath)
    return next(e)
  })

  // 計画の提示（ExitPlanMode）で、計画をパネルに出す
  on('tool.call', { tool: 'ExitPlanMode' }, async ($, e, next) => {
    const path = await read($, planPath)
    if (path !== '' && (await loadFile($, path))) await openPane($)
    const ran = await next(e)
    if ('result' in ran && ran.result && !ran.isError) {
      const result = ran.result as { plan?: unknown; filePath?: unknown }
      if (typeof result.plan === 'string' && result.plan.trim() !== '') {
        const source = typeof result.filePath === 'string' && result.filePath !== '' ? result.filePath : path || 'plan'
        await loadDoc($, source, result.plan)
        await openPane($)
      }
    }
    return ran
  }).catch(($, e, next) => next(e))

  on('command.run', { command: 'plan-fold' }, async ($, e) => {
    const arg = e.args.trim()
    if (arg !== '') {
      if (!(await loadFile($, arg))) return { text: `読めませんでした: ${arg}` }
    } else if ((await read($, doc)) === null) {
      const path = await read($, planPath)
      if (path === '' || !(await loadFile($, path))) {
        return { text: '表示する計画がまだありません。引数に Markdown ファイルのパスを渡せます。' }
      }
    }
    await openPane($)
    return { text: 'パネルに表示しました。' }
  })

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const { Box, Text, Button, Markdown } = $.ui.resolve(e)
    const current = await read($, doc)
    if (current === null) {
      return (
        <Box flexDirection="column">
          <Text dimColor>表示する計画がありません。</Text>
        </Box>
      )
    }
    const outline = parseOutline(current.text)
    const opened = await read($, open)
    const marks = await read($, checked)
    const source = current.source
    const nodes = allNodes(outline.nodes)
    const isOpen = (node: OutlineNode) => opened[keyOf(source, node.id)] === true
    const isChecked = (node: OutlineNode) => marks[keyOf(source, node.id)] === true
    const done = nodes.filter(isChecked).length

    const toggleOpen = (node: OutlineNode) => () =>
      update($, open, map => ({ ...map, [keyOf(source, node.id)]: !map[keyOf(source, node.id)] }), {
        lasts: 'transcript',
      })
    const toggleCheck = (node: OutlineNode) => async () => {
      const map = await update(
        $,
        checked,
        prev => ({ ...prev, [keyOf(source, node.id)]: !prev[keyOf(source, node.id)] }),
        { lasts: 'transcript' },
      )
      await saveChecks($, source, map)
    }
    const setAll = (value: boolean) => () =>
      update(
        $,
        open,
        map => {
          const next = { ...map }
          for (const node of nodes) if (canOpen(node)) next[keyOf(source, node.id)] = value
          return next
        },
        { lasts: 'transcript' },
      )

    const row = (node: OutlineNode): RenderElement => {
      const expanded = isOpen(node)
      const mark = isChecked(node)
      return (
        <Box flexDirection="column">
          <Box flexDirection="row">
            {canOpen(node) ? (
              <Button key={'fold:' + node.id} plain label={expanded ? '▾' : '▸'} onPress={toggleOpen(node)} />
            ) : (
              <Text> </Text>
            )}
            <Text> </Text>
            <Button key={'check:' + node.id} plain label={mark ? '[x]' : '[ ]'} onPress={toggleCheck(node)} />
            <Text> </Text>
            <Text bold={node.depth === 0} dimColor={mark} wrap="truncate-end">
              {node.title}
              {node.summary !== '' && !expanded ? <Text dimColor>{'  ' + node.summary}</Text> : null}
            </Text>
          </Box>
          {expanded ? (
            <Box flexDirection="column" paddingLeft={2}>
              {node.summary !== '' ? <Text dimColor={mark}>{node.summary}</Text> : null}
              {node.body !== '' ? <Markdown text={node.body} /> : null}
              {node.children.map(row)}
            </Box>
          ) : null}
        </Box>
      )
    }

    return (
      <Box flexDirection="column">
        <Text bold wrap="truncate-end">
          {outline.title !== '' ? outline.title : TITLE}
        </Text>
        <Box flexDirection="row">
          <Text dimColor>{`読んだ ${done}/${nodes.length}  `}</Text>
          <Button key="open-all" plain label="全部開く" onPress={setAll(true)} />
          <Text> </Text>
          <Button key="close-all" plain label="全部閉じる" onPress={setAll(false)} />
        </Box>
        {outline.summary !== '' ? (
          <Text dimColor wrap="truncate-end">
            {outline.summary}
          </Text>
        ) : null}
        {nodes.length === 0 ? <Text dimColor>見出しがありません。</Text> : outline.nodes.map(row)}
      </Box>
    )
  })
}
